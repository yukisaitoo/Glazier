import XCTest
@testable import WindowTracking

final class WindowQueryGuardTests: XCTestCase {
    func testItCapsRowsAndRejectsDuplicatesOrForeignIds() {
        var guardrail = WindowQueryGuard([1, 2])
        XCTAssertTrue(guardrail.beginRow())
        XCTAssertTrue(guardrail.accepts(1))
        XCTAssertTrue(guardrail.beginRow())
        XCTAssertFalse(guardrail.accepts(1))
        XCTAssertFalse(guardrail.canReadAnotherRow)
        XCTAssertFalse(guardrail.beginRow())
        var foreign = WindowQueryGuard([1])
        XCTAssertTrue(foreign.beginRow())
        XCTAssertFalse(foreign.accepts(9))
    }
}
