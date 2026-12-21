import CoreGraphics
@testable import Snapping
import Testing

/// The cases of Rectangle's `ClampedWindowAlignerTests` for its default alignment, and some more.
struct EdgeAlignmentTests {
    private let screen = rect(0, 0, 2000, 1200)

    private func aligned(_ window: CGRect, in zone: CGRect, on screen: CGRect? = nil) -> CGRect {
        EdgeAlignment.aligned(window, in: zone, touching: zone.sharedEdges(with: screen ?? self.screen))
    }

    @Test func aRightHalfThatIsNarrowerAndShorterGoesToTheRightEdgeAndTheMiddleOfTheHeight() {
        #expect(aligned(rect(1000, 0, 600, 800), in: rect(1000, 0, 1000, 1200)) == rect(1400, 200, 600, 800))
    }

    @Test func aRightHalfOfFullHeightIsNotMovedVertically() {
        #expect(aligned(rect(1000, 0, 600, 1200), in: rect(1000, 0, 1000, 1200)) == rect(1400, 0, 600, 1200))
    }

    @Test func aLeftHalfStaysAtTheLeftEdge() {
        #expect(aligned(rect(0, 0, 600, 800), in: rect(0, 0, 1000, 1200)) == rect(0, 200, 600, 800))
    }

    @Test func aTopHalfStaysAtTheTopAndABottomHalfGoesToTheBottom() {
        #expect(aligned(rect(0, 0, 2000, 400), in: rect(0, 0, 2000, 600)) == rect(0, 0, 2000, 400))
        #expect(aligned(rect(0, 600, 2000, 400), in: rect(0, 600, 2000, 600)) == rect(0, 800, 2000, 400))
        #expect(aligned(rect(0, 600, 1200, 400), in: rect(0, 600, 2000, 600)) == rect(400, 800, 1200, 400))
    }

    @Test func aQuarterGoesToItsCorner() {
        #expect(aligned(rect(1000, 600, 600, 400), in: rect(1000, 600, 1000, 600)) == rect(1400, 800, 600, 400))
    }

    @Test func aZoneThatTouchesNoEdgeCentersBothWays() {
        #expect(aligned(rect(600, 400, 400, 200), in: rect(600, 400, 800, 400)) == rect(800, 500, 400, 200))
    }

    @Test func aWindowThatFitsIsNotMoved() {
        let zone = rect(1000, 0, 1000, 1200)
        #expect(aligned(zone, in: zone) == zone)
    }

    @Test func aWindowLargerThanItsZoneStillGoesToItsEdge() {
        #expect(aligned(rect(600, 0, 800, 700), in: rect(600, 0, 600, 900), on: rect(0, 0, 1200, 900)) == rect(400, 100, 800, 700))
    }

    @Test func aFilledScreenThatIsAPointNarrowStaysPut() {
        let zone = rect(0, 0, 1679, 1079)
        let window = rect(0, 0, 1678, 1079)
        #expect(aligned(window, in: zone, on: zone) == window)
    }

    @Test func aRightHalfThatIsAPointNarrowStaysPut() {
        let window = rect(840, 0, 838, 1079)
        #expect(aligned(window, in: rect(840, 0, 839, 1079), on: rect(0, 0, 1679, 1079)) == window)
    }

    @Test func aHeightThatIsAPointShortStaysPut() {
        let window = rect(1000, 0, 1000, 1199)
        #expect(aligned(window, in: rect(1000, 0, 1000, 1200)) == window)
    }

    @Test func aShortfallJustOverAPointIsAligned() {
        #expect(aligned(rect(1000, 0, 998.5, 1200), in: rect(1000, 0, 1000, 1200)).minX == 1001.5)
    }

    @Test func anAxisThatFitsIsLeftAloneWhileTheOtherIsAligned() {
        #expect(aligned(rect(1000, 0, 999, 800), in: rect(1000, 0, 1000, 1200)) == rect(1000, 200, 999, 800))
    }

    @Test func anAxisThatFitsKeepsWhereverTheAppPutIt() {
        #expect(aligned(rect(1004, 30, 1000, 800), in: rect(1000, 0, 1000, 1200)) == rect(1004, 200, 1000, 800))
    }

    @Test func halfAPointIsRoundedAwayFromTheEdge() {
        // 1400 less 675 leaves 725, and half of that is 362.5.
        #expect(aligned(rect(0, 0, 1200, 675), in: rect(0, 0, 1200, 1400), on: rect(0, 0, 2400, 1400)).minY == 363)
    }
}
