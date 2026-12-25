import XCTest
@testable import WindowTracking

/// See docs/window-tracking/focus.md.
final class FocusIntentPolicyTests: XCTestCase {
    private let safari: pid_t = 500
    private let terminal: pid_t = 600

    func testDeferredRaiseRequiresTheSameNativeFocusAtExecution() {
        XCTAssertTrue(FocusOutcomePolicy.mayRaise(1, safari, frontPid: safari, focusedWid: 1,
            current: true, now: 10.2, deadline: 11))
        XCTAssertFalse(FocusOutcomePolicy.mayRaise(1, safari, frontPid: terminal, focusedWid: 1,
            current: true, now: 10.2, deadline: 11))
        XCTAssertFalse(FocusOutcomePolicy.mayRaise(1, safari, frontPid: safari, focusedWid: 2,
            current: true, now: 10.2, deadline: 11))
        XCTAssertFalse(FocusOutcomePolicy.mayRaise(1, safari, frontPid: safari, focusedWid: nil,
            current: true, now: 10.2, deadline: 11))
    }

    func testDeferredRaiseStopsAfterTheDeadlineOrANewerSwitch() {
        XCTAssertFalse(FocusOutcomePolicy.mayRaise(1, safari, frontPid: safari, focusedWid: 1,
            current: true, now: 11.01, deadline: 11))
        XCTAssertFalse(FocusOutcomePolicy.mayRaise(1, safari, frontPid: safari, focusedWid: 1,
            current: false, now: 10.2, deadline: 11))
    }

    private func surface(_ wid: CGWindowID, _ pid: pid_t,
                         _ frame: CGRect = CGRect(x: 0, y: 0, width: 100, height: 100),
                         layer: Int = 0, alpha: Double = 1) -> FocusOutcomePolicy.Surface {
        .init(wid: wid, pid: pid, layer: layer, bounds: frame, alpha: alpha)
    }

    func testCurrentTargetCoveredByAnotherAppNeedsARaise() {
        let surfaces = [surface(2, terminal), surface(1, safari)]
        XCTAssertTrue(FocusOutcomePolicy.needsRaise(1, safari, frontPid: safari, current: true, surfaces: surfaces))
    }

    func testCorrectZOrderNeedsNoRaise() {
        let surfaces = [surface(1, safari), surface(2, terminal)]
        XCTAssertFalse(FocusOutcomePolicy.needsRaise(1, safari, frontPid: safari, current: true, surfaces: surfaces))
    }

    func testSupersededOrNoLongerFrontTargetNeedsNoRaise() {
        let surfaces = [surface(2, terminal), surface(1, safari)]
        XCTAssertFalse(FocusOutcomePolicy.needsRaise(1, safari, frontPid: safari, current: false, surfaces: surfaces))
        XCTAssertFalse(FocusOutcomePolicy.needsRaise(1, safari, frontPid: terminal, current: true, surfaces: surfaces))
    }

    func testATargetMissingFromTheScreenNeedsNoRaise() {
        XCTAssertFalse(FocusOutcomePolicy.needsRaise(1, safari, frontPid: safari, current: true,
            surfaces: [surface(2, terminal)]))
    }

    func testNonCoveringAndTransparentWindowsNeedNoRaise() {
        let away = CGRect(x: 200, y: 200, width: 100, height: 100)
        XCTAssertFalse(FocusOutcomePolicy.needsRaise(1, safari, frontPid: safari, current: true, surfaces:
            [surface(2, terminal, away), surface(1, safari)]))
        XCTAssertFalse(FocusOutcomePolicy.needsRaise(1, safari, frontPid: safari, current: true, surfaces:
            [surface(2, terminal, alpha: 0), surface(1, safari)]))
        XCTAssertFalse(FocusOutcomePolicy.needsRaise(1, safari, frontPid: safari, current: true, surfaces:
            [surface(2, terminal, layer: 3), surface(1, safari)]))
        XCTAssertFalse(FocusOutcomePolicy.needsRaise(1, safari, frontPid: safari, current: true, surfaces:
            [surface(2, safari), surface(1, safari)]))
    }

    /// A backlog collapses to its last member rather than replaying every switch the user passed through.
    func testTheNewestRequestAlwaysProceeds() {
        var policy = FocusIntentPolicy()
        let generations = (0..<5).map { policy.request(wid: CGWindowID($0), pid: safari, now: Double($0) * 0.2) }
        for generation in generations.dropLast() {
            XCTAssertFalse(policy.mayProceed(generation))
        }
        XCTAssertTrue(policy.mayProceed(generations.last!))
    }

    /// The generation is per request, not per window: holding the shortcut through a window and back still
    /// leaves the older operation superseded.
    func testARepeatedFocusOfTheSameWindowStillSupersedes() {
        var policy = FocusIntentPolicy()
        let first = policy.request(wid: 1, pid: safari, now: 0)
        let second = policy.request(wid: 1, pid: safari, now: 0.2)
        XCTAssertFalse(policy.mayProceed(first))
        XCTAssertTrue(policy.mayProceed(second))
    }

    /// Glazier's own window, which AppKit brings forward.
    func testSupersedingWithoutATargetStopsPendingOps() {
        var policy = FocusIntentPolicy()
        let pending = policy.request(wid: 1, pid: safari, now: 0)
        policy.supersede()
        XCTAssertFalse(policy.mayProceed(pending))
        XCTAssertNil(policy.awaitedAnswer(now: 0.3),
                     "supersede() must drop the awaited answer: no app is asked about a switch that was abandoned")
    }

