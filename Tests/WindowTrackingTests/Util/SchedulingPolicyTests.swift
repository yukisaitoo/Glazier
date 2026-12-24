import XCTest
@testable import WindowTracking

/// Pins the pure decision types in `SchedulingPolicy.swift`, with no clocks or queues. How they fit
/// together is in docs/window-tracking/calls.md.
final class SchedulingPolicyTests: XCTestCase {

    // MARK: - A. ThrottleDecision

    func testThrottleFirstCallRunsNow() {
        XCTAssertEqual(ThrottleDecision.decide(lastFireNs: nil, nowNs: 1000, delayNs: 200, tailScheduled: false), .runNow)
    }

    func testThrottleAfterWindowRunsNow() {
        XCTAssertEqual(ThrottleDecision.decide(lastFireNs: 1000, nowNs: 1200, delayNs: 200, tailScheduled: false), .runNow) // elapsed == delay
        XCTAssertEqual(ThrottleDecision.decide(lastFireNs: 1000, nowNs: 5000, delayNs: 200, tailScheduled: true), .runNow)  // well past, even with a stale tail flag
    }

    func testThrottleWithinWindowSchedulesTail() {
        XCTAssertEqual(ThrottleDecision.decide(lastFireNs: 1000, nowNs: 1050, delayNs: 200, tailScheduled: false), .scheduleTail(remainingNs: 150))
    }

    func testThrottleWithinWindowWithPendingTailCoalesces() {
        XCTAssertEqual(ThrottleDecision.decide(lastFireNs: 1000, nowNs: 1050, delayNs: 200, tailScheduled: true), .coalesce)
    }

    func testThrottleClockGoingBackwardsRunsNow() {
        XCTAssertEqual(ThrottleDecision.decide(lastFireNs: 1000, nowNs: 500, delayNs: 200, tailScheduled: false), .runNow)
    }

    // MARK: - A1. ThrottleSlot

    /// A page load retitles a Chrome window several times within 200ms, and the switcher must end on
    /// the last title, not the second one
    func testThrottleSlotTailRunsTheLatestWorkOfABurst() {
        var slot = ThrottleSlot<String>()
        XCTAssertEqual(slot.offer("A", nowNs: 0, delayNs: 200), .runNow)
        XCTAssertEqual(slot.offer("B", nowNs: 30, delayNs: 200), .scheduleTail(remainingNs: 170))
        let tail = slot.tailGeneration
        XCTAssertEqual(slot.offer("C", nowNs: 60, delayNs: 200), .coalesce)
        XCTAssertEqual(slot.offer("D", nowNs: 90, delayNs: 200), .coalesce)
        XCTAssertEqual(slot.takeTail(nowNs: 200, generation: tail), "D")
    }

    func testThrottleSlotTailRestartsTheWindow() {
        var slot = ThrottleSlot<String>()
        _ = slot.offer("A", nowNs: 0, delayNs: 200)
        _ = slot.offer("B", nowNs: 30, delayNs: 200)
        XCTAssertEqual(slot.takeTail(nowNs: 200, generation: slot.tailGeneration), "B")
        XCTAssertFalse(slot.tailScheduled)
        XCTAssertEqual(slot.offer("C", nowNs: 250, delayNs: 200), .scheduleTail(remainingNs: 150))
    }

    /// the tail's deadline passed but its queue was busy, and a newer call ran on the leading edge first
    func testThrottleSlotLateTailCannotLandOlderWorkOverNewer() {
        var slot = ThrottleSlot<String>()
        _ = slot.offer("A", nowNs: 0, delayNs: 200)
        _ = slot.offer("B", nowNs: 30, delayNs: 200)
        let lateTail = slot.tailGeneration
        XCTAssertEqual(slot.offer("C", nowNs: 500, delayNs: 200), .runNow)
        XCTAssertNil(slot.takeTail(nowNs: 510, generation: lateTail))
    }

