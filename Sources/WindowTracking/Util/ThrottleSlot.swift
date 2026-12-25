/// The coalescing decision for one `throttleOrProceed` call: leading-edge runs immediately; calls within
/// the window collapse to a single trailing run.
enum ThrottleDecision: Equatable {
    case runNow                            // leading edge (or window already elapsed): run now, (re)start the window
    case scheduleTail(remainingNs: UInt64) // within window, no trailing run pending yet: schedule one after `remaining`
    case coalesce                          // within window, a trailing run is already pending: it now runs this call's work instead

    static func decide(lastFireNs: UInt64?, nowNs: UInt64, delayNs: UInt64, tailScheduled: Bool) -> ThrottleDecision {
        // first call ever, or a (practically impossible) backwards clock → treat as a fresh leading edge
        guard let last = lastFireNs, nowNs >= last else { return .runNow }
        let elapsed = nowNs - last
        if elapsed >= delayNs { return .runNow }
        return tailScheduled ? .coalesce : .scheduleTail(remainingNs: delayNs - elapsed)
    }
}

/// One throttle key's state: when it last ran, and the work its pending tail will run.
///
/// **The tail runs the LATEST work offered, never the one that scheduled it.** Callers hand in closures that
/// carry values (`Applications.applyObservedTitle` carries the title an app just announced), so a tail that
/// kept the closure it was scheduled with would apply the second title of a burst and drop the last one,
/// leaving a stale or empty title until something re-read it.
struct ThrottleSlot<Work> {
    /// Nil until the first run, so the FIRST call is a leading edge rather than one throttled against the
    /// instant the owner happened to be built. Owners are often statics, which Swift builds lazily, i.e. inside
    /// the first call itself, so starting at `now` would make the first call pay the whole delay (the launch
    /// window inventory would wait a full window, and an early summon would draw an empty switcher).
    private(set) var lastFireNs: UInt64?
    private var pending: Work?
    /// Which tail may take the pending work: the one scheduled since the last leading-edge run, reset or tail.
    /// A tail still queued from before one of those finds a newer generation and takes nothing, even when
    /// newer work is pending: running that work then would run it early and break the rate cap.
    private(set) var tailGeneration: UInt64 = 0

    var tailScheduled: Bool { pending != nil }

    /// `.runNow`: the caller runs `work` itself. `.scheduleTail`: the caller schedules one `takeTail` after
    /// `remainingNs`, under the current `tailGeneration`. `.coalesce`: nothing to do, the tail already
    /// scheduled will run `work`.
    ///
    /// A `.runNow` while a tail is still queued (its deadline passed but its queue has not got to it yet)
    /// empties the slot and retires that tail, so it cannot land older work over this one.
    mutating func offer(_ work: Work, nowNs: UInt64, delayNs: UInt64) -> ThrottleDecision {
        let decision = ThrottleDecision.decide(lastFireNs: lastFireNs, nowNs: nowNs, delayNs: delayNs, tailScheduled: tailScheduled)
        switch decision {
            case .runNow:
                lastFireNs = nowNs
                pending = nil
                tailGeneration &+= 1
            case .scheduleTail, .coalesce: pending = work
        }
        return decision
    }

    /// The tail scheduled under `generation` fired: hand back the latest work offered, and restart the window
    /// from now. Nil for a retired tail.
    mutating func takeTail(nowNs: UInt64, generation: UInt64) -> Work? {
        guard generation == tailGeneration, let work = pending else { return nil }
        pending = nil
        lastFireNs = nowNs
        tailGeneration &+= 1
        return work
    }

    /// **Back to never having run**, so the next call is a leading edge again, and the tail already queued
    /// for the old window is retired. For a throttle whose window is only meant to span one episode: a
    /// quiet period carried into the next one delays the first call of that one by up to the whole delay,
    /// with nothing in between for it to have coalesced.
    mutating func reset() {
        lastFireNs = nil
        pending = nil
        tailGeneration &+= 1
    }
}
