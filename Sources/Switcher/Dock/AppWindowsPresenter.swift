import AppKit
import DesktopModel

/// Shows one app's windows in the Dock preview's panel and keeps them up to date while it is on screen. It
/// decides nothing about when the panel shows or goes: `DockPreviews` does.
@MainActor
final class AppWindowsPresenter {
    /// The longest a preview waits for its app's icon and for fresh pictures of all the windows it will show. A window that changed since
    /// it was last captured, as one that plays a video has, would otherwise show the old picture and then jump.
    /// One picture lands in about 45 ms, and more take about 40 ms each, so this is only reached when macOS answers
    /// late or not at all. See docs/research/window-tracking/WindowCaptureSpecs.md "Dock previews".
    static let longestWait = DispatchTimeInterval.milliseconds(750)
    /// How long changes to the windows are gathered before the panel is laid out again.
    static let refreshDelay = DispatchTimeInterval.milliseconds(50)

    var settings: SwitcherSettings
    /// Called when the panel has gone, whatever took it away.
    var onHide: () -> Void = {}
    /// Called when windows are about to be listed and captured for a panel that was not up.
    var onShow: () -> Void = {}
    /// Called when an app's preview has been made visible, with how many pictures it did not wait for.
    var onReveal: (_ missingPictures: Int) -> Void = { _ in }

    private let desktop: SwitcherDesktop
    private let view = AppWindowsView()
    private let panel: AppWindowsPanel
    private let icons: AppIconCache
    private var anchor = AppWindowsPanelAnchor.centered(screen: .zero)
    private let longestWait: DispatchTimeInterval
    private var shownWindowIDs: Set<CGWindowID> = []
    /// The windows `show` asked fresh pictures of.
    private var askedWindowIDs: Set<CGWindowID> = []
    private var wait = PreviewWait()
    /// Whether the panel is on screen for the user to see. It is on screen and invisible while the first preview
    /// waits for its pictures.
    private(set) var isRevealed = false
    private var refreshIsPending = false

    init(settings: SwitcherSettings, desktop: SwitcherDesktop, icons: AppIconCache = AppIconCache(),
         longestWait: DispatchTimeInterval = AppWindowsPresenter.longestWait) {
        (self.settings, self.desktop, self.icons, self.longestWait) = (settings, desktop, icons, longestWait)
        panel = AppWindowsPanel(content: view)
        icons.onLoad = { [weak self] processID, hasIcon in self?.iconArrived(of: processID, hasIcon) }
        view.onPick = { [weak self] windowID in
            desktop.focus(windowID) {}
            self?.hide()
        }
        // Closing and minimising keep the panel up: it follows when macOS says the window has changed.
        view.onCommand = { command, windowID in desktop.perform(command, windowID) }
    }

    /// The app whose windows are on screen, or will be once everything in the preview has landed.
    private(set) var processID: pid_t?
    /// The panel's frame in AppKit's coordinates.
    var frame: CGRect { panel.frame }

    /// Puts the app's windows beside its Dock icon, once their pictures are fresh and the app's icon is there. Does
    /// nothing for an app with no window to list. A panel that is already up goes on showing the app before until
    /// then, and moves over without fading.
    func show(_ processID: pid_t, anchor: AppWindowsPanelAnchor) {
        let wasShowing = self.processID != nil
        (self.processID, self.anchor) = (processID, anchor)
        // Before anything is captured: a capture asked for by a panel is dropped unless the desktop has been told
        // that one is up.
        if !wasShowing { onShow() }
        let windows = listed()
        guard !windows.isEmpty else { return hide() }
        if !isRevealed {
            refresh()
            if !panel.isVisible { panel.orderFrontInvisible() }
        }
        let asked = windows.prefix(shownCount(of: windows)).map(\.id)
        askedWindowIDs = Set(asked)
        let sent = desktop.capturePictures(asked, [])
        let icon: [PreviewWait.Item] = icons.load(processID, side: iconSide) ? [] : [.icon(processID)]
        wait.begin(Set(sent.map(PreviewWait.Item.picture) + icon))
        guard !(sent.isEmpty && icon.isEmpty) else { return reveal() }
        DispatchQueue.main.asyncAfter(deadline: .now() + longestWait) { [number = wait.number] in
            MainActor.assumeIsolated { if self.wait.isOn, self.wait.number == number { self.reveal() } }
        }
    }

    func hide() {
        guard processID != nil else { return }
        (processID, shownWindowIDs, isRevealed) = (nil, [], false)
        wait.end()
        panel.orderOut(nil)
        view.clear()
        onHide()
    }

