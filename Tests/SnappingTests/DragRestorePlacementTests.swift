import CoreGraphics
@testable import Snapping
import Testing

/// Rectangle's `DragRestorePlacementTests`, with its numbers.
struct DragRestorePlacementTests {
    private let current = rect(-1983, -950, 1920, 1016)
    private let size = CGSize(width: 1100, height: 650)

    @Test func theGrabPointIsWhereThePointerTookHoldNotWhereItIsNow() {
        let initial = rect(-1983, -964, 1920, 1016)
        let displayed = initial.offsetBy(dx: 0, dy: 38)
        let grab = DragRestorePlacement.grabPoint(
            in: displayed, initial: initial, mouseDown: CGPoint(x: -255, y: -934), fallback: CGPoint(x: -255, y: -858))
        #expect(grab == CGPoint(x: -255, y: -896))
        #expect(grab.y - displayed.minY == 30)
    }

    @Test func withoutTheStartOfTheDragThePointersPlaceNowIsUsed() {
        let pointer = CGPoint(x: -561, y: -920)
        #expect(DragRestorePlacement.grabPoint(in: current, initial: current, mouseDown: nil, fallback: pointer) == pointer)
        #expect(DragRestorePlacement.grabPoint(in: current, initial: nil, mouseDown: pointer, fallback: .zero) == .zero)
    }

    @Test func aWindowHeldNearItsLeftKeepsItsPlace() {
        let restored = DragRestorePlacement.frame(from: current, size: size, pointer: CGPoint(x: -1600, y: -920))
        #expect(restored == CGRect(origin: current.origin, size: size))
    }

    @Test func aWindowHeldNearItsRightMovesOnlyEnoughToKeepThePointerOnIt() {
        let pointer = CGPoint(x: -561, y: -920)
        let restored = DragRestorePlacement.frame(from: current, size: size, pointer: pointer)
        #expect(restored.minX == -1629)
        #expect(restored.maxX - pointer.x == 32)
        #expect(restored.contains(pointer))
        #expect(restored.maxX < current.maxX)
    }

    @Test func holdsOnePointApartGiveFramesOnePointApart() {
        let cutoff = current.minX + size.width - 32
        let left = DragRestorePlacement.frame(from: current, size: size, pointer: CGPoint(x: cutoff - 1, y: -920))
        let right = DragRestorePlacement.frame(from: current, size: size, pointer: CGPoint(x: cutoff + 1, y: -920))
        #expect(left.minX == current.minX)
        #expect(right.minX - left.minX == 1)
    }

    @Test func aHoldAtTheFarRightDoesNotPushPastWhereTheRightEdgeWas() {
        let restored = DragRestorePlacement.frame(from: current, size: size, pointer: CGPoint(x: current.maxX - 1, y: -920))
        #expect(restored.maxX == current.maxX)
    }

    @Test func aWindowThatGrowsKeepsItsPlace() {
        let half = rect(400, 100, 800, 900)
        #expect(DragRestorePlacement.frame(from: half, size: size, pointer: CGPoint(x: 1190, y: 130)).origin == half.origin)
    }

    @Test func thePlacementIsTheSameWhereverTheDisplayIs() {
        let pointer = CGPoint(x: -561, y: -920)
        let here = DragRestorePlacement.frame(from: current, size: size, pointer: pointer)
        let there = DragRestorePlacement.frame(
            from: current.offsetBy(dx: 2000, dy: 1000), size: size, pointer: CGPoint(x: pointer.x + 2000, y: pointer.y + 1000))
        #expect(there == here.offsetBy(dx: 2000, dy: 1000))
        #expect(DragRestorePlacement.frame(from: current, size: size, pointer: nil).origin == current.origin)
    }
}
