import XCTest
@testable import WindowTracking

final class InactiveTabScanPolicyTests: XCTestCase {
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
}
