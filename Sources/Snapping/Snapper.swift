import CoreGraphics
import DesktopModel

/// Moves and resizes windows for the snapping feature.
@MainActor
public enum Snapper {
    /// Puts a tracked window at `target`, off the main thread. `report` gets the frame the window ended with, or
    /// nil when its app did not answer. It is not called for a request that a newer one for the same window
    /// replaced before it began. False, with nothing done, when the window is not tracked.
    @discardableResult
    public static func place(
        _ windowID: CGWindowID, at target: CGRect, then report: @escaping @MainActor @Sendable (CGRect?) -> Void
    ) -> Bool {
        Desktop.act(on: windowID) { window in
            let result = FrameWriter.write(target, to: window)
            Task { @MainActor in report(result) }
        }
    }
}
