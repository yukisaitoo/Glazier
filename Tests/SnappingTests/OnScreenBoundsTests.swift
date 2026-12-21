import CoreGraphics
@testable import Snapping
import Testing

struct OnScreenBoundsTests {
    private let bounds = rect(70, 25, 1370, 875)

    @Test func aFrameInsideIsNotMoved() {
        let frame = rect(100, 100, 600, 400)
        #expect(OnScreenBounds.constrained(frame, to: bounds) == frame)
        #expect(OnScreenBounds.constrained(bounds, to: bounds) == bounds)
    }

    @Test func aFramePastAnEdgeIsPulledBackToIt() {
        #expect(OnScreenBounds.constrained(rect(1000, 100, 600, 400), to: bounds) == rect(840, 100, 600, 400))
        #expect(OnScreenBounds.constrained(rect(100, 700, 600, 400), to: bounds) == rect(100, 500, 600, 400))
        #expect(OnScreenBounds.constrained(rect(0, 100, 600, 400), to: bounds) == rect(70, 100, 600, 400))
        #expect(OnScreenBounds.constrained(rect(100, -50, 600, 400), to: bounds) == rect(100, 25, 600, 400))
    }

    @Test func aFrameLargerThanTheBoundsKeepsItsLeftAndTopEdgesInside() {
        #expect(OnScreenBounds.constrained(rect(500, 300, 2000, 1000), to: bounds) == rect(70, 25, 2000, 1000))
        #expect(OnScreenBounds.constrained(rect(-900, -900, 2000, 1000), to: bounds) == rect(70, 25, 2000, 1000))
    }

    @Test func aNullFrameIsLeftAsItIs() {
        #expect(OnScreenBounds.constrained(.null, to: bounds).isNull)
    }
}
