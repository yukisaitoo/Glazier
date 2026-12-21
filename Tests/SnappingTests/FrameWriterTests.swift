import CoreGraphics
@testable import Snapping
import Testing

struct FrameWriterTests {
    private let bounds = rect(0, 0, 1680, 1050)

    private func place(_ window: MadeUpWindow, in layout: CGRect, isFixedSize: Bool = false) -> CGRect? {
        FrameWriter.place(window, in: layout, from: window.current, bounds: bounds, isFixedSize: isFixedSize)
    }

    @Test func aPlainFrameIsWrittenAsSizeThenPositionThenSize() {
        let window = MadeUpWindow(rect(100, 100, 300, 200))
        let target = rect(0, 0, 500, 800)
        #expect(FrameWriter.write(target, to: window) == target)
        #expect(window.calls == [.size(target.size), .position(target.origin), .size(target.size), .frame])
    }

    @Test func aPlainWriteToALargerDisplayGetsTheSizeTheOldDisplayRefused() {
        let window = MadeUpWindow(rect(100, 100, 300, 200))
        // No larger than the display its top left corner is on: 1000 by 800 left of x 1000, 2000 by 1200 from there.
        window.sizeRule = { size, origin in
            origin.x < 1000 ? CGSize(width: min(size.width, 1000), height: min(size.height, 800)) : size
        }
        let target = rect(1000, 0, 1800, 1000)
        #expect(FrameWriter.write(target, to: window) == target)
    }

    @Test func aPlainWriteReturnsNothingWhenTheAppDoesNotAnswer() {
        let window = MadeUpWindow(rect(100, 100, 300, 200))
        window.answersLeft = 0
        #expect(FrameWriter.write(rect(0, 0, 500, 800), to: window) == nil)
    }

    @Test func aWindowThatWouldGrowPastItsDisplayIsMovedAndThenResized() {
        let window = MadeUpWindow(rect(200, 150, 700, 500))
        let target = rect(0, 0, 840, 1050)
        #expect(place(window, in: target) == target)
        #expect(window.calls == [.position(target.origin), .size(target.size), .frame])
    }

    @Test func aWindowThatWouldReachPastItsDisplayAtItsNewPlaceIsResizedAndThenMoved() {
        let window = MadeUpWindow(rect(0, 0, 840, 1050))
        let target = rect(1120, 0, 560, 1050)
        #expect(place(window, in: target) == target)
        #expect(window.calls == [.size(target.size), .frame, .position(target.origin), .frame])
    }

    @Test func aChangeOfSizeAloneWritesNoPosition() {
        let window = MadeUpWindow(rect(0, 0, 840, 1050))
        #expect(place(window, in: rect(0, 0, 1120, 1050)) == rect(0, 0, 1120, 1050))
        #expect(window.writes == [.size(CGSize(width: 1120, height: 1050))])
    }

    @Test func aMoveAloneWritesNoSize() {
        let window = MadeUpWindow(rect(0, 0, 840, 1050))
        #expect(place(window, in: rect(840, 0, 840, 1050)) == rect(840, 0, 840, 1050))
        #expect(window.writes == [.position(CGPoint(x: 840, y: 0))])
    }

    @Test func aWindowThatStaysWiderThanARightLayoutEndsAgainstTheRightEdge() {
        let window = MadeUpWindow(rect(0, 0, 840, 1050))
        window.sizeRule = { size, _ in CGSize(width: max(size.width, 900), height: size.height) }
        #expect(place(window, in: rect(1120, 0, 560, 1050)) == rect(780, 0, 900, 1050))
        // The size is asked for again after the move, in case the place it was in had limited it.
        let asked = CGSize(width: 560, height: 1050)
        #expect(window.calls == [.size(asked), .frame, .position(CGPoint(x: 780, y: 0)), .minimumSize, .size(asked), .frame])
    }

    @Test func aWindowThatSaysItsSmallestSizeIsNotAskedTwiceForLess() {
        let window = MadeUpWindow(rect(0, 0, 840, 1050))
        window.sizeRule = { size, _ in CGSize(width: max(size.width, 900), height: size.height) }
        window.statedMinimum = CGSize(width: 900, height: 300)
        #expect(place(window, in: rect(1120, 0, 560, 1050)) == rect(780, 0, 900, 1050))
        #expect(window.writes == [.size(CGSize(width: 560, height: 1050)), .position(CGPoint(x: 780, y: 0))])
    }

    @Test func aWindowThatStaysShorterThanASideLayoutEndsInTheMiddleOfTheHeight() {
        let window = MadeUpWindow(rect(200, 150, 700, 500))
        window.sizeRule = { size, _ in CGSize(width: size.width, height: min(size.height, 800)) }
        #expect(place(window, in: rect(0, 0, 840, 1050)) == rect(0, 125, 840, 800))
    }

    @Test func aWindowPartlyOffItsDisplayIsResizedFirstAndEndsInItsLayout() {
        let window = MadeUpWindow(rect(-300, 400, 700, 500))
        let target = rect(0, 0, 840, 1050)
        #expect(place(window, in: target) == target)
        #expect(window.writes.first == .size(target.size))
    }

    @Test func aWindowOfFixedSizeIsMovedToItsLayoutsEdgeAndNeverResized() {
        let window = MadeUpWindow(rect(100, 100, 500, 400))
        window.canResize = false
        #expect(place(window, in: rect(840, 0, 840, 1050), isFixedSize: true) == rect(1180, 325, 500, 400))
        #expect(window.writes == [.position(CGPoint(x: 1180, y: 325))])
    }

    @Test func aWindowOfFixedSizeLargerThanItsLayoutIsKeptOnItsDisplay() {
        let window = MadeUpWindow(rect(100, 100, 800, 700))
        window.canResize = false
        let result = FrameWriter.place(
            window, in: rect(600, 0, 600, 900), from: window.current, bounds: rect(0, 0, 1200, 900), isFixedSize: true)
        #expect(result == rect(400, 100, 800, 700))
    }

    @Test func aWindowLargerThanItsDisplayKeepsItsTopLeftCornerOnIt() {
        let window = MadeUpWindow(rect(100, 100, 2000, 1300))
        window.canResize = false
        #expect(place(window, in: rect(840, 0, 840, 1050), isFixedSize: true) == rect(0, 0, 2000, 1300))
    }

    @Test func nothingIsReturnedWhenTheAppStopsAnsweringPartWay() {
        let window = MadeUpWindow(rect(200, 150, 700, 500))
        window.answersLeft = 1
        #expect(place(window, in: rect(0, 0, 840, 1050)) == nil)
    }
}