    /// The same after a newer leading edge, with newer work already waiting for a tail of its own: running the
    /// retired tail then would run that work early, inside the window that edge started.
    func testThrottleSlotTailRetiredByALeadingEdgeDoesNotRunTheNextWindowsWorkEarly() {
        var slot = ThrottleSlot<String>()
        _ = slot.offer("A", nowNs: 0, delayNs: 200)
        _ = slot.offer("B", nowNs: 30, delayNs: 200)
        let retired = slot.tailGeneration
        XCTAssertEqual(slot.offer("C", nowNs: 500, delayNs: 200), .runNow)
        XCTAssertEqual(slot.offer("D", nowNs: 530, delayNs: 200), .scheduleTail(remainingNs: 170))
        XCTAssertNil(slot.takeTail(nowNs: 540, generation: retired))
        XCTAssertEqual(slot.takeTail(nowNs: 700, generation: slot.tailGeneration), "D")
    }

    /// And after a reset.
    func testThrottleSlotRetiredTailDoesNotRunTheNextWindowsWorkEarly() {
        var slot = ThrottleSlot<String>()
        _ = slot.offer("A", nowNs: 0, delayNs: 200)
        _ = slot.offer("B", nowNs: 30, delayNs: 200)
        let retired = slot.tailGeneration
        slot.reset()
        XCTAssertEqual(slot.offer("C", nowNs: 60, delayNs: 200), .runNow)
        XCTAssertEqual(slot.offer("D", nowNs: 90, delayNs: 200), .scheduleTail(remainingNs: 170))
        let current = slot.tailGeneration
        XCTAssertNil(slot.takeTail(nowNs: 200, generation: retired))
        XCTAssertEqual(slot.takeTail(nowNs: 260, generation: current), "D")
    }

    /// A reset leaves the slot as it was built: the next offer is a leading edge however recently the last
    /// one ran, and the tail queued for the window being abandoned finds nothing to run.
    func testThrottleSlotResetRestoresTheLeadingEdge() {
        var slot = ThrottleSlot<String>()
        _ = slot.offer("A", nowNs: 0, delayNs: 200)
        XCTAssertEqual(slot.offer("B", nowNs: 30, delayNs: 200), .scheduleTail(remainingNs: 170))
        let abandoned = slot.tailGeneration
        slot.reset()
        XCTAssertEqual(slot.offer("C", nowNs: 60, delayNs: 200), .runNow)
        XCTAssertNil(slot.takeTail(nowNs: 200, generation: abandoned))
    }

    // MARK: - B. RetryPolicy

    func testRetryBackoffSequence() {
        XCTAssertEqual(RetryPolicy.backoffDelayNs(retryCount: 0), 200_000_000)
        XCTAssertEqual(RetryPolicy.backoffDelayNs(retryCount: 1), 1_000_000_000)
        XCTAssertEqual(RetryPolicy.backoffDelayNs(retryCount: 2), 2_000_000_000)
        XCTAssertEqual(RetryPolicy.backoffDelayNs(retryCount: 3), 5_000_000_000)
        XCTAssertEqual(RetryPolicy.backoffDelayNs(retryCount: 4), 5_000_000_000)
    }

    func testRetryBackoffClampsAndFloors() {
        XCTAssertEqual(RetryPolicy.backoffDelayNs(retryCount: 999), 5_000_000_000) // clamp to last step
        XCTAssertEqual(RetryPolicy.backoffDelayNs(retryCount: -1), 200_000_000)    // floor to first step
    }

    func testOnlyATimeoutMarksTheAppUnresponsive() {
        XCTAssertTrue(RetryPolicy.marksUnresponsive(AxError.appUnresponsive))
        XCTAssertTrue(RetryPolicy.marksUnresponsive(AxError.appUnresponsiveDoNotRetry))
        XCTAssertFalse(RetryPolicy.marksUnresponsive(AxError.retryLater), "a screen lock quarantined a healthy app")
        XCTAssertFalse(RetryPolicy.marksUnresponsive(AxError.noAnswer))
    }

