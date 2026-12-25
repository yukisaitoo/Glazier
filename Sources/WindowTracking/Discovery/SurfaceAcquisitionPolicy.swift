/// May the inventory sweep search for this surface's element AGAIN (`WindowDiscovery.refreshWindowsViaWindowServer`)?
/// Three tries for each situation, which is the version of the owning app's window set
/// (`Windows.appWindowSetVersion`): an app that is still building its accessibility tree at launch moves it
/// repeatedly, and so keeps getting a fresh budget. See docs/window-tracking/calls.md "Searching an app's elements by
/// number".
///
/// **Only the SWEEP is gated, never an event.** A surface that changes state reaches `WindowDiscovery.discoverWindow` on
/// its own event, by the cheap `kAXWindows` route. So refusing the sweep cannot make a window undiscoverable.
///
/// The caller drops its records when the process starts answering after a silence
/// (`WindowDiscovery.forgetAcquisitionFailures`), and records nothing while the screen is locked: every app publishes
/// zero windows then, and the sweep would write off the whole machine.
enum SurfaceAcquisitionPolicy {
    static let maxAttemptsPerSituation = 3

    static func shouldAttempt(recordedSituation: UInt64?, attempts: Int, situation: UInt64) -> Bool {
        guard recordedSituation == situation else { return true }
        return !hasGivenUp(attempts: attempts)
    }

    /// The attempt count to store after a FAILED acquisition. A success records nothing — the caller drops
    /// the entry entirely, because a surface that acquired is a tracked window and the sweep skips it anyway.
    static func attemptsAfterFailure(previousAttempts: Int, sameSituation: Bool) -> Int {
        (sameSituation ? previousAttempts : 0) + 1
    }

    /// Whether the sweep has now DEFINITIVELY given up on a surface, as opposed to merely being between
    /// tries. `shouldAttempt` answers "ask again?"; this answers "will anything ever describe it, at this
    /// arrangement?", which is the question an admission resting on attention alone has been waiting on.
    /// `shouldAttempt` derives from it, so the give-up point is the moment the sweep stops paying for the
    /// surface and a caller cannot act on a verdict the sweep has not reached.
    static func hasGivenUp(attempts: Int) -> Bool {
        attempts >= maxAttemptsPerSituation
    }

    /// Where an inventory traversal starts, by the tries its window set has already spent: id 0, a margin below the
    /// lowest known id (`AxTraversalPolicy.scanStart`), then id 0 again. Id 0 reaches a window older than every known
    /// one, and the repeat catches a tree that was not ready the first time. The margin reaches the ids one 250ms walk
    /// from 0 does not get to.
    static func traversalStart(attemptsSpent: Int, lowestKnownId: UInt64?) -> UInt64 {
        guard attemptsSpent == 1 else { return 0 }
        return AxTraversalPolicy.scanStart(lowestKnownId: lowestKnownId)
    }
}
