import XCTest
@testable import WindowTracking

final class SurfaceAcquisitionPolicyTests: XCTestCase {
    /// An app's oldest window can sit below every window we know (Firefox: window root at id 43, the known window's
    /// element near 14413), so the first and third attempts walk from 0. The second starts a margin below the lowest
    /// known element, which reaches a long-lived app's windows past the ids one walk from 0 covers.
    func testOnlyTheSecondAttemptStartsNearTheAppsKnownElements() {
        let starts = { (known: UInt64?) in
            (0..<SurfaceAcquisitionPolicy.maxAttemptsPerSituation).map {
                SurfaceAcquisitionPolicy.traversalStart(attemptsSpent: $0, lowestKnownId: known)
            }
        }
        XCTAssertEqual(starts(14413), [0, 10413, 0])
        XCTAssertEqual(starts(nil), [0, 0, 0])
    }

    /// One failure is no verdict: an app still building its accessibility tree at launch fails for a while. What waits
    /// for the sweep to give up may act at the very attempt where the sweep stops, and no sooner.
    func testASurfaceIsAttemptedUntilItsBudgetIsSpentAndThenGivenUp() {
        XCTAssertTrue(SurfaceAcquisitionPolicy.shouldAttempt(recordedSituation: nil, attempts: 0, situation: 7))
        let cap = SurfaceAcquisitionPolicy.maxAttemptsPerSituation
        for spent in 0...cap {
            XCTAssertEqual(SurfaceAcquisitionPolicy.shouldAttempt(recordedSituation: 7, attempts: spent, situation: 7), spent < cap)
            XCTAssertEqual(SurfaceAcquisitionPolicy.hasGivenUp(attempts: spent), spent >= cap)
        }
    }

    /// The app gaining or losing a window is what may make an element reachable, so the budget starts over however
    /// spent the last one was.
    func testANewWindowSetStartsANewBudget() {
        XCTAssertTrue(SurfaceAcquisitionPolicy.shouldAttempt(recordedSituation: 7, attempts: 99, situation: 8))
        XCTAssertEqual(SurfaceAcquisitionPolicy.attemptsAfterFailure(previousAttempts: 2, sameSituation: true), 3)
        XCTAssertEqual(SurfaceAcquisitionPolicy.attemptsAfterFailure(previousAttempts: 99, sameSituation: false), 1)
    }
}
