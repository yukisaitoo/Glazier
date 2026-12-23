import DesktopModel
import Dispatch

/// When the open switcher is laid out again after a change to the desktop.
enum SwitcherRefreshPolicy {
    enum Timing: Equatable {
        /// On the next turn of the main queue. Not at once: the change is announced while the tracking is still
        /// working through what else it means.
        case nextTurn
        /// After this long, together with whatever else changes meanwhile.
        case gathered(DispatchTimeInterval)
    }

    /// Windows change many times a second while one is dragged or an app starts, so those changes are gathered. A
    /// focus change moves the selection the switcher opened with, and Return, Tab or letting go of Command can
    /// follow within a few milliseconds and must act on the new one.
    static func timing(after change: DesktopChange) -> Timing {
        change == .focus ? .nextTurn : .gathered(.milliseconds(50))
    }
}
