import AppKit
import DesktopModel

/// Shows one app's windows in the Dock preview's panel and keeps them up to date while it is on screen. It
/// decides nothing about when the panel shows or goes: `DockPreviews` does.
@MainActor
final class AppWindowsPresenter {
    /// How long a panel that is coming on screen waits, invisible, for fresh pictures of its windows. A window
    /// that changed since it was last captured would otherwise open on the old picture and then jump.
    static let pictureWait = DispatchTimeInterval.milliseconds(100)
    /// How long changes to the windows are gathered before the panel is laid out again.
    static let refreshDelay = DispatchTimeInterval.milliseconds(50)

    var settings: SwitcherSettings
    /// Called when the panel has gone, whatever took it away.
    var onHide: () -> Void = {}
    /// Called when windows are about to be listed and captured for a panel that was not up.
    var onShow: () -> Void = {}

    private let desktop: SwitcherDesktop
    private let view = AppWindowsView()
    private let panel: AppWindowsPanel
    private let icons = AppIconCache()
    private var anchor = AppWindowsPanelAnchor.centered(screen: .zero)
    private var shownWindowIDs: Set<CGWindowID> = []
    private var awaitedPictures: Set<CGWindowID> = []
    /// True from the panel coming on screen, invisible, until it fades in.
    private var isWaitingToFadeIn = false
    /// Counts the times the panel came on screen, so that a wait begun for one leaves the next alone.
    private var showing = 0
    private var refreshIsPending = false

    init(settings: SwitcherSettings, desktop: SwitcherDesktop) {
        (self.settings, self.desktop) = (settings, desktop)
        panel = AppWindowsPanel(content: view)
        icons.onLoad = { [weak self] in self?.requestRefresh() }
        view.onPick = { [weak self] windowID in
            desktop.focus(windowID) {}
            self?.hide()
        }
        // Closing and minimising keep the panel up: it follows when macOS says the window has changed.
        view.onCommand = { command, windowID in desktop.perform(command, windowID) }
    }

    /// The app whose windows are on screen now.
    private(set) var processID: pid_t?
    /// The panel's frame in AppKit's coordinates.
    var frame: CGRect { panel.frame }

    /// Puts the app's windows beside its Dock icon. Does nothing for an app with no window to list. A panel that
    /// is already up moves over without fading.
    func show(_ processID: pid_t, anchor: AppWindowsPanelAnchor) {
        let wasShowing = self.processID != nil
        (self.processID, self.anchor) = (processID, anchor)
        // Before anything is captured: a capture asked for by a panel is dropped unless the desktop has been told
        // that one is up.
        if !wasShowing { onShow() }
        let windows = refresh()
        guard !windows.isEmpty else { return }
        let isComingOnScreen = !panel.isVisible || isWaitingToFadeIn
        if !panel.isVisible { panel.orderFrontInvisible() }
        let sent = desktop.capturePictures(windows.map(\.id), [])
        guard isComingOnScreen else { return }
        showing += 1
        (isWaitingToFadeIn, awaitedPictures) = (true, sent)
        guard !sent.isEmpty else { return fadeIn() }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.pictureWait) { [showing] in
            MainActor.assumeIsolated { if self.showing == showing { self.fadeIn() } }
        }
    }

    func hide() {
        guard processID != nil else { return }
        (processID, shownWindowIDs, awaitedPictures, isWaitingToFadeIn) = (nil, [], [], false)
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
                guard self.processID != nil else { return }
                let before = self.shownWindowIDs
                // A window can move into a slot after the panel opened, and is captured then.
                let moved = self.refresh().map(\.id).filter { !before.contains($0) }
                if !moved.isEmpty { _ = self.desktop.capturePictures(moved, []) }
            }
        }
    }

    func pictureArrived(of windowID: CGWindowID) {
        guard processID != nil, shownWindowIDs.contains(windowID) else { return }
        guard isWaitingToFadeIn else { return requestRefresh() }
        awaitedPictures.remove(windowID)
        if awaitedPictures.isEmpty { fadeIn() }
    }

    /// The pictures that landed during the wait are taken up now, in the same frame as the panel shows.
    private func fadeIn() {
        guard isWaitingToFadeIn, processID != nil else { return }
        (isWaitingToFadeIn, awaitedPictures) = (false, [])
        refresh()
        panel.fadeIn()
    }

    /// Reads the app's windows again, lays them out and sizes the panel. Returns the windows it shows. The panel
    /// goes once the app has no window left to list.
    @discardableResult
    private func refresh() -> [DesktopWindow] {
        guard let processID else { return [] }
        let windows = AppWindowsSelection.select(
            desktop.windows(), processID: processID, currentSpaceOnly: settings.dockPreviewsCurrentSpaceOnly,
            visibleSpaces: desktop.visibleSpaces())
        guard !windows.isEmpty else {
            hide()
            return []
        }
        let isDark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let scale = NSScreen.screens.first { $0.frame.intersects(anchor.screen) }?.backingScaleFactor ?? 2
        // One image per app serves the small icon and the one that stands in for a picture.
        let side = Int((AppWindowsPanelLayout.thumbnailBox.height * scale).rounded())
        let contents = windows.map { window in
            TileContent(
                windowID: window.id, title: window.title.isEmpty ? window.appName ?? "" : window.title,
                icon: icons.icon(of: window.processID, side: side), picture: .icon, capture: desktop.picture(window.id),
                isDimmed: window.isMinimized || window.isOfHiddenApp, appName: window.appName,
                buttons: DesktopWindow.Command.allCases.filter(window.offeredCommands.contains), isFullscreen: window.isFullscreen)
        }
        icons.keep(only: [processID])
        panel.appearance = NSAppearance(named: isDark ? .vibrantDark : .vibrantLight)
        let room = CGSize(width: AppWindowsPanelLayout.widthMax(anchor: anchor), height: AppWindowsPanelLayout.heightMax(anchor: anchor))
        let look = TileLook(fontSize: 12, isMedium: false, isDark: isDark, scale: scale)
        let (size, shownCount) = view.show(contents, windowSizes: windows.map { $0.frame?.size }, look: look, room: room)
        let frame = NSRect(origin: AppWindowsPanelLayout.panelOrigin(panelSize: size, anchor: anchor), size: size)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        let shown = Array(windows.prefix(shownCount))
        shownWindowIDs = Set(shown.map(\.id))
        return shown
    }
}
