import AppKit
import DesktopModel
import Input
import os

/// Dock previews: resting the pointer on a running app's Dock icon shows that app's windows beside it. The Dock
/// says when the icon under the pointer changes, `DockPreviewsPolicy` decides, and `AppWindowsPresenter` shows.
/// They run whether the window switcher is on or off. Their settings and the app exceptions are kept with its.
@MainActor
public final class DockPreviews {
    /// Whether the switcher's own panel is up. No preview shows meanwhile.
    public var isSwitcherOpen: () -> Bool = { false }

    private let desktop: SwitcherDesktop
    private let presenter: AppWindowsPresenter
    private let pointer = PointerMonitor()
    private var settings: SwitcherSettings
    private var endObservation: (() -> Void)?
    private var screenObservation: (any NSObjectProtocol)?
    private var showWork: DispatchWorkItem?
    /// Uptime of the latest hover the Dock told of, until its read comes back.
    private var hoverStart: TimeInterval?
    private var hoverGeneration = 0
    private var shown: DockPreviewsPolicy.Hover?
    private var shownEdge = DockEdge.bottom
    /// An app that was clicked or whose preview went: it is not shown again until the pointer leaves its icon.
    private var dismissed: DockPreviewsPolicy.Hover?
    private var leaveWork: DispatchWorkItem?
    private var hasHeardAHover = false
    private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Glazier", category: "switcher")

    public init(settings: SwitcherSettings, desktop: SwitcherDesktop) {
        (self.settings, self.desktop) = (settings, desktop)
        presenter = AppWindowsPresenter(settings: settings, desktop: desktop)
        presenter.onHide = { [weak self] in self?.panelDidHide() }
        presenter.onShow = { [weak self] in self?.showingChanged() }
        apply()
    }

    public func update(_ settings: SwitcherSettings) {
        (self.settings, presenter.settings) = (settings, settings)
        apply()
        presenter.requestRefresh()
    }

    public func stop() {
        endObservation?()
        endObservation = nil
        screenObservation.map(NotificationCenter.default.removeObserver)
        screenObservation = nil
        desktop.watchDockHover(false)
        showWork?.cancel()
        // Before the panel goes: `panelDidHide` takes an app that is `shown` for dismissed.
        (showWork, hoverStart, shown, dismissed) = (nil, nil, nil, nil)
        presenter.hide()
        stopWatchingPointer()
        desktop.setPictureMaxPixelSize(.dockPreviews, .zero)
    }

    /// Takes the preview away: the switcher is opening.
    public func hide() {
        presenter.hide()
    }

