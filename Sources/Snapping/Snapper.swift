import AppKit
import DesktopModel

/// Moves and resizes windows for the snapping feature. The app has one, because it holds what each window's
/// last snap was.
@MainActor
public final class Snapper {
    private let history = SnapHistory()

    public init() {}

    /// Snaps a tracked window to `layout`, off the main thread. A layout the window is already in at its last
    /// size goes on to the next size when `cyclesSizes` is on. `report` is not called for a request that a newer
    /// one for the same window replaced before it began. False, with nothing done, when the window is full
    /// screen or not tracked.
    @discardableResult
    public func snap(
        _ window: DesktopWindow, to layout: SnapLayout, cyclesSizes: Bool, then report: @escaping @MainActor @Sendable (SnapOutcome) -> Void
    ) -> Bool {
        guard !window.isFullscreen else { return false }
        history.keep(only: Set(Desktop.windows.map(\.id)))
        let workspace = NSWorkspace.shared
        let request = SnapRequest(
            windowID: window.id, layout: layout, displays: Desktop.displays, cyclesSizes: cyclesSizes,
            bundleIdentifier: window.bundleIdentifier,
            assistiveTechnologyIsOn: workspace.isVoiceOverEnabled || workspace.isSwitchControlEnabled)
        return Desktop.act(on: window.id) { [history] access in
            // The app in front stays in front while Mission Control is up, so a snap would move a window that is
            // not where it looks to be.
            let outcome = MissionControl.gesture() == .none ? request.run(on: access, history: history) : .missionControlIsUp
            Task { @MainActor in report(outcome) }
        }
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
