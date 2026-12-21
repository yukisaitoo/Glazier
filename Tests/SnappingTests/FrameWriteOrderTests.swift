import CoreGraphics
@testable import Snapping
import Testing

struct FrameWriteOrderTests {
    private let bounds = rect(0, 0, 1680, 1050)

    private func sizeFirst(from current: CGRect, to target: CGRect) -> Bool {
        FrameWriteOrder.sizeFirst(from: current, to: target, in: bounds)
    }

    @Test func aWindowPartlyOffItsDisplayIsResizedFirst() {
        #expect(sizeFirst(from: rect(-300, 100, 700, 500), to: rect(0, 0, 840, 1050)))
        #expect(sizeFirst(from: rect(1400, 800, 700, 500), to: rect(0, 0, 840, 1050)))
    }

    @Test func aWindowThatWouldGrowPastTheDisplayWhereItIsIsMovedFirst() {
        #expect(!sizeFirst(from: rect(1000, 100, 600, 400), to: rect(0, 0, 840, 1050)))
    }

    @Test func aWindowThatWouldReachPastTheDisplayAtItsNewPlaceIsResizedFirst() {
        #expect(sizeFirst(from: rect(0, 0, 840, 1050), to: rect(1120, 0, 560, 1050)))
    }

    @Test func withNothingInItTheSizeGoesFirst() {
        #expect(sizeFirst(from: rect(100, 100, 600, 400), to: rect(200, 200, 500, 300)))
    }

    @Test func aWindowAPointPastTheEdgeCountsAsOnItsDisplay() {
        #expect(!sizeFirst(from: rect(1000, 100, 681, 400), to: rect(0, 0, 840, 1050)))
    }
}
