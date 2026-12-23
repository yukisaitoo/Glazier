import CoreGraphics
@testable import Snapping
import Testing

struct DragWatchPolicyTests {
    private let frame = rect(100, 100, 800, 600)
    private let inside = CGPoint(x: 200, y: 110)

    /// A press on window 7, which is where `frame` says.
    private func pressed() -> DragWatchPolicy {
        var policy = DragWatchPolicy()
        _ = policy.mouseDown(at: inside, windows: [ListedWindow(id: 7, layer: 0, bounds: frame)])
        return policy
    }

    @Test func thePressIsOnTheFrontmostOrdinaryWindowAtThePointer() {
        var policy = DragWatchPolicy()
        let sample = policy.mouseDown(at: inside, windows: [
            // A panel over everything, a window beside the pointer, and two under it.
            ListedWindow(id: 1, layer: 25, bounds: rect(0, 0, 2000, 2000)),
            ListedWindow(id: 2, layer: 0, bounds: rect(900, 900, 50, 50)),
            ListedWindow(id: 3, layer: 0, bounds: frame),
            ListedWindow(id: 4, layer: 0, bounds: rect(0, 0, 2000, 2000))
        ])
        #expect(sample.kind == .down && sample.windowID == 3 && sample.frame == frame)
        #expect(policy.windowToRead == 3)
    }

    @Test func aPressOnNoWindowIsToldAndNothingFollows() {
        var policy = DragWatchPolicy()
        let sample = policy.mouseDown(at: inside, windows: [])
        #expect(sample.windowID == 0 && sample.frame == nil)
        #expect(policy.windowToRead == nil)
        #expect(policy.dragged(to: inside, frame: nil) == nil)
        #expect(policy.mouseUp(at: inside, frame: nil) == nil)
    }

    @Test func aDragIsToldOnceTheWindowMovesAndTheWindowIsReadNoMore() {
        var policy = pressed()
        #expect(policy.dragged(to: inside, frame: frame) == nil)
        #expect(policy.dragged(to: inside, frame: frame.offsetBy(dx: 5, dy: 0))?.motion == .move)
        #expect(policy.windowToRead == nil)
        #expect(policy.dragged(to: inside, frame: nil)?.motion == .move)
        #expect(policy.mouseUp(at: inside, frame: nil)?.motion == .move)
    }

    @Test func aResizeIsToldOnceAndThenThePressIsOver() {
        var policy = pressed()
        #expect(policy.dragged(to: inside, frame: rect(100, 100, 900, 600))?.motion == .resize)
        #expect(policy.windowToRead == nil)
        #expect(policy.dragged(to: inside, frame: nil) == nil)
        #expect(policy.mouseUp(at: inside, frame: nil) == nil)
    }

    @Test func aWindowThatStaysPutIsReadThirtyTimes() {
        var policy = pressed()
        for _ in 0..<30 {
            #expect(policy.windowToRead == 7)
            _ = policy.dragged(to: inside, frame: frame)
        }
        #expect(policy.windowToRead == nil)
        // The button coming up is told all the same.
        #expect(policy.mouseUp(at: inside, frame: nil)?.motion == DragMotion.none)
    }

    @Test func aReadingThatFailsIsNotCounted() {
        var policy = pressed()
        for _ in 0..<40 { _ = policy.dragged(to: inside, frame: nil) }
        #expect(policy.windowToRead == 7)
    }

    /// A flick can move the window with no drag event after the move.
    @Test func theWindowIsReadOnceMoreWhenTheButtonComesUp() {
        var policy = pressed()
        #expect(policy.windowToRead == 7)
        #expect(policy.mouseUp(at: inside, frame: frame.offsetBy(dx: 0, dy: 30))?.motion == .move)
        #expect(policy.windowToRead == nil)
        #expect(policy.dragged(to: inside, frame: nil) == nil)
    }

    @Test func aNewPressStartsAfresh() {
        var policy = pressed()
        _ = policy.dragged(to: inside, frame: frame.offsetBy(dx: 5, dy: 0))
        _ = policy.mouseDown(at: inside, windows: [ListedWindow(id: 8, layer: 0, bounds: frame)])
        #expect(policy.windowToRead == 8)
        #expect(policy.dragged(to: inside, frame: frame) == nil)
    }
}
