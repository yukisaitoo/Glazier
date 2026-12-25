import AppKit
import DesktopModel
import Input
import os

/// Dock previews: resting the pointer on a running app's Dock icon shows that app's windows beside it. The Dock
/// says when the icon under the pointer changes, `DockHoverPolicy` decides, and `DockPreviewPresenter` shows.
/// They run whether the window switcher is on or off. Their settings and the app exceptions are kept with its.
@MainActor
public final class DockPreviews {
    /// Whether the switcher's own panel is up. No preview shows meanwhile.
    public var isSwitcherOpen: () -> Bool = { false }
    /// Called when the pointer has rested on an app's icon, with what came of it.
    public var onEnded: (DockPreviewReport) -> Void = { _ in }

    private let desktop: SwitcherDesktop
    private let presenter: DockPreviewPresenter
    private let pointer = PointerMonitor()
    private var settings: SwitcherSettings
    private var endObservation: (() -> Void)?
    private var screenObservation: (any NSObjectProtocol)?
    private var policy = DockHoverPolicy()
    private var readWork: DispatchWorkItem?
    private var leaveWork: DispatchWorkItem?
    private var hasHeardAHover = false
    /// The system's uptime when the Dock last told of the pointer.
    private var hoveredAt = 0.0
    /// The hover the Dock was last read for. The Dock can tell of the pointer again while a preview waits, so each step
    /// keeps the time of the hover it goes back to.
    private var readHoveredAt = 0.0
    /// The preview that has been asked for and is not visible yet.
    private var awaited: (bundleIdentifier: String?, hoveredAt: Double)?
    private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Glazier", category: "switcher")

    public init(settings: SwitcherSettings, desktop: SwitcherDesktop) {
        (self.settings, self.desktop) = (settings, desktop)
        presenter = DockPreviewPresenter(settings: settings, desktop: desktop)
        presenter.onHide = { [weak self] in
            self?.handle(.hid)
            self?.showingChanged()
        }
        presenter.onShow = { [weak self] in self?.showingChanged() }
        presenter.onReveal = { [weak self] in self?.revealed(missingPictures: $0) }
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
        handle(.stopped)
        desktop.setPictureMaxPixelSize(.dockPreviews, .zero)
    }

    /// Takes the preview away: the switcher is opening.
    public func hide() {
        presenter.hide()
    }