    func testABusyOrRetryLaterFailureRetriesWithBackoffAndARefusalDoesNot() {
        let step = { (failure: Error?) in
            RetryPolicy.step(after: failure, elapsedNs: 0, retryCount: 1, hasPending: false)
        }
        XCTAssertEqual(step(nil), .complete)
        XCTAssertEqual(step(AxError.appUnresponsive), .retry(delayNs: 1_000_000_000))
        XCTAssertEqual(step(AxError.retryLater), .retry(delayNs: 1_000_000_000))
        XCTAssertEqual(step(AxError.noAnswer), .complete, "a permanent refusal was retried as a timeout")
        XCTAssertEqual(step(AxError.appUnresponsiveDoNotRetry), .complete, "a call with its own retry was retried twice")
    }

    func testAFailedCallWithANewerRequestBehindItLetsThatRequestStartNow() {
        XCTAssertEqual(RetryPolicy.step(after: AxError.appUnresponsive, elapsedNs: 0, retryCount: 0, hasPending: true),
                       .complete)
        XCTAssertEqual(RetryPolicy.step(after: AxError.appUnresponsive, elapsedNs: RetryPolicy.giveUpAfterNs,
                                        retryCount: 9, hasPending: true), .complete)
    }

    func testAFailedCallGivesUpOnceTheBudgetIsSpent() {
        let step = { (elapsedNs: UInt64) in
            RetryPolicy.step(after: AxError.retryLater, elapsedNs: elapsedNs, retryCount: 9, hasPending: false)
        }
        XCTAssertEqual(step(0), .retry(delayNs: 5_000_000_000))
        XCTAssertEqual(step(59_999_999_999), .retry(delayNs: 5_000_000_000))
        XCTAssertEqual(step(60_000_000_000), .giveUp)
        XCTAssertEqual(step(120_000_000_000), .giveUp)
    }

    // MARK: - C. InFlightCap

    func testInFlightCapParksPastTheLimitPerOwnerAndHandsOutInArrivalOrder() {
        var cap = InFlightCap<Int, String>(limit: 2)
        XCTAssertTrue(cap.admit("a1", for: 1))
        XCTAssertTrue(cap.admit("a2", for: 1))
        XCTAssertFalse(cap.admit("a3", for: 1))
        XCTAssertFalse(cap.admit("a4", for: 1))
        XCTAssertTrue(cap.admit("b1", for: 2), "one owner's queue held up another owner")
        XCTAssertEqual(cap.finished(1), "a3")
        XCTAssertFalse(cap.admit("a5", for: 1), "a handed-out item must keep the slot it took over")
        XCTAssertEqual(cap.finished(1), "a4")
        XCTAssertEqual(cap.finished(1), "a5")
        XCTAssertNil(cap.finished(1))
        XCTAssertNil(cap.finished(1))
        XCTAssertTrue(cap.admit("a6", for: 1))
        XCTAssertTrue(cap.admit("a7", for: 1))
        XCTAssertFalse(cap.admit("a8", for: 1))
    }

    func testInFlightCapForgetsARemovedOwnerAndALateFinishCannotGoNegative() {
        var cap = InFlightCap<Int, String>(limit: 1)
        XCTAssertTrue(cap.admit("running", for: 1))
        XCTAssertFalse(cap.admit("parked", for: 1))
        cap.removeOwner(1)
        XCTAssertNil(cap.finished(1), "a parked item outlived its owner")
        XCTAssertTrue(cap.admit("next", for: 1))
        XCTAssertFalse(cap.admit("over", for: 1))
    }

    // MARK: - D. AxCallBook

    func testAKeyRunsOneCallAndKeepsOnlyTheLatestRequestBehindIt() {
        var book = AxCallBook<String>()
        let first = book.request("k", "first", pid: 1)!
        XCTAssertNil(book.request("k", "second", pid: 1))
        XCTAssertNil(book.request("k", "third", pid: 1))
        XCTAssertNotNil(book.attemptBegins("k", first.generation, first.call))
        XCTAssertEqual(book.attemptEnded("k", first.generation)?.hasPending, true)
        let next = book.finish("k", first.generation)!
        XCTAssertEqual(next.call, "third")
        XCTAssertNotEqual(next.generation, first.generation)
        XCTAssertNil(book.attemptBegins("k", first.generation, first.call))
        XCTAssertNil(book.finish("k", next.generation))
        XCTAssertNotNil(book.request("k", "fourth", pid: 1), "a finished key must start the next request at once")
    }

