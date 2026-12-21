import CoreGraphics
import DesktopModel
@testable import Snapping
import Testing

struct SnapAreaResolverTests {
    private let main = DesktopDisplay(id: 1, frame: rect(0, 0, 1680, 1050), visibleFrame: rect(0, 25, 1680, 1025))
    private let second = DesktopDisplay(id: 2, frame: rect(1680, 0, 1920, 1080), visibleFrame: rect(1680, 0, 1920, 1080))

    private func layout(_ x: CGFloat, _ y: CGFloat) -> SnapLayout? {
        SnapAreaResolver.area(at: CGPoint(x: x, y: y), on: [main])?.layout
    }

    @Test func theMiddleOfTheScreenIsNoArea() {
        #expect(layout(840, 500) == nil)
        #expect(layout(5, 500) == nil)
        #expect(layout(1675, 500) == nil)
        #expect(layout(840, 5) == nil)
    }

    @Test func theTopEdgeFillsTheScreen() {
        #expect(layout(840, 0) == .fill)
        #expect(layout(840, 4) == .fill)
        #expect(layout(5, 0) == .fill)
        #expect(layout(1675, 2) == .fill)
    }

    @Test func aSideEdgeGivesThatHalf() {
        #expect(layout(0, 500) == .leftHalf)
        #expect(layout(4, 500) == .leftHalf)
        #expect(layout(1680, 500) == .rightHalf)
        #expect(layout(1676, 500) == .rightHalf)
    }

    @Test func theEndsOfASideEdgeGiveTheTopAndBottomHalves() {
        for x in [CGFloat(0), 1680] {
            #expect(layout(x, 0) == .topHalf)
            #expect(layout(x, 155) == .topHalf)
            #expect(layout(x, 156) == (x == 0 ? .leftHalf : .rightHalf))
            #expect(layout(x, 894) == (x == 0 ? .leftHalf : .rightHalf))
            #expect(layout(x, 895) == .bottomHalf)
            #expect(layout(x, 1050) == .bottomHalf)
        }
    }

    @Test func theBottomEdgeIsNoArea() {
        #expect(layout(840, 1050) == nil)
        #expect(layout(840, 1047) == nil)
    }

    @Test func aPointOffTheDisplayIsNoArea() {
        #expect(layout(-1, 500) == nil)
        #expect(layout(840, -1) == nil)
        #expect(layout(840, 1051) == nil)
    }

    @Test func theAreaNamesTheDisplayThePointerIsOn() {
        let onSecond = SnapAreaResolver.area(at: CGPoint(x: 3598, y: 500), on: [main, second])
        #expect(onSecond == SnapArea(display: second, layout: .rightHalf))
        #expect(SnapAreaResolver.area(at: CGPoint(x: 2600, y: 2), on: [main, second]) == SnapArea(display: second, layout: .fill))
    }

    @Test func whereTwoDisplaysMeetEachKeepsTheStripAlongItsOwnEdge() {
        let both = [main, second]
        #expect(SnapAreaResolver.area(at: CGPoint(x: 1677, y: 500), on: both) == SnapArea(display: main, layout: .rightHalf))
        #expect(SnapAreaResolver.area(at: CGPoint(x: 1683, y: 500), on: both) == SnapArea(display: second, layout: .leftHalf))
        // The line itself belongs to both, and the first display has it.
        #expect(SnapAreaResolver.area(at: CGPoint(x: 1680, y: 500), on: both)?.display == main)
    }

    @Test func aDisplayThatIsNotAtTheOriginHasItsAreasAlongItsOwnEdges() {
        let above = DesktopDisplay(id: 3, frame: rect(-200, -900, 1440, 900), visibleFrame: rect(-200, -875, 1440, 875))
        #expect(SnapAreaResolver.area(at: CGPoint(x: 500, y: -899), on: [above])?.layout == .fill)
        #expect(SnapAreaResolver.area(at: CGPoint(x: -199, y: -400), on: [above])?.layout == .leftHalf)
        #expect(SnapAreaResolver.area(at: CGPoint(x: 1239, y: -10), on: [above])?.layout == .bottomHalf)
    }
}
