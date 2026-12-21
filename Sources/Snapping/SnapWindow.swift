import CoreGraphics
import DesktopModel

/// What placing a window asks of it. `WindowAccess` is the real one, and a test stands a made-up window in.
/// Frames have their origin at the top left of the main display.
protocol SnapWindow {
    /// Nil when the app did not answer.
    func frame() -> CGRect?
    /// False when the write did not go through.
    @discardableResult
    func setPosition(_ position: CGPoint) -> Bool
    /// False when the write did not go through. True does not mean the window took the size.
    @discardableResult
    func setSize(_ size: CGSize) -> Bool
}

extension WindowAccess: SnapWindow {}