    func testARequestOnAKeyInBackoffStartsAtOnceUnderANewGeneration() throws {
        var book = AxCallBook<String>()
        let old = book.request("k", "old", pid: 1)!
        XCTAssertNotNil(book.attemptBegins("k", old.generation, old.call))
        book.waitToRetry("k", old.generation)
        let fresh = try XCTUnwrap(book.request("k", "fresh", pid: 1),
                                  "the request waited behind the old call's delayed retry")
        XCTAssertEqual(fresh.call, "fresh")
        XCTAssertEqual(book.attemptEnded("k", fresh.generation)?.retryCount, 0)
        XCTAssertNil(book.attemptBegins("k", old.generation, old.call),
                     "the stale delayed retry ran alongside the new call")
    }

    func testARequestWhileARetryRunsQueuesBehindIt() {
        var book = AxCallBook<String>()
        let call = book.request("k", "old", pid: 1)!
        XCTAssertNotNil(book.attemptBegins("k", call.generation, call.call))
        book.waitToRetry("k", call.generation)
        XCTAssertNotNil(book.attemptBegins("k", call.generation, call.call))
        XCTAssertNil(book.request("k", "new", pid: 1), "two calls for one key ran at once")
        XCTAssertEqual(book.attemptEnded("k", call.generation)?.retryCount, 1)
        XCTAssertEqual(book.finish("k", call.generation)?.call, "new")
    }

    /// A call parked on its process's in-flight cap is dropped when the process exits, so nothing else would
    /// ever finish its key. The Dock reuses the same keys after a restart, and a reused pid reuses per-pid keys.
    func testAProcessExitReleasesItsKeysSoTheNextRequestRuns() {
        var book = AxCallBook<String>()
        let parked = book.request("sub-dock", "old dock", pid: 1)!
        let retrying = book.request("retrying", "old", pid: 1)!
        XCTAssertNotNil(book.attemptBegins("retrying", retrying.generation, retrying.call))
        book.waitToRetry("retrying", retrying.generation)
        let other = book.request("other", "other app", pid: 2)!
        XCTAssertTrue(book.processExited(1).isEmpty)
        XCTAssertEqual(book.request("sub-dock", "new dock", pid: 3)?.call, "new dock", "the key stayed busy forever")
        XCTAssertNil(book.attemptBegins("sub-dock", parked.generation, parked.call))
        XCTAssertNil(book.attemptEnded("retrying", retrying.generation),
                     "a dead process's call could still quarantine its pid")
        XCTAssertNotNil(book.attemptBegins("other", other.generation, other.call),
                        "another process's key was released")
    }

    /// A key asked on every summon must not run 1s timeouts back to back against a wedged app: the newest request
    /// replaces the old call at its retry, with the retry count and budget carried over.
    func testARequestForAQuarantinedAppWaitsOutTheBackoffAndReplacesTheCallAtTheRetry() {
        var book = AxCallBook<String>()
        let old = book.request("k", "old", pid: 1)!
        XCTAssertNotNil(book.attemptBegins("k", old.generation, old.call))
        book.waitToRetry("k", old.generation)
        XCTAssertNil(book.request("k", "newer", pid: 1, quarantined: true), "a wedged app's key skipped its backoff")
        XCTAssertNil(book.request("k", "newest", pid: 1, quarantined: true))
        XCTAssertEqual(book.attemptBegins("k", old.generation, old.call), "newest")
        XCTAssertEqual(book.attemptEnded("k", old.generation, quarantined: true)?.retryCount, 1)
        XCTAssertEqual(book.attemptEnded("k", old.generation, quarantined: true)?.hasPending, false)
        XCTAssertNil(book.request("k", "other pid", pid: 2, quarantined: true),
                     "a request arriving while the retry runs queues behind it")
    }

