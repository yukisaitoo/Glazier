import XCTest
@testable import WindowTracking

final class CaptureOrderTests: XCTestCase {
    func testCaptureOrderPutsPrioritizedFirstAndKeepsTheGivenOrder() {
        XCTAssertEqual(CaptureOrder.prioritizedFirst([5, 1, 4, 2, 3]) { [4, 1, 3].contains($0) }, [1, 4, 3, 5, 2])
        XCTAssertEqual(CaptureOrder.prioritizedFirst([3, 2, 1]) { _ in false }, [3, 2, 1])
        XCTAssertEqual(CaptureOrder.prioritizedFirst([Int]()) { _ in true }, [])
    }
}
