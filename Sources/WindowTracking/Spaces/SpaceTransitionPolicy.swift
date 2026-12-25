import Foundation

/// What a Space change sets in motion, as times: how long window events are passed to the reducer marked
/// `inSpaceTransition`, when the full re-sync is due, and when the windows born in between are looked at.
/// Its owner feeds it every window server Space-change notification (1329 and 1401) and every switch the app
/// itself posts, sets a wake-up for each time it hands back, and asks `due` when one fires.
/// See docs/research/spaces.md "Window events around a Space change are discounted for half a second".
struct SpaceTransitionPolicy: Equatable {
    enum Due: Equatable {
        /// No Space change for `settleDelay`: `ReducerInput.spaceChangeSettled`.
        case settled
        /// Events are no longer marked: `ReducerInput.spaceTransitionEnded`.
        case ended
    }

    struct Reaction: Equatable {
        let settleWakeUp: TimeInterval
        let endWakeUp: TimeInterval
    }

    /// macOS creates, moves and orders throwaway windows while it changes Space.
    static let quietTime: TimeInterval = 0.5
    /// One switch sends several notifications. The re-sync asks about every window, so it runs once.
    static let settleDelay: TimeInterval = 0.25
    /// How long a posted switch may take to be announced. The Space core gives up on one after the same time
    /// (`kPendingSwitchTimeout` in `SpaceSwitchCore.c`).
    static let postedSwitchTimeout: TimeInterval = 1

    private var quietUntil: TimeInterval = 0
    private var lastChangeAt = -TimeInterval.infinity
    private var settleAt: TimeInterval?
    private var owesEnd = false

    func isInTransition(at now: TimeInterval) -> Bool { now < quietUntil }

    /// Whether the same Spaces were in front from `start` until now, a switch there and back included.
    func heldStill(since start: TimeInterval, at now: TimeInterval) -> Bool {
        !isInTransition(at: now) && lastChangeAt < start
    }

    mutating func spaceChanged(at now: TimeInterval) -> Reaction {
        lastChangeAt = now
        quietUntil = now + Self.quietTime
        settleAt = now + Self.settleDelay
        owesEnd = true
        return Reaction(settleWakeUp: now + Self.settleDelay, endWakeUp: quietUntil)
    }

    /// The app posted a switch. Its windows start moving before the window server announces the change, so
    /// the marking starts here. The Spaces are not read: until the switch lands they are the old ones.
    /// Returns the time to wake at, in case no announcement ever comes.
    mutating func switchPosted(at now: TimeInterval) -> TimeInterval {
        lastChangeAt = now
        quietUntil = now + Self.postedSwitchTimeout
        owesEnd = true
        return quietUntil
    }

    /// What a wake-up that was set for `wakeUp` owes. One that a later Space change has overtaken owes nothing.
    mutating func due(atWakeUp wakeUp: TimeInterval) -> [Due] {
        var due = [Due]()
        if let settleAt, wakeUp >= settleAt {
            self.settleAt = nil
            due.append(.settled)
        }
        if owesEnd, wakeUp >= quietUntil {
            owesEnd = false
            due.append(.ended)
        }
        return due
    }
}