    func testAFailureWithARequestBehindItWaitsOnlyForTheSameQuarantinedApp() {
        var book = AxCallBook<String>()
        let call = book.request("k", "old", pid: 1)!
        XCTAssertNotNil(book.attemptBegins("k", call.generation, call.call))
        XCTAssertNil(book.request("k", "same app", pid: 1))
        XCTAssertEqual(book.attemptEnded("k", call.generation, quarantined: true)?.hasPending, false)
        XCTAssertEqual(book.attemptEnded("k", call.generation, quarantined: false)?.hasPending, true)
        XCTAssertNil(book.request("k", "other app", pid: 2))
        XCTAssertEqual(book.attemptEnded("k", call.generation, quarantined: true)?.hasPending, true)
        book.waitToRetry("k", call.generation)
        XCTAssertEqual(book.request("k", "other app again", pid: 2, quarantined: true)?.call, "other app again",
                       "another process's request waited on this one's backoff")
    }

    /// The Dock's keys and `badges` can hold a call for one Dock process with a request for another behind it.
    func testAProcessExitDropsItsPendingRequestOnAnotherProcessesKey() {
        var book = AxCallBook<String>()
        let current = book.request("badges", "new dock", pid: 3)!
        XCTAssertNil(book.request("badges", "old dock", pid: 1))
        XCTAssertTrue(book.processExited(1).isEmpty)
        XCTAssertNotNil(book.attemptBegins("badges", current.generation, current.call))
        XCTAssertEqual(book.attemptEnded("badges", current.generation)?.hasPending, false,
                       "a request for the dead process would run after the current call")
        XCTAssertNil(book.finish("badges", current.generation))
    }

    func testAProcessExitStartsAPendingRequestAddressedToAnotherProcess() {
        var book = AxCallBook<String>()
        let old = book.request("dock-hover", "old dock", pid: 1)!
        XCTAssertNil(book.request("dock-hover", "new dock", pid: 3))
        XCTAssertNotNil(book.request("same", "first", pid: 1))
        XCTAssertNil(book.request("same", "second", pid: 1))
        let restarts = book.processExited(1)
        XCTAssertEqual(restarts.map(\.call), ["new dock"])
        XCTAssertNil(book.attemptBegins("dock-hover", old.generation, old.call))
        XCTAssertTrue(book.processExited(3).isEmpty)
        XCTAssertEqual(book.request("dock-hover", "again", pid: 3)?.call, "again")
    }

    // MARK: - E. InactiveTabScanPolicy

    /// An attempt that adopted NOTHING must be retryable (see `InactiveTabScanPolicy`), up to the cap, and each
    /// retry resumes where the last one stopped.
    func testAFruitlessScanIsRetriedFromWhereItStoppedUpToTheCap() {
        var scans = InactiveTabScanPolicy()
        for attempt in 1...InactiveTabScanPolicy.maxAttemptsPerSituation {
            XCTAssertTrue(scans.shouldScan(for: 1, situation: "a|1"))
            scans.finished(for: 1, pid: 9, situation: "a|1", adopted: 0, sweptTo: UInt64(attempt) * 1000)
            XCTAssertEqual(scans.cursor(for: 1, situation: "a|1"), UInt64(attempt) * 1000)
        }
        XCTAssertFalse(scans.shouldScan(for: 1, situation: "a|1"))
    }

    /// A new tab's elements sit near the app's other windows, below where a few fruitless sweeps have got to.
    func testANewSituationIsEligibleAndStartsFromTheAnchor() {
        var scans = InactiveTabScanPolicy()
        for _ in 0..<5 { scans.finished(for: 1, pid: 9, situation: "a|1", adopted: 0, sweptTo: 56_000) }
        XCTAssertTrue(scans.shouldScan(for: 1, situation: "a,b|2"))
        XCTAssertNil(scans.cursor(for: 1, situation: "a,b|2"))
        scans.finished(for: 1, pid: 9, situation: "a,b|2", adopted: 0, sweptTo: nil)
        XCTAssertNil(scans.cursor(for: 1, situation: "a,b|2"), "nothing was swept, and the old cursor is not this situation's")
        XCTAssertEqual(scans.attempts(for: 1, situation: "a,b|2"), 1)
    }