    private func apply() {
        guard settings.showsDockPreviews else { return stop() }
        guard endObservation == nil else { return }
        desktop.watchDockHover(true)
        endObservation = desktop.observeAll { [weak self] in self?.desktopChanged($0) }
        tellPictureSize()
        // A display added, taken away or set to another resolution changes how large a picture is drawn.
        screenObservation = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.tellPictureSize() } }
    }

    private func tellPictureSize() {
        let (box, scale) = (AppWindowsPanelLayout.thumbnailBox, NSScreen.screens.map(\.backingScaleFactor).max() ?? 2)
        desktop.setPictureMaxPixelSize(.dockPreviews, CGSize(width: box.width * scale, height: box.height * scale))
    }

    private func showingChanged() {
        desktop.setPictureUiOpen(.dockPreviews, presenter.processID != nil)
    }

    private func desktopChanged(_ change: DesktopChange) {
        switch change {
        case .dockHover: dockHoverChanged()
        case .picture(let windowID): presenter.pictureArrived(of: windowID)
        case .windows, .focus: presenter.requestRefresh()
        }
    }

    // MARK: - Showing

    private func dockHoverChanged() {
        // Once per run, as the proof that the Dock reports hovers on this macOS.
        if !hasHeardAHover { log.info("the Dock reported a hover") }
        hasHeardAHover = true
        guard !isSwitcherOpen() else { return }
        hoverGeneration += 1
        hoverStart = ProcessInfo.processInfo.systemUptime
        showWork?.cancel()
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.readHoveredItem() } }
        showWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + DockPreviewsPolicy.hoverDelay, execute: work)
    }

    private func readHoveredItem() {
        let generation = hoverGeneration
        desktop.readDockHover { [weak self] hover in self?.hoverRead(hover, generation) }
    }

    private func hoverRead(_ item: DesktopDockHover?, _ generation: Int) {
        let waited = hoverStart.map { ProcessInfo.processInfo.systemUptime - $0 } ?? 0
        if generation == hoverGeneration { hoverStart = nil }
        // Previews can be switched off, and the switcher opened, while the read is on its way.
        guard settings.showsDockPreviews, !isSwitcherOpen(), let item,
            !AppExceptionPolicy.leavesOutOfDockPreviews(bundleID: item.bundleIdentifier, exceptions: settings.exceptions) else { return }
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        let hover = DockPreviewsPolicy.Hover(
            pid: item.processID, icon: DockPreviewsPolicy.cocoaRect(axFrame: item.iconFrame, primaryScreenHeight: primaryHeight))
        let outcome = DockPreviewsPolicy.outcome(
            hoveredPid: hover.pid, pointerOnItem: DockPreviewsPolicy.isPointer(NSEvent.mouseLocation, onItem: hover.icon),
            mouseDownAge: Self.mouseDownAge(), waited: waited, buttonHeld: NSEvent.pressedMouseButtons != 0,
            dismissedPid: dismissed?.pid, shownPid: presenter.processID)
        switch outcome {
        case .ignore: return
        case .dismiss:
            dismissed = hover
            watchPointer()
        case .show:
            show(hover, DockPreviewsPolicy.cocoaRect(axFrame: item.listFrame, primaryScreenHeight: primaryHeight))
        }
    }

    private func show(_ hover: DockPreviewsPolicy.Hover, _ listFrame: CGRect) {
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }) ?? NSScreen.main
        else { return }
        let edge = DockPreviewsPolicy.dockEdge(listFrame: listFrame, screen: screen.frame)
        // An app with no window hides the panel, which must not dismiss the app shown before it.
        if shown?.pid != hover.pid { shown = nil }
        presenter.show(hover.pid, anchor: .dockItem(item: hover.icon, edge: edge, gap: DockPreviewsPolicy.gap, screen: screen.visibleFrame))
        // Nothing is listed for an app with no window.
        guard presenter.processID == hover.pid else { return }
        (shown, shownEdge) = (hover, edge)
        log.info("Dock preview shown for process \(hover.pid, privacy: .public)")
        cancelLeave()
        watchPointer()
    }

    /// How long ago a mouse button last went down, in seconds.
    private static func mouseDownAge() -> Double {
        [CGEventType.leftMouseDown, .rightMouseDown, .otherMouseDown]
            .map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }
            .reduce(.infinity, min)
    }

    // MARK: - Hiding

    private func panelDidHide() {
        if let shown { dismissed = shown }
        shown = nil
        cancelLeave()
        if dismissed == nil { stopWatchingPointer() }
        showingChanged()
    }

    private var isHoverPending: Bool {
        hoverStart.map { ProcessInfo.processInfo.systemUptime - $0 < DockPreviewsPolicy.hoverPendingTimeout } ?? false
    }

    private func pointerKeepsPanel() -> Bool {
        guard let shown else { return false }
        return DockPreviewsPolicy.keepsOpen(
            pointer: NSEvent.mouseLocation, icon: shown.icon, panel: presenter.frame, edge: shownEdge, hoverPending: isHoverPending)
    }

    /// The pointer is followed only while a preview is up, or an app waits for the pointer to leave its icon.
    private func watchPointer() {
        guard !pointer.isStarted else { return }
        pointer.start { [weak self] happening in
            switch happening {
            case .pressedElsewhere: self?.presenter.hide()
            case .moved: self?.pointerMoved()
            }
        }
    }

    private func stopWatchingPointer() {
        pointer.stop()
        cancelLeave()
    }

    private func cancelLeave() {
        leaveWork?.cancel()
        leaveWork = nil
    }

    private func pointerMoved() {
        if let dismissed, !DockPreviewsPolicy.isPointer(NSEvent.mouseLocation, onItem: dismissed.icon) { self.dismissed = nil }
        guard let shown, presenter.processID == shown.pid else {
            if dismissed == nil { stopWatchingPointer() }
            return
        }
        guard !pointerKeepsPanel() else { return cancelLeave() }
        guard leaveWork == nil else { return }
        scheduleLeave()
    }

    /// The panel goes a moment after the pointer has left it, its icon and the strip between them. A pointer that
    /// has stopped moving sends nothing more, so while a new hover is still being read the check is made again.
    private func leaveIfThePointerIsGone() {
        leaveWork = nil
        if !pointerKeepsPanel() { presenter.hide() } else if isHoverPending { scheduleLeave() }
    }

    private func scheduleLeave() {
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.leaveIfThePointerIsGone() } }
        leaveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + DockPreviewsPolicy.leaveGrace, execute: work)
    }
}
