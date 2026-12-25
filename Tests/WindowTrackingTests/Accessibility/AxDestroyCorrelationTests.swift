import XCTest
@testable import WindowTracking

final class AxDestroyCorrelationTests: XCTestCase {
    func testDestroyDeliveryOnlySuppressesTheMatchingWindowsNextProbe() {
        var correlation = AxDestroyCorrelation()
        correlation.note(10, at: 1)
        XCTAssertTrue(correlation.shouldProbe(11, at: 1.1))
        XCTAssertFalse(correlation.shouldProbe(10, at: 1.2))
        XCTAssertTrue(correlation.shouldProbe(10, at: 1.3), "the correlation is single-use")
    }

    func testStaleDestroyDeliveryDoesNotSuppressAProbe() {
        var correlation = AxDestroyCorrelation()
        correlation.note(10, at: 1)
        XCTAssertTrue(correlation.shouldProbe(10, at: 1 + AxDestroyCorrelation.horizon + 0.001))
    }
}