    /// A change to the windows, or a picture of one that is not waited for: the panel is laid out again shortly.
    func requestRefresh() {
        guard processID != nil, !refreshIsPending else { return }
        refreshIsPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.refreshDelay) {
            MainActor.assumeIsolated {
                self.refreshIsPending = false
                // The end of the wait takes up every change made during it.
                guard self.processID != nil, !self.wait.isOn else { return }
                let before = self.shownWindowIDs
                // A window can move into a slot after the panel opened, and is captured then.
                let moved = self.refresh().map(\.id).filter { !before.contains($0) }
                if !moved.isEmpty { _ = self.desktop.capturePictures(moved, []) }
            }
        }
    }

    func pictureArrived(of windowID: CGWindowID) {
        guard processID != nil else { return }
        if wait.isOn {
            if wait.landed(.picture(windowID)) { reveal() }
        } else if shownWindowIDs.contains(windowID) { requestRefresh() }
    }

    /// A picture the preview may be waiting for will not come.
    func pictureFailed(of windowID: CGWindowID) {
        if wait.landed(.picture(windowID)) { reveal() }
    }

    private func iconArrived(of processID: pid_t, _ hasIcon: Bool) {
        if wait.isOn {
            if wait.landed(.icon(processID)) { reveal() }
        } else if hasIcon { requestRefresh() }
    }

    /// What landed during the wait is taken up now, in the same frame as the panel shows it.
    private func reveal() {
        let missing = wait.missingPictures
        wait.end()
        let shown = refresh().map(\.id)
        guard !shown.isEmpty else { return }
        if !isRevealed {
            isRevealed = true
            panel.fadeIn()
        }
        onReveal(missing)
        // A window can have taken the place of one that closed during the wait. Not judged by what the panel showed
        // before, which can be another app's windows.
        let moved = shown.filter { !askedWindowIDs.contains($0) }
        if !moved.isEmpty { _ = desktop.capturePictures(moved, []) }
    }

    /// The app's windows, in the order the preview lists them.
    private func listed() -> [DesktopWindow] {
        guard let processID else { return [] }
        return AppWindowsListResolver.list(
            of: desktop.windows(), processID: processID, currentSpaceOnly: settings.dockPreviewsCurrentSpaceOnly,
            visibleSpaces: desktop.visibleSpaces())
    }

    /// The room the panel has beside its icon.
    private var room: CGSize {
        CGSize(width: AppWindowsPanelLayout.widthMax(anchor: anchor), height: AppWindowsPanelLayout.heightMax(anchor: anchor))
    }

    private var scale: CGFloat { NSScreen.screens.first { $0.frame.intersects(anchor.screen) }?.backingScaleFactor ?? 2 }

    /// One image per app serves the small icon and the one that stands in for a picture. In pixels.
    private var iconSide: Int { Int((AppWindowsPanelLayout.thumbnailBox.height * scale).rounded()) }

    private func shownCount(of windows: [DesktopWindow]) -> Int {
        AppWindowsPanelLayout.shownCount(windowSizes: windows.map { $0.frame?.size }, room: room)
    }

    /// Reads the app's windows again, lays them out and sizes the panel. Returns the windows it shows. The panel
    /// goes once the app has no window left to list.
    @discardableResult
    private func refresh() -> [DesktopWindow] {
        let windows = listed()
        guard !windows.isEmpty else {
            hide()
            return []
        }
        let isDark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let (scale, side) = (scale, iconSide)
        let contents = windows.map { window in
            TileContent(
                window, icon: icons.icon(of: window.processID, side: side), picture: .icon, capture: desktop.picture(window.id))
        }
        // Every app with a window, and not this one alone: the pointer comes back to the same few icons.
        icons.keep(only: Set(desktop.windows().map(\.processID)))
        panel.appearance = NSAppearance(named: isDark ? .vibrantDark : .vibrantLight)
        let (size, shownCount) = view.show(
            contents, windowSizes: windows.map { $0.frame?.size }, look: .dockPreview(isDark: isDark, scale: scale), room: room)
        let frame = NSRect(origin: AppWindowsPanelLayout.panelOrigin(panelSize: size, anchor: anchor), size: size)
        if panel.frame != frame {
            panel.setFrame(frame, display: true)
            view.hoverUnderPointer()
        }
        let shown = Array(windows.prefix(shownCount))
        shownWindowIDs = Set(shown.map(\.id))
        return shown
    }
}
