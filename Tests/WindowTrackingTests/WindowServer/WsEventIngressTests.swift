import XCTest
@testable import WindowTracking

final class WsEventIngressTests: XCTestCase {
    func testGeometryBurstKeepsOnlyTheLatestEventPerWindow() {
        var ingress = WsEventIngress()
        ingress.append(event(.windowMoved, wid: 7, at: 1))
        ingress.append(event(.windowResized, wid: 7, at: 2))
        ingress.append(event(.windowMoved, wid: 8, at: 3))
        let drain = ingress.drain()
        XCTAssertEqual(drain.events, [event(.windowResized, wid: 7, at: 2), event(.windowMoved, wid: 8, at: 3)])
        XCTAssertEqual(drain.coalescedGeometryEvents, 1)
    }

    func testMoveAfterResizeRetainsResizeEvidenceAndLatestPayload() {
        var ingress = WsEventIngress()
        ingress.append(event(.windowResized, wid: 7, at: 1))
        ingress.append(event(.windowMoved, wid: 7, at: 2))
        ingress.append(event(.windowMoved, wid: 7, at: 3))
        XCTAssertEqual(ingress.drain().events, [event(.windowResized, wid: 7, at: 3)])
        ingress.append(event(.windowMoved, wid: 7, at: 4))
        XCTAssertEqual(ingress.drain().events, [event(.windowMoved, wid: 7, at: 4)])
    }

    func testSemanticEdgePreventsGeometryFromCrossingIt() {
        var ingress = WsEventIngress()
        ingress.append(event(.windowMoved, wid: 7, at: 1))
        ingress.append(event(.windowFocused, wid: 7, at: 2))
        ingress.append(event(.windowResized, wid: 7, at: 3))
        XCTAssertEqual(ingress.drain().events, [
            event(.windowMoved, wid: 7, at: 1), event(.windowFocused, wid: 7, at: 2),
            event(.windowResized, wid: 7, at: 3)
        ])
    }

    func testDrainResetsTheCoalescingSegment() {
        var ingress = WsEventIngress()
        ingress.append(event(.windowMoved, wid: 7, at: 1))
        _ = ingress.drain()
        ingress.append(event(.windowResized, wid: 7, at: 2))
        let drain = ingress.drain()
        XCTAssertEqual(drain.events, [event(.windowResized, wid: 7, at: 2)])
        XCTAssertEqual(drain.coalescedGeometryEvents, 0)
    }

    private func event(_ notification: WsNotification, wid: UInt32, at: TimeInterval) -> WsEventIngress.Event {
        WsEventIngress.Event(notification: notification, w0: wid, space: 0, widInSpace: 0, at: at)
    }
}
