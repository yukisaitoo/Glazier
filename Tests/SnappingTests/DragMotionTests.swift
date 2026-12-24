import CoreGraphics
@testable import Snapping
import Testing

/// With the cases of Rectangle's `WindowDragGeometryTests` that are about one source of frames.
struct DragMotionTests {
    private let initial = rect(-1983, -964, 1920, 1016)

    @Test func aChangeOfOriginAloneIsAMove() {
        #expect(DragMotion(from: initial, to: initial.offsetBy(dx: 0, dy: 2)) == .move)
        #expect(DragMotion(from: initial, to: initial.offsetBy(dx: -40, dy: 13)).isMove)
    }

    @Test func aFrameThatHasNotChangedIsNoMotion() {
        #expect(DragMotion(from: initial, to: initial) == DragMotion.none)
    }

    @Test func withoutAStartingFrameNothingIsKnown() {
        #expect(DragMotion(from: nil, to: initial) == DragMotion.none)
    }

    @Test func resizingFromEitherCornerIsNotAMove() {
        // By the bottom right corner the top and left edges stay. By the top left corner the bottom and right ones do.
        #expect(DragMotion(from: initial, to: rect(initial.minX, initial.minY, 1800, 900)) == .resize)
        #expect(DragMotion(from: initial, to: rect(initial.minX + 120, initial.minY + 100, 1800, 916)) == .resize)
    }

    @Test func resizingByOneEdgeIsNotAMove() {
        #expect(DragMotion(from: initial, to: rect(initial.minX, initial.minY, 1700, 1016)) == .resize)
        #expect(DragMotion(from: initial, to: rect(initial.minX + 50, initial.minY, 1870, 1016)) == .resize)
    }

    @Test func resizingAboutTheCentreIsNotAMove() {
        let window = rect(300, 200, 700, 500)
        #expect(DragMotion(from: window, to: rect(280, 185, 740, 530)) == .resize)
        #expect(DragMotion(from: window, to: rect(321, 215, 659, 471)) == .resize)
        // The menu bar stops the top edge while the other three go on.
        #expect(DragMotion(from: window, to: rect(280, 200, 740, 530)) == .resize)
    }

    @Test func movingAndChangingSizeTogetherStillCountsAsAMove() {
        let motion = DragMotion(from: initial, to: rect(20, 30, 1400, 800))
        #expect(motion == .moveWithNewSize)
        #expect(motion.isMove)
    }
}