    func testTwoWindowsTakingTurnsEachReachTheirOwnCap() {
        var scans = InactiveTabScanPolicy()
        for attempt in 1...InactiveTabScanPolicy.maxAttemptsPerSituation {
            for (wid, situation) in [(CGWindowID(1), "a|2"), (2, "b|2")] {
                XCTAssertTrue(scans.shouldScan(for: wid, situation: situation))
                scans.finished(for: wid, pid: 9, situation: situation, adopted: 0, sweptTo: UInt64(attempt) * UInt64(wid))
            }
        }
        XCTAssertFalse(scans.shouldScan(for: 1, situation: "a|2"))
        XCTAssertFalse(scans.shouldScan(for: 2, situation: "b|2"))
        XCTAssertEqual(scans.cursor(for: 1, situation: "a|2"), 3)
        XCTAssertEqual(scans.cursor(for: 2, situation: "b|2"), 6)
    }

    func testAnAdoptionSpendsNoBudgetAndStartsOverFromTheAnchor() {
        var scans = InactiveTabScanPolicy()
        scans.finished(for: 1, pid: 9, situation: "a|1", adopted: 0, sweptTo: 5000)
        scans.finished(for: 1, pid: 9, situation: "a|1", adopted: 2, sweptTo: 6000)
        XCTAssertEqual(scans.attempts(for: 1, situation: "a|1"), 0)
        XCTAssertNil(scans.cursor(for: 1, situation: "a|1"))
    }

    func testRecordsGoWithTheirWindowAndTheirProcess() {
        var scans = InactiveTabScanPolicy()
        for (wid, pid) in [(CGWindowID(1), pid_t(9)), (2, 9), (3, 8)] {
            scans.finished(for: wid, pid: pid, situation: "a|1", adopted: 0, sweptTo: 5000)
        }
        scans.keep(only: [1, 3])
        scans.forget(pid: 8)
        XCTAssertEqual([1, 2, 3].map { scans.attempts(for: $0, situation: "a|1") }, [1, 0, 0])
    }

    /// The sweep starts a margin below a window we already track, not at 0 (see `AxTraversalPolicy.scanStart`).
    func testTheSweepStartsNearTheAppsOwnElementsNotAtZero() {
        XCTAssertEqual(AxTraversalPolicy.scanStart(cursor: nil, lowestKnownId: 31130), 27130)
        // ...and low anchors floor at 0 rather than wrapping around the UInt64 space
        XCTAssertEqual(AxTraversalPolicy.scanStart(cursor: nil, lowestKnownId: 500), 0)
        // nothing tracked yet ⇒ nothing to anchor on
        XCTAssertEqual(AxTraversalPolicy.scanStart(cursor: nil, lowestKnownId: nil), 0)
    }

    /// the cursor from a fruitless attempt wins over the anchor
    func testARetryResumesWhereTheLastSweepStopped() {
        XCTAssertEqual(AxTraversalPolicy.scanStart(cursor: 18585, lowestKnownId: 31130), 18585)
    }

    // MARK: - F. SurfaceAcquisitionPolicy

    /// An app's oldest window can sit below every window we know (Firefox: window root at id 43, the known
    /// window's element near 14413), so the first and third attempts still walk from 0 and reach it (see
    /// `SurfaceAcquisitionPolicy.traversalStart`).
    func testTheInventoryReachesAWindowBelowTheAnchorOnItsFirstAndThirdAttempts() {
        let starts = (0..<SurfaceAcquisitionPolicy.maxAttemptsPerSituation).map {
            SurfaceAcquisitionPolicy.traversalStart(attemptsSpent: $0, lowestKnownId: 14413)
        }
        XCTAssertEqual(starts, [0, 10413, 0])
        XCTAssertEqual(starts.filter { $0 <= 43 }.count, 2)
    }

    /// The second attempt starts a margin below the app's lowest known element, so a long-lived app's windows
    /// past the ids one walk from 0 covers are reached; with nothing known it walks from 0 again.
    func testTheInventorysSecondAttemptStartsNearTheAppsKnownElements() {
        XCTAssertEqual(SurfaceAcquisitionPolicy.traversalStart(attemptsSpent: 1, lowestKnownId: 31130), 27130)
        XCTAssertEqual(SurfaceAcquisitionPolicy.traversalStart(attemptsSpent: 1, lowestKnownId: nil), 0)
    }

