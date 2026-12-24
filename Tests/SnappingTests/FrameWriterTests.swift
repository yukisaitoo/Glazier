import CoreGraphics
@testable import Snapping
import Testing

struct FrameWriterTests {
    private let bounds = rect(0, 0, 1680, 1050)

    private func place(_ window: MadeUpWindow, in layout: CGRect, isFixedSize: Bool = false) -> CGRect? {
        FrameWriter.place(window, in: layout, from: window.current, bounds: bounds, isFixedSize: isFixedSize)
    }

    private func giveBackSize(
        to window: MadeUpWindow, id: CGWindowID = 7, draggedFrom initial: CGRect, mouseDown: CGPoint, history: SnapHistory,
        restoresFlag: Bool = true
    ) {
        let press = DragSnapPolicy.Press(windowID: id, frame: initial, point: mouseDown)
        FrameWriter.giveBackSize(to: window, draggedFrom: press, history: history, restoresFlag: restoresFlag)
    }

    @Test func aWindowSentToALargerDisplayGetsTheSizeTheOldDisplayRefused() {
        let window = MadeUpWindow(rect(100, 100, 300, 200))
        // Left of x 1000 the display limits a window to 1000 by 800. The display from there on has room for the target.
        window.sizeRule = { size, origin in
            origin.x < 1000 ? CGSize(width: min(size.width, 1000), height: min(size.height, 800)) : size
        }
        let target = rect(1000, 0, 1800, 1000)
        #expect(FrameWriter.place(window, in: target, from: window.current, bounds: target, isFixedSize: false) == target)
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

    @Test func aSizeTakenOnlyAfterTheMoveStillEndsAtTheLayoutsEdge() {
        let window = MadeUpWindow(rect(0, 0, 840, 1050))
        // It only shrinks once it is away from where it was.
        window.sizeRule = { size, origin in origin.x == 0 ? CGSize(width: max(size.width, 840), height: size.height) : size }
        #expect(place(window, in: rect(1120, 0, 560, 1050)) == rect(1120, 0, 560, 1050))
        let tall = MadeUpWindow(rect(0, 0, 1680, 700))
        tall.sizeRule = { size, origin in origin.y == 0 ? CGSize(width: size.width, height: max(size.height, 700)) : size }
        #expect(place(tall, in: rect(0, 700, 1680, 350)) == rect(0, 700, 1680, 350))
    }

    @Test func aSizeTakenLateByAWindowAlreadyAtTheEdgeStillEndsThere() {
        let window = MadeUpWindow(rect(840, 0, 840, 1050))
        window.lateSizeWrites = 1
        #expect(place(window, in: rect(1120, 0, 560, 1050)) == rect(1120, 0, 560, 1050))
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

    @Test func aSnappedWindowDraggedAwayGetsItsEarlierSizeBack() {
        let history = SnapHistory()
        let left = rect(0, 0, 840, 1050)
        history.record(.leftHalf, endingAt: left, from: rect(200, 150, 700, 500), for: 7)
        // The drag has carried it 60 points right and 40 down by the time this runs.
        let window = MadeUpWindow(left.offsetBy(dx: 60, dy: 40))
        giveBackSize(to: window, draggedFrom: left, mouseDown: CGPoint(x: 300, y: 12), history: history)
        #expect(window.current == rect(60, 40, 700, 500))
        #expect(window.writes == [.size(CGSize(width: 700, height: 500))])
        #expect(history.last(of: 7, nowAt: left) == nil)
    }

    @Test func aWindowHeldNearItsRightEdgeIsMovedUnderThePointerAsItShrinks() {
        let history = SnapHistory()
        let left = rect(0, 0, 840, 1050)
        history.record(.leftHalf, endingAt: left, from: rect(200, 150, 700, 500), for: 7)
        let window = MadeUpWindow(left.offsetBy(dx: 60, dy: 40))
        // Held 800 points in, and the window is to be 700 wide: it goes right until the pointer is 32 points inside.
        giveBackSize(to: window, draggedFrom: left, mouseDown: CGPoint(x: 800, y: 12), history: history)
        #expect(window.current == rect(192, 40, 700, 500))
        #expect(window.writes == [.position(CGPoint(x: 192, y: 40)), .size(CGSize(width: 700, height: 500))])
    }

    /// A Chromium browser's flag stays off: `EnhancedUserInterfacePolicyTests` says for which apps.
    @Test(arguments: [true, false])
    func aSizeIsGivenBackWithTheEnhancedUserInterfaceFlagOff(restoresFlag: Bool) {
        let history = SnapHistory()
        let left = rect(0, 0, 840, 1050)
        history.record(.leftHalf, endingAt: left, from: rect(200, 150, 700, 500), for: 7)
        let window = MadeUpWindow(left.offsetBy(dx: 60, dy: 40))
        window.flag = true
        giveBackSize(to: window, draggedFrom: left, mouseDown: CGPoint(x: 800, y: 12), history: history, restoresFlag: restoresFlag)
        #expect(window.writes == [
            .setEnhancedUserInterface(false), .position(CGPoint(x: 192, y: 40)), .size(CGSize(width: 700, height: 500))
        ] + (restoresFlag ? [.setEnhancedUserInterface(true)] : []))
    }

    @Test func aWindowThatWasNotWhereASnapLeftItKeepsItsSize() {
        let history = SnapHistory()
        history.record(.leftHalf, endingAt: rect(0, 0, 840, 1050), from: rect(200, 150, 700, 500), for: 7)
        let window = MadeUpWindow(rect(400, 300, 900, 600))
        let pointer = CGPoint(x: 500, y: 300)
        giveBackSize(to: window, draggedFrom: rect(380, 290, 900, 600), mouseDown: pointer, history: history)
        #expect(window.calls.isEmpty)
        let never = MadeUpWindow(rect(400, 300, 900, 600))
        giveBackSize(to: never, id: 8, draggedFrom: never.current, mouseDown: .zero, history: history)
        #expect(never.calls.isEmpty)
    }

    @Test func nothingIsReturnedWhenTheAppStopsAnsweringPartWay() {
        let window = MadeUpWindow(rect(200, 150, 700, 500))
        window.answersLeft = 1
        #expect(place(window, in: rect(0, 0, 840, 1050)) == nil)
    }
}
