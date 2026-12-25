import AppKit
import DesktopModel

/// Moves and resizes windows for the snapping feature. The app has one, because it holds what each window's
/// last snap was.
@MainActor
public final class Snapper {
    /// Called after every snap, and after every one asked for that could not be made.
    public var onSnapped: (SnapReport) -> Void = { _ in }

    private let history = SnapHistory()

    public init() {}

    /// What a layout's shortcut does: snaps the window the user was in last. A window in full screen is left
    /// alone. The system's alert sound says that there is no window to snap or that it could not be snapped.
    public func press(_ layout: SnapLayout, cyclesSizes: Bool) {
        let beepOnFailure: @MainActor @Sendable (SnapReport) -> Void = { if $0.outcome.isFailure { NSSound.beep() } }
        guard let window = Desktop.lastFocusedWindow() else {
            let report = SnapReport(layout: layout, isDrag: false, outcome: .noWindow)
            onSnapped(report)
            return beepOnFailure(report)
        }
        snap(window, to: layout, cyclesSizes: cyclesSizes, then: beepOnFailure)
    }

    /// Snaps a tracked window to `layout`, off the main thread, on the display the window is on. A layout the window is
    /// already in at its last size goes on to the next size when `cyclesSizes` is on. `report` is not called for a
    /// request that a newer one for the same window replaced before it began.
    private func snap(
        _ window: DesktopWindow, to layout: SnapLayout, cyclesSizes: Bool, then report: @escaping @MainActor @Sendable (SnapReport) -> Void
    ) {
        run(SnapRequest(
            windowID: window.id, tabs: backgroundTabs(of: window), layout: layout, displays: Desktop.displays, cyclesSizes: cyclesSizes,
            bundleIdentifier: window.bundleIdentifier, assistiveTechnologyIsOn: assistiveTechnologyIsOn), on: window, then: report)
    }

    /// Snaps a window that was dragged to an edge of `display` and let go there. The layout has its own size, never the
    /// next of the cycle.
    func snap(_ window: DesktopWindow, draggedTo layout: SnapLayout, on display: DesktopDisplay) {
        run(SnapRequest(
            windowID: window.id, tabs: backgroundTabs(of: window), layout: layout, display: display, displays: Desktop.displays,
            cyclesSizes: false,
            bundleIdentifier: window.bundleIdentifier, assistiveTechnologyIsOn: assistiveTechnologyIsOn, isDrag: true), on: window)
    }

    private func run(
        _ request: SnapRequest, on window: DesktopWindow, then report: @escaping @MainActor @Sendable (SnapReport) -> Void = { _ in }
    ) {
        let start = ProcessInfo.processInfo.systemUptime
        let end: @MainActor @Sendable (SnapReport) -> Void = { [weak self] ended in
            var ended = ended
            ended.seconds = ProcessInfo.processInfo.systemUptime - start
            self?.onSnapped(ended)
            report(ended)
        }
        guard !window.isFullscreen else { return end(request.report(.fullScreen)) }
        history.keep(only: Set(Desktop.windows.map(\.id)).union(Desktop.unlistedWindows.keys))
        let isTracked = Desktop.act(on: window.id) { [history] access in
            // The app in front stays in front while Mission Control is up, so a snap would move a window that is
            // not where it looks to be.
            let ended = MissionControl.gesture() == .none
                ? request.run(on: access, history: history) : request.report(.missionControlIsUp)
            Task { @MainActor in end(ended) }
        }
        if !isTracked { end(request.report(.notTracked)) }
    }

    /// A drag has begun to move a window: one that was where a snap had left it gets back the size it had before.
    func giveBackSize(to press: DragSnapPolicy.Press) {
        let dragged = Desktop.window(press.windowID), tabs = dragged.map(backgroundTabs) ?? []
        let restoresFlag = EnhancedUserInterfacePolicy.restores(
            bundleIdentifier: dragged?.bundleIdentifier, assistiveTechnologyIsOn: assistiveTechnologyIsOn)
        Desktop.act(on: press.windowID) { [history] window in
            FrameWriter.giveBackSize(to: window, draggedFrom: press, tabs: tabs, history: history, restoresFlag: restoresFlag)
        }
    }

    private func backgroundTabs(of window: DesktopWindow) -> [CGWindowID] {
        Desktop.unlistedWindows.filter { $0.value == window.processID }.keys.sorted()
    }

    private var assistiveTechnologyIsOn: Bool {
        NSWorkspace.shared.isVoiceOverEnabled || NSWorkspace.shared.isSwitchControlEnabled
    }

    /// The window is no longer where its last snap left it.
    func forgetSnap(of windowID: CGWindowID) {
        history.forget(windowID)
    }
}
