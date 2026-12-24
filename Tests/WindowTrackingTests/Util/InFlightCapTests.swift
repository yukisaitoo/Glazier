import XCTest
@testable import WindowTracking

final class InFlightCapTests: XCTestCase {
    func testItParksPastTheLimitPerOwnerAndHandsOutInArrivalOrder() {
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

    func testItForgetsARemovedOwnerAndALateFinishCannotGoNegative() {
        var cap = InFlightCap<Int, String>(limit: 1)
        XCTAssertTrue(cap.admit("running", for: 1))
        XCTAssertFalse(cap.admit("parked", for: 1))
        cap.removeOwner(1)
        XCTAssertNil(cap.finished(1), "a parked item outlived its owner")
        XCTAssertTrue(cap.admit("next", for: 1))
        XCTAssertFalse(cap.admit("over", for: 1))
    }
}