    private func apply() {
        guard settings.showsDockPreviews else { return stop() }
        tellPictureSize()
        guard endObservation == nil else { return }
        desktop.watchDockHover(true)
        endObservation = desktop.observe { [weak self] in self?.desktopChanged($0) }
        // A display added, taken away or set to another resolution changes how large a picture is drawn.
        screenObservation = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.tellPictureSize() } }
    }

    private func tellPictureSize() {
        let box = DockPreviewLayout(size: settings.dockPreviewSize).thumbnailBox
        let scale = NSScreen.screens.map(\.backingScaleFactor).max() ?? 2
        desktop.setPictureMaxPixelSize(.dockPreviews, CGSize(width: box.width * scale, height: box.height * scale))
    }

    private func showingChanged() {
        desktop.setPictureUiOpen(.dockPreviews, presenter.processID != nil)
    }

    private func desktopChanged(_ change: DesktopChange) {
        switch change {
        case .dockHover: dockHoverChanged()
        case .picture(let windowID): presenter.pictureArrived(of: windowID)
        case .noPicture(let windowID): presenter.pictureFailed(of: windowID)
        case .windows, .focus: presenter.requestRefresh()
        }
    }

    // MARK: - What happened

    private func dockHoverChanged() {
        // Once per run, as the proof that the Dock reports hovers on this macOS.
        if !hasHeardAHover { log.info("the Dock reported a hover") }
        hasHeardAHover = true
        guard !isSwitcherOpen() else { return }
        hoveredAt = ProcessInfo.processInfo.systemUptime
        handle(.hovered)
    }

    /// What the Dock's answer comes to. Nil when no preview may follow from it: previews can be switched off, and the
    /// switcher opened, while the read is on its way.
    private func reading(_ item: DesktopDockHover?) -> DockHoverPolicy.Reading? {
        guard settings.showsDockPreviews, !isSwitcherOpen(), let item,
            !AppExceptionPolicy.leavesOutOfDockPreviews(bundleID: item.bundleIdentifier, exceptions: settings.exceptions)
        else { return nil }
        let pointer = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(pointer, $0.frame, false) }) ?? NSScreen.main else { return nil }
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        let listFrame = DesktopDisplay.flipped(item.listFrame, mainHeight: primaryHeight)
        let icon = DesktopDisplay.flipped(item.iconFrame, mainHeight: primaryHeight)
        let hover = DockPreviewsPolicy.Hover(pid: item.processID, icon: icon, bundleIdentifier: item.bundleIdentifier)
        return DockHoverPolicy.Reading(
            preview: DockHoverPolicy.Preview(
                hover: hover, edge: DockPreviewsPolicy.dockEdge(listFrame: listFrame, screen: screen.frame), screen: screen.visibleFrame),
            pointer: pointer, mouseDownAge: Self.mouseDownAge(), buttonHeld: NSEvent.pressedMouseButtons != 0)
    }

    /// How long ago a mouse button last went down, in seconds.
    private static func mouseDownAge() -> Double {
        [CGEventType.leftMouseDown, .rightMouseDown, .otherMouseDown]
            .map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }
            .reduce(.infinity, min)
    }

    // MARK: - What to do

    private func handle(_ event: DockHoverPolicy.Event) {
        policy.effects(of: event, at: ProcessInfo.processInfo.systemUptime).forEach(run)
    }

    private func run(_ effect: DockHoverPolicy.Effect) {
        switch effect {
        case .scheduleRead(let number):
            readWork?.cancel()
            readWork = schedule(after: DockPreviewsPolicy.hoverDelay) { $0.read(number) }
        case .cancelRead:
            readWork?.cancel()
            readWork = nil
        case .show(let preview): show(preview)
        case .hide: presenter.hide()
        case .scheduleLeaveCheck:
            leaveWork = schedule(after: DockPreviewsPolicy.leaveGrace) {
                $0.handle(.leaveCheckDue(NSEvent.mouseLocation, panel: $0.presenter.frame))
            }
        case .cancelLeaveCheck:
            leaveWork?.cancel()
            leaveWork = nil
        case .watchPointer: watchPointer()
        case .stopWatchingPointer: pointer.stop()
        case .keepAway(let hover): onEnded(DockPreviewReport(bundleIdentifier: hover.bundleIdentifier, ending: .keptAway))
        }
    }

    private func schedule(after delay: TimeInterval, _ body: @escaping @MainActor (DockPreviews) -> Void) -> DispatchWorkItem {
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { if let self { body(self) } } }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
        return work
    }

    private func read(_ number: Int) {
        desktop.readDockHover { [weak self, hoveredAt] item in
            guard let self else { return }
            readHoveredAt = hoveredAt
            handle(.read(number: number, reading(item)))
        }
    }

    private func show(_ preview: DockHoverPolicy.Preview) {
        let (hover, gap) = (preview.hover, DockPreviewsPolicy.gap)
        awaited = (hover.bundleIdentifier, readHoveredAt)
        presenter.show(hover.pid, anchor: .dockItem(item: hover.icon, edge: preview.edge, gap: gap, screen: preview.screen))
        // Nothing is listed for an app with no window.
        guard presenter.processID == hover.pid else {
            awaited = nil
            return onEnded(DockPreviewReport(bundleIdentifier: hover.bundleIdentifier, ending: .noWindow))
        }
        log.info("Dock preview shown for process \(hover.pid, privacy: .public)")
        handle(.shown(preview))
    }

    private func revealed(missingPictures: Int) {
        guard let shown = awaited else { return }
        awaited = nil
        onEnded(DockPreviewReport(
            bundleIdentifier: shown.bundleIdentifier, ending: .shown,
            seconds: ProcessInfo.processInfo.systemUptime - shown.hoveredAt, missingPictures: missingPictures))
    }

    /// The pointer is followed only while a preview is up, or an app waits for the pointer to leave its icon.
    private func watchPointer() {
        guard !pointer.isStarted else { return }
        pointer.start { [weak self] happening in
            guard let self else { return }
            switch happening {
            case .pressedElsewhere: presenter.hide()
            case .moved: handle(.pointerMoved(NSEvent.mouseLocation, panel: presenter.frame))
            }
        }
    }
}
