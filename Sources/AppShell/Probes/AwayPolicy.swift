#if DEBUG
/// Whether a probe that shows a window may show it now: only while nobody is using the Mac.
enum AwayPolicy {
    enum Verdict: Equatable {
        case show
        case wait
        /// There was no moment for it.
        case giveUp
    }

    struct Facts {
        /// Since the last key press, click or pointer movement.
        var secondsWithoutInput = 0.0
        /// A film, a game or a presentation can run for long with no input.
        var isAppInFullScreen = false
        /// Behind a locked screen apps show no windows and nothing can be learnt.
        var isScreenLocked = false
        var secondsWaited = 0.0

        /// What stood in the way when these were read.
        var obstacle: String {
            if isScreenLocked { return "the screen was locked" }
            return isAppInFullScreen ? "an app was in full screen" : "the Mac was in use"
        }
    }

    static let quietTime = 20.0
    static let longestWait = 600.0

    static func verdict(_ facts: Facts) -> Verdict {
        if facts.secondsWithoutInput >= quietTime, !facts.isAppInFullScreen, !facts.isScreenLocked { return .show }
        return facts.secondsWaited >= longestWait ? .giveUp : .wait
    }
}
#endif
