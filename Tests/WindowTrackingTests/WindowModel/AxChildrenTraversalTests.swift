import XCTest
@testable import WindowTracking

final class AxChildrenTraversalTests: XCTestCase {
    func testTabChildrenContinueBeyondTheFirst128Entries() {
        var offsets = [Int]()
        var titles = [String]()
        let result = AxChildrenTraversal.walk(pageSize: 128, mayRead: { true }, count: { 300 }, page: { offset, amount in
            offsets.append(offset)
            return (offset..<(offset + amount)).map { "tab-\($0)" }
        }, visit: { title in
            titles.append(title)
            return false
        })
        XCTAssertEqual(result, .complete)
        XCTAssertEqual(offsets, [0, 128, 256])
        XCTAssertEqual(titles, (0..<300).map { "tab-\($0)" })
    }

    func testTabGroupCanBeFoundBeyondTheFirst64DirectChildren() {
        var visited = [Int]()
        let result = AxChildrenTraversal.walk(pageSize: 64, mayRead: { true }, count: { 140 }, page: { offset, amount in
            Array(offset..<(offset + amount))
        }, visit: { child in
            visited.append(child)
            return child == 130
        })
        XCTAssertEqual(result, .stopped)
        XCTAssertEqual(visited, Array(0...130))
    }

    func testBudgetExpiringMidPageStopsVisitingAndIsUnknown() {
        var remaining = 130
        var offsets = [Int]()
        let result = AxChildrenTraversal.walk(pageSize: 128, mayRead: { remaining > 0 }, count: { 300 }, page: { offset, amount in
            offsets.append(offset)
            return Array(offset..<(offset + amount))
        }, visit: { _ in
            remaining -= 1
            return false
        })
        XCTAssertEqual(result, .unknown)
        XCTAssertEqual(offsets, [0, 128])
        XCTAssertEqual(remaining, 0)
    }

    func testChildCountReadThatExhaustsTheBudgetDoesNotStartAPage() {
        var mayRead = true
        let result = AxChildrenTraversal.walk(pageSize: 64, mayRead: { mayRead }, count: {
            mayRead = false
            return 100
        }, page: { _, _ -> [Int]? in
            XCTFail("The count IPC exhausted this traversal's budget")
            return nil
        }, visit: { _ in false })
        XCTAssertEqual(result, .unknown)
    }

    func testTruncatedOrFailedLaterPageIsUnknown() {
        for partial in [Optional([128]), nil] {
            let result = AxChildrenTraversal.walk(pageSize: 128, mayRead: { true }, count: { 130 }, page: { offset, amount in
                offset == 0 ? Array(0..<amount) : partial
            }, visit: { _ in false })
            XCTAssertEqual(result, .unknown)
        }
    }

    func testChildCountChangingBetweenPagesIsUnknown() {
        var count = 130
        let result = AxChildrenTraversal.walk(pageSize: 128, mayRead: { true }, count: { count }, page: { offset, amount in
            Array(offset..<(offset + amount))
        }, visit: { child in
            if child == 129 { count += 1 }
            return false
        })
        XCTAssertEqual(result, .unknown)
    }

    func testFailedChildInspectionIsUnknown() {
        let result = AxChildrenTraversal.walk(pageSize: 128, mayRead: { true }, count: { 130 }, page: { offset, amount in
            Array(offset..<(offset + amount))
        }, visit: { $0 == 129 ? nil : false })
        XCTAssertEqual(result, .unknown)
    }
}
