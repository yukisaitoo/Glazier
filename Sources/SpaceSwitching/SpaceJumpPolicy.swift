/// When a jump to a picked window's Space counts as over, so that the window can be focused.
///
/// The direct switch is asked for and reaches the screen a moment later. The jump is over when macOS announces
/// a Space change, or after `waitTime` with no announcement, whichever comes first.
public struct SpaceJumpPolicy: Equatable, Sendable {
    public enum Event: Equatable, Sendable {
        /// The direct switch was asked for.
        case switched
        /// macOS announced a Space change, whoever made it.
        case spaceChanged
        /// The timer `startTimer` asked for has fired.
        case timerFired(Int)
        /// The user switched Space through this app, or picked another window: the picked window is not to pull them back.
        /// A switch macOS makes by itself is only heard of as `spaceChanged`.
        case cancelled
    }

    public enum Effect: Equatable, Sendable {
        /// Send `timerFired` with this number after `waitTime`.
        case startTimer(Int)
        /// The jump is over: focus the window.
        case finish(Ending)
    }

    public enum Ending: Equatable, Sendable {
        case announced
        case timedOut
    }

    /// Seconds to wait for the announcement.
    public static let waitTime = 0.15

    /// The number of the timer the jump under way waits on. A newer jump takes the next number, which is what
    /// makes the older one's timer mean nothing.
    private var waiting: Int?
    private var timers = 0

    public init() {}

    public mutating func effect(of event: Event) -> Effect? {
        switch event {
        case .switched:
            timers += 1
            waiting = timers
            return .startTimer(timers)
        case .spaceChanged:
            guard waiting != nil else { return nil }
            waiting = nil
            return .finish(.announced)
        case .timerFired(let number):
            guard waiting == number else { return nil }
            waiting = nil
            return .finish(.timedOut)
        case .cancelled:
            waiting = nil
            return nil
        }
    }
}
