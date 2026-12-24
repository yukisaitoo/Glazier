import XCTest
@testable import WindowTracking

final class WindowParentChainTests: XCTestCase {
    private func raw(_ wid: CGWindowID, pid: pid_t = 7, parent: CGWindowID = 0) -> WsRawWindow {
        WsRawWindow(wid: wid, pid: pid, attributes: 0, level: 0, spaceTypeMask: 0, title: "", parentWid: parent)
    }

    func testItStopsAtACycle() {
        let rows: [CGWindowID: WsRawWindow] = [1: raw(1, parent: 2), 2: raw(2, parent: 1)]
        let result = WindowParentChain.resolve(1) { rows[$0] }
        XCTAssertEqual(result.rows.map(\.wid), [1, 2])
        XCTAssertEqual(result.stop, .cycle)
    }

    func testItStopsBeforeACrossProcessParent() {
        let rows: [CGWindowID: WsRawWindow] = [1: raw(1, pid: 7, parent: 2), 2: raw(2, pid: 8)]
        let result = WindowParentChain.resolve(1) { rows[$0] }
        XCTAssertEqual(result.rows.map(\.wid), [1])
        XCTAssertEqual(result.stop, .crossProcess)
    }

    func testItKeepsRowsBeforeAMissingParent() {
        let rows: [CGWindowID: WsRawWindow] = [1: raw(1, parent: 2)]
        let result = WindowParentChain.resolve(1) { rows[$0] }
        XCTAssertEqual(result.rows.map(\.wid), [1])
        XCTAssertEqual(result.stop, .missing)
    }

    func testItHasAHardDepthLimit() {
        let result = WindowParentChain.resolve(1) { wid in raw(wid, parent: wid + 1) }
        XCTAssertEqual(result.rows.count, WindowParentChain.maxDepth)
        XCTAssertEqual(result.stop, .depthLimit)
    }
}
