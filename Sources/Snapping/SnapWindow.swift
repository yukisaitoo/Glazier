import CoreGraphics
import DesktopModel

/// What snapping asks of a window. `WindowAccess` is the real one, and a test stands a made-up window in.
/// Frames have their origin at the top left of the main display. Every call but `isResizable` is nil or false
/// when the app did not answer.
protocol SnapWindow {
    func reading() -> WindowReading?
    func frame() -> CGRect?
    /// True when the app does not say.
    func isResizable() -> Bool
    /// Nil when the app does not say.
    func minimumSize() -> CGSize?
    func enhancedUserInterface() -> Bool?
    @discardableResult
    func setEnhancedUserInterface(_ isOn: Bool) -> Bool
    @discardableResult
    func setPosition(_ position: CGPoint) -> Bool
    /// True does not mean the window took the size.
    @discardableResult
    func setSize(_ size: CGSize) -> Bool
    /// Whether it was asked to move or resize, and refused each time.
    var refusedEveryWrite: Bool { get }
}

extension WindowAccess: SnapWindow {}

extension SnapWindow {
    /// Runs `write` with the app's `AXEnhancedUserInterface` flag off. A flag that was on is switched back on after
    /// it when `restoresFlag` says so: see `EnhancedUserInterfacePolicy`.
    func withEnhancedUserInterfaceOff<Result>(restoresFlag: Bool, _ write: () -> Result) -> Result {
        guard enhancedUserInterface() == true else { return write() }
        setEnhancedUserInterface(false)
        let result = write()
        if restoresFlag { setEnhancedUserInterface(true) }
        return result
    }
}
