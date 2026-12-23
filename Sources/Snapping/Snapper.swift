import AppKit
import DesktopModel

/// Moves and resizes windows for the snapping feature. The app has one, because it holds what each window's
/// last snap was.
@MainActor
public final class Snapper {
    private let history = SnapHistory()

    public init() {}

    /// What a layout's shortcut does: snaps the window the user was in last. A window in full screen is left
    /// alone. The system's alert sound says that there is no window to snap or that it could not be snapped.
    public func press(_ layout: SnapLayout, cyclesSizes: Bool) {
        guard let window = Desktop.lastFocusedWindow() else { return NSSound.beep() }
        guard !window.isFullscreen else { return }
        let isTracked = snap(window, to: layout, cyclesSizes: cyclesSizes) { outcome in
            if outcome.isFailure { NSSound.beep() }
        }
        if !isTracked { NSSound.beep() }
    }

    /// Snaps a tracked window to `layout`, off the main thread, on `display` or else on the display the window is
    /// on. A layout the window is already in at its last size goes on to the next size when `cyclesSizes` is on.
    /// `report` is not called for a request that a newer one for the same window replaced before it began.
    /// False, with nothing done, when the window is full screen or not tracked.
    @discardableResult
    public func snap(
        _ window: DesktopWindow, to layout: SnapLayout, on display: DesktopDisplay? = nil, cyclesSizes: Bool,
        then report: @escaping @MainActor @Sendable (SnapOutcome) -> Void
    ) -> Bool {
        guard !window.isFullscreen else { return false }
        history.keep(only: Set(Desktop.windows.map(\.id)))
        let request = SnapRequest(
            windowID: window.id, layout: layout, display: display, displays: Desktop.displays, cyclesSizes: cyclesSizes,
            bundleIdentifier: window.bundleIdentifier, assistiveTechnologyIsOn: assistiveTechnologyIsOn)
        return Desktop.act(on: window.id) { [history] access in
            // The app in front stays in front while Mission Control is up, so a snap would move a window that is
            // not where it looks to be.
            let outcome = MissionControl.gesture() == .none ? request.run(on: access, history: history) : .missionControlIsUp
            Task { @MainActor in report(outcome) }
        }
    }

    /// A drag has begun to move a window: one that was where a snap had left it gets back the size it had before.
    func giveBackSize(to press: DragSnapPolicy.Press) {
        let restoresFlag = EnhancedUserInterfacePolicy.restores(
            bundleIdentifier: Desktop.window(press.windowID)?.bundleIdentifier, assistiveTechnologyIsOn: assistiveTechnologyIsOn)
        Desktop.act(on: press.windowID) { [history] window in
            FrameWriter.giveBackSize(to: window, draggedFrom: press, history: history, restoresFlag: restoresFlag)
        }
    }

    private var assistiveTechnologyIsOn: Bool {
        NSWorkspace.shared.isVoiceOverEnabled || NSWorkspace.shared.isSwitchControlEnabled
    }

    /// The window is no longer where its last snap left it.
    func forgetSnap(of windowID: CGWindowID) {
        history.forget(windowID)
    }

    /// Puts a tracked window at `target` as it is, off the main thread, with no layout and no memory of it.
    /// `report` gets the frame the window ended with, or nil when its app did not answer. It is not called for a
    /// request that a newer one for the same window replaced before it began. False, with nothing done, when
    /// the window is not tracked.
    @discardableResult
    public func place(
        _ windowID: CGWindowID, at target: CGRect, then report: @escaping @MainActor @Sendable (CGRect?) -> Void
    ) -> Bool {
        Desktop.act(on: windowID) { window in
            let result = FrameWriter.write(target, to: window)
            Task { @MainActor in report(result) }
        }
    }
}