    /// The switch is awaited from the request until the app it aimed at answers. Only that app can: a read
    /// about anyone else says nothing about where this switch landed.
    func testASwitchIsAwaitedUntilItsOwnAppAnswers() {
        var policy = FocusIntentPolicy()
        _ = policy.request(wid: 1, pid: safari, now: 0)
        XCTAssertEqual(policy.awaitedAnswer(now: 0.05)?.wid, 1)
        policy.heardBack(pid: terminal)
        XCTAssertEqual(policy.awaitedAnswer(now: 0.06)?.wid, 1)
        policy.heardBack(pid: safari)
        XCTAssertNil(policy.awaitedAnswer(now: 0.07))
    }

    /// The read can beat the app to its own key change, and then names the window being left.
    func testAnAnswerNamingAnotherWindowOfTheAwaitedAppIsAskedAgain() {
        var policy = FocusIntentPolicy()
        _ = policy.request(wid: 1, pid: safari, now: 0)
        XCTAssertTrue(policy.answeredTooEarly(pid: safari, wid: 2, attempt: 0, now: 0.01))
        XCTAssertFalse(policy.answeredTooEarly(pid: safari, wid: 1, attempt: 0, now: 0.01))
    }

    /// A switch that did not take keeps naming the window that kept focus, and that is the truth.
    func testAnAnswerThatPersistsThroughTheRereadsIsBelieved() {
        var policy = FocusIntentPolicy()
        _ = policy.request(wid: 1, pid: safari, now: 0)
        XCTAssertTrue(policy.answeredTooEarly(pid: safari, wid: 2, attempt: FocusIntentPolicy.earlyAnswerRereads - 1,
                                              now: 0.3))
        XCTAssertFalse(policy.answeredTooEarly(pid: safari, wid: 2, attempt: FocusIntentPolicy.earlyAnswerRereads,
                                               now: 0.4))
    }

    /// Only an answer about the awaited switch can be early: another app, no window, or nothing awaited.
    func testOnlyAnAnswerAboutTheAwaitedSwitchIsAskedAgain() {
        var policy = FocusIntentPolicy()
        XCTAssertFalse(policy.answeredTooEarly(pid: safari, wid: 2, attempt: 0, now: 0))
        _ = policy.request(wid: 1, pid: safari, now: 0)
        XCTAssertFalse(policy.answeredTooEarly(pid: terminal, wid: 2, attempt: 0, now: 0.01))
        XCTAssertFalse(policy.answeredTooEarly(pid: safari, wid: nil, attempt: 0, now: 0.01))
        XCTAssertFalse(policy.answeredTooEarly(pid: safari, wid: 2, attempt: 0,
                                               now: FocusIntentPolicy.horizon + 0.01))
        policy.heardBack(pid: safari)
        XCTAssertFalse(policy.answeredTooEarly(pid: safari, wid: 2, attempt: 0, now: 0.02))
    }

    func testFocusedWindowReadPropagatesOnlyBusyErrors() {
        XCTAssertThrowsError(try FocusIntentPolicy.focusedWindowAnswer { () -> CGWindowID? in throw AxError.appUnresponsive }) { error in
            guard case AxError.appUnresponsive = error else { return XCTFail("The scheduler requires the original busy error") }
        }
        XCTAssertNil(try FocusIntentPolicy.focusedWindowAnswer { () -> CGWindowID? in throw AxError.noAnswer })
        XCTAssertNil(try FocusIntentPolicy.focusedWindowAnswer { () -> CGWindowID? in throw NSError(domain: "test", code: 1) })
        XCTAssertNil(try FocusIntentPolicy.focusedWindowAnswer { nil as CGWindowID? })
        XCTAssertEqual(try FocusIntentPolicy.focusedWindowAnswer { CGWindowID(1) }, 1)
    }

    /// An operation that bailed before its read never answers, so the wait expires at the
    /// horizon rather than leaving every later activation of that app waiting on it.
    func testAnUnansweredSwitchStopsBeingAwaitedAtTheHorizon() {
        var policy = FocusIntentPolicy()
        _ = policy.request(wid: 1, pid: safari, now: 0)
        XCTAssertNotNil(policy.awaitedAnswer(now: FocusIntentPolicy.horizon))
        XCTAssertNil(policy.awaitedAnswer(now: FocusIntentPolicy.horizon + 0.01))
    }

    /// A busy app blocks the un-minimize step for most of the AX timeout, so the read and its rereads land
    /// near or past a horizon counted from the request. Counted from the last step, a stale reread
    /// is still asked again instead of walking the left window up the order.
    func testTheWaitRunsFromTheLastStepNotTheRequest() {
        var policy = FocusIntentPolicy()
        let slow = policy.request(wid: 1, pid: safari, now: 0)
        policy.noteStep(slow, now: 0.95)
        XCTAssertTrue(policy.answeredTooEarly(pid: safari, wid: 2, attempt: 1, now: 1.07))
        XCTAssertEqual(policy.awaitedAnswer(now: 1.07)?.wid, 1, "attention would reuse the left window's answer")
        _ = policy.request(wid: 3, pid: safari, now: 1.1)
        policy.noteStep(slow, now: 1.2)
        XCTAssertNil(policy.awaitedAnswer(now: 2.15), "a superseded operation's touch extended the newer wait")
        XCTAssertNotNil(policy.awaitedAnswer(now: 2.05))
    }

    /// Steps 1 and 2 touch at once, then the raise times out (no touch) and its re-resolve takes longer still:
    /// the read goes out seconds after the last touch, and the wait runs from there.
    func testTheWaitRunsFromTheReadAfterARaiseThatTimedOut() {
        var policy = FocusIntentPolicy()
        let slow = policy.request(wid: 1, pid: safari, now: 0)
        policy.noteStep(slow, now: 0.01)
        policy.noteStep(slow, now: 2.3)
        XCTAssertTrue(policy.answeredTooEarly(pid: safari, wid: 2, attempt: 1, now: 2.4))
    }
}