    /// a surface with no failure on record is swept
    func testAFreshSurfaceIsAlwaysAttempted() {
        XCTAssertTrue(SurfaceAcquisitionPolicy.shouldAttempt(recordedSituation: nil, attempts: 0, situation: 7))
    }

    /// a failure is not a verdict: the situation keeps its attempts, because an app still building its
    /// accessibility tree at launch fails transiently
    func testAFailedSurfaceIsRetriedWithinTheBudget() {
        for spent in 0..<SurfaceAcquisitionPolicy.maxAttemptsPerSituation {
            XCTAssertTrue(SurfaceAcquisitionPolicy.shouldAttempt(recordedSituation: 7, attempts: spent, situation: 7))
        }
    }

    /// past the cap the sweep leaves it out of subsequent process batches
    func testAFailedSurfaceStopsAtTheCap() {
        XCTAssertFalse(SurfaceAcquisitionPolicy.shouldAttempt(recordedSituation: 7,
            attempts: SurfaceAcquisitionPolicy.maxAttemptsPerSituation, situation: 7))
    }

    /// the app gaining or losing a window is what plausibly makes a previously-unreachable element
    /// reachable, so it restarts the budget however exhausted the last situation was
    func testANewWindowSetMakesTheSurfaceEligibleAgain() {
        XCTAssertTrue(SurfaceAcquisitionPolicy.shouldAttempt(recordedSituation: 7, attempts: 99, situation: 8))
    }

    /// the counter is per situation, not cumulative, so a long-lived app that churns windows never
    /// accumulates its way into a permanent refusal
    func testAttemptsResetOnANewSituation() {
        XCTAssertEqual(SurfaceAcquisitionPolicy.attemptsAfterFailure(previousAttempts: 2, sameSituation: true), 3)
        XCTAssertEqual(SurfaceAcquisitionPolicy.attemptsAfterFailure(previousAttempts: 2, sameSituation: false), 1)
    }

    /// a busy app is still inside its budget, so nothing that waits on the give-up verdict may act yet
    func testGivingUpDoesNotHappenWhileTriesRemain() {
        for spent in 0..<SurfaceAcquisitionPolicy.maxAttemptsPerSituation {
            XCTAssertFalse(SurfaceAcquisitionPolicy.hasGivenUp(attempts: spent))
        }
    }

    /// giving up is the same moment the sweep stops paying (`shouldAttempt` derives from `hasGivenUp`)
    func testGivingUpIsExactlyWhereTheSweepStops() {
        let cap = SurfaceAcquisitionPolicy.maxAttemptsPerSituation
        for spent in [cap - 1, cap] {
            XCTAssertEqual(SurfaceAcquisitionPolicy.shouldAttempt(recordedSituation: 7, attempts: spent, situation: 7),
                           !SurfaceAcquisitionPolicy.hasGivenUp(attempts: spent))
        }
        XCTAssertTrue(SurfaceAcquisitionPolicy.hasGivenUp(attempts: cap))
    }

    /// a new window set restarts the budget, so the app is not permanently condemned by one bad arrangement:
    /// `hasGivenUp` reads the count the caller just stored, and that count resets with the situation
    func testGivingUpIsUndoneByANewSituation() {
        let afterReset = SurfaceAcquisitionPolicy.attemptsAfterFailure(previousAttempts: 99, sameSituation: false)
        XCTAssertFalse(SurfaceAcquisitionPolicy.hasGivenUp(attempts: afterReset))
    }

    // MARK: - G. AX traversal bounds

    func testTraversalReachesHighIdsWhileTimeRemains() {
        var elapsed = 0.0
        let target: UInt64 = 30_000
        var found: UInt64?
        let next = AxTraversalPolicy.scan(from: 0, elapsedMs: { elapsed }, candidate: { id -> UInt64? in
            elapsed += 0.001
            return id == target ? id : nil
        }) { id, mayStart in
            guard mayStart() else { return false }
            found = id
            return true
        }
        XCTAssertEqual(found, target)
        XCTAssertEqual(next, target + 1)
    }

