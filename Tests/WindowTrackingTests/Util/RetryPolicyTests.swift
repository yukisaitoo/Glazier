import XCTest
@testable import WindowTracking

final class RetryPolicyTests: XCTestCase {
    func testTheBackoffGrowsAndIsHeldAtItsLastStep() {
        let seconds = [-1, 0, 1, 2, 3, 4, 999].map { Double(RetryPolicy.backoffDelayNs(retryCount: $0)) / 1e9 }
        XCTAssertEqual(seconds, [0.2, 0.2, 1, 2, 5, 5, 5])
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
}