    func testTraversalResumesWithoutGapsAfterTheDeadline() {
        var visited = [UInt64]()
        var elapsed = 0.0
        let next = AxTraversalPolicy.scan(from: 0, elapsedMs: { elapsed }, candidate: { $0 }) { id, mayStart in
            guard mayStart() else { return false }
            visited.append(id)
            elapsed += 1
            return false
        }
        XCTAssertEqual(visited.count, Int(AxTraversalPolicy.budgetMs))
        XCTAssertTrue(visited.enumerated().allSatisfy { UInt64($0.offset) == $0.element })
        XCTAssertEqual(next, UInt64(visited.count))
        let end = AxTraversalPolicy.scan(from: next, elapsedMs: { 0 }, candidate: { $0 }) { id, mayStart in
            XCTAssertTrue(mayStart())
            visited.append(id)
            return true
        }
        XCTAssertEqual(visited.last, next)
        XCTAssertEqual(end, next + 1)
    }

    func testTraversalResumesCandidateInterruptedBetweenItsWindowAndRoleReads() {
        var elapsed = 0.0
        var roleReads = [UInt64]()
        let next = AxTraversalPolicy.scan(from: 41, elapsedMs: { elapsed }, candidate: { $0 }) { id, mayStart in
            guard mayStart() else { return false }
            if id == 42 { elapsed = AxTraversalPolicy.budgetMs }
            guard mayStart() else { return false }
            roleReads.append(id)
            return false
        }
        XCTAssertEqual(next, 42)
        XCTAssertEqual(roleReads, [41])
        let end = AxTraversalPolicy.scan(from: next, elapsedMs: { 0 }, candidate: { $0 }) { id, mayStart in
            XCTAssertTrue(mayStart())
            roleReads.append(id)
            return true
        }
        XCTAssertEqual(end, 43)
        XCTAssertEqual(roleReads, [41, 42])
    }

    func testTraversalRetriesCandidateWhenConstructionUsesTheRemainingTime() {
        var elapsed = 0.0
        let next = AxTraversalPolicy.scan(from: 7, elapsedMs: { elapsed }, candidate: { id in
            elapsed = AxTraversalPolicy.budgetMs
            return id
        }) { _, mayStart in
            XCTAssertFalse(mayStart())
            return false
        }
        XCTAssertEqual(next, 7)
    }

    func testTraversalCountsMissingCandidatesAndDoesNotWrapAtTheLastId() {
        var constructed = 0
        let next = AxTraversalPolicy.scan(from: 10, elapsedMs: { Double(constructed) }, candidate: { _ -> UInt64? in
            constructed += 1
            return nil
        }) { _, _ in XCTFail("A missing element cannot be inspected"); return false }
        XCTAssertEqual(constructed, Int(AxTraversalPolicy.budgetMs))
        XCTAssertEqual(next, UInt64(10 + constructed))
        XCTAssertEqual(AxTraversalPolicy.scan(from: UInt64.max - 1, elapsedMs: { 0 }, candidate: { $0 }) {
            _, mayStart in mayStart()
        }, UInt64.max)
    }

    func testTraversalStopsAtTheWallClockBudget() {
        XCTAssertTrue(AxTraversalPolicy.mayStartIpc(elapsedMs: AxTraversalPolicy.budgetMs - 0.001))
        XCTAssertFalse(AxTraversalPolicy.mayStartIpc(elapsedMs: AxTraversalPolicy.budgetMs))
    }

    // MARK: - H. CaptureOrder

    func testCaptureOrderPutsPrioritizedFirstAndKeepsTheGivenOrder() {
        XCTAssertEqual(CaptureOrder.prioritizedFirst([5, 1, 4, 2, 3]) { [4, 1, 3].contains($0) }, [1, 4, 3, 5, 2])
        XCTAssertEqual(CaptureOrder.prioritizedFirst([3, 2, 1]) { _ in false }, [3, 2, 1])
        XCTAssertEqual(CaptureOrder.prioritizedFirst([Int]()) { _ in true }, [])
    }
}
