import CoreGraphics
import DesktopModel
@testable import Snapping
import Testing

struct SnapFrameResolverTests {
    private func frame(_ layout: SnapLayout, _ fraction: SnapFraction = .half, in visible: CGRect) -> CGRect {
        SnapFrameResolver.frame(of: layout, taking: fraction, in: visible)
    }

    private func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }

    @Test func eachLayoutOnADisplayWithNothingReserved() {
        let visible = rect(0, 0, 1680, 1050)
        #expect(frame(.leftHalf, in: visible) == rect(0, 0, 840, 1050))
        #expect(frame(.rightHalf, in: visible) == rect(840, 0, 840, 1050))
        #expect(frame(.topHalf, in: visible) == rect(0, 0, 1680, 525))
        #expect(frame(.bottomHalf, in: visible) == rect(0, 525, 1680, 525))
        #expect(frame(.fill, in: visible) == visible)
    }

    @Test func anOddLengthIsRoundedDownAndEachHalfKeepsToItsEdge() {
        let visible = rect(0, 0, 1441, 901)
        #expect(frame(.leftHalf, in: visible) == rect(0, 0, 720, 901))
        #expect(frame(.rightHalf, in: visible) == rect(721, 0, 720, 901))
        #expect(frame(.topHalf, in: visible) == rect(0, 0, 1441, 450))
        #expect(frame(.bottomHalf, in: visible) == rect(0, 451, 1441, 450))
    }

    @Test func aMenuBarAndADockAtTheBottomAreLeftAlone() {
        let visible = rect(0, 25, 1440, 805)
        #expect(frame(.topHalf, in: visible) == rect(0, 25, 1440, 402))
        #expect(frame(.bottomHalf, in: visible) == rect(0, 428, 1440, 402))
        #expect(frame(.leftHalf, in: visible) == rect(0, 25, 720, 805))
        #expect(frame(.fill, in: visible) == visible)
    }

    @Test func aDockAtTheSideIsLeftAlone() {
        let visible = rect(70, 25, 1370, 875)
        #expect(frame(.leftHalf, in: visible) == rect(70, 25, 685, 875))
        #expect(frame(.rightHalf, in: visible) == rect(755, 25, 685, 875))
    }

    @Test func aDisplayThatIsNotTheMainOneKeepsItsOrigin() {
        let visible = rect(1680, -30, 1920, 1080)
        #expect(frame(.rightHalf, in: visible) == rect(2640, -30, 960, 1080))
        #expect(frame(.bottomHalf, in: visible) == rect(1680, 510, 1920, 540))
    }

    @Test func twoThirdsAndOneThirdSitAgainstTheSameEdge() {
        let visible = rect(0, 0, 1680, 1050)
        #expect(frame(.leftHalf, .twoThirds, in: visible) == rect(0, 0, 1120, 1050))
        #expect(frame(.leftHalf, .oneThird, in: visible) == rect(0, 0, 560, 1050))
        #expect(frame(.rightHalf, .twoThirds, in: visible) == rect(560, 0, 1120, 1050))
        #expect(frame(.rightHalf, .oneThird, in: visible) == rect(1120, 0, 560, 1050))
        #expect(frame(.topHalf, .twoThirds, in: visible) == rect(0, 0, 1680, 700))
        #expect(frame(.bottomHalf, .oneThird, in: visible) == rect(0, 700, 1680, 350))
    }

    @Test func aThirdOfALengthThatDoesNotDivideIsRoundedDown() {
        let visible = rect(0, 0, 1000, 800)
        #expect(frame(.leftHalf, .twoThirds, in: visible) == rect(0, 0, 666, 800))
        #expect(frame(.rightHalf, .twoThirds, in: visible) == rect(334, 0, 666, 800))
        #expect(frame(.rightHalf, .oneThird, in: visible) == rect(667, 0, 333, 800))
    }

    @Test func fillTakesNoFraction() {
        let visible = rect(0, 25, 1440, 805)
        #expect(frame(.fill, .oneThird, in: visible) == visible)
    }

    private let main = DesktopDisplay(
        id: 1, frame: CGRect(x: 0, y: 0, width: 1680, height: 1050), visibleFrame: CGRect(x: 0, y: 25, width: 1680, height: 1025))
    private let second = DesktopDisplay(
        id: 2, frame: CGRect(x: 1680, y: 0, width: 1920, height: 1080), visibleFrame: CGRect(x: 1680, y: 0, width: 1920, height: 1080))

    private func target(_ layout: SnapLayout, for window: CGRect) -> CGRect? {
        SnapFrameResolver.target(of: layout, for: window, after: nil, on: [main, second], cyclesSizes: true)
    }

    private func display(of window: CGRect) -> CGDirectDisplayID? {
        SnapFrameResolver.display(of: window, among: [main, second])?.id
    }

    @Test func aWindowIsOnTheDisplayThatHoldsAllOfIt() {
        #expect(display(of: rect(100, 100, 500, 400)) == 1)
        #expect(display(of: rect(2000, 100, 500, 400)) == 2)
    }

    @Test func aWindowAcrossTwoDisplaysIsOnTheOneThatHoldsMostOfIt() {
        #expect(display(of: rect(1500, 100, 500, 400)) == 2)
        #expect(display(of: rect(1300, 100, 500, 400)) == 1)
    }

    @Test func aWindowPartlyOffEveryDisplayIsOnTheOneItTouches() {
        #expect(display(of: rect(3400, 900, 500, 400)) == 2)
    }

    @Test func aWindowOnNoDisplayCountsAsOnTheMainOne() {
        #expect(display(of: rect(9000, 9000, 500, 400)) == 1)
    }

    @Test func withNoDisplayThereIsNoTarget() {
        #expect(SnapFrameResolver.display(of: rect(0, 0, 10, 10), among: []) == nil)
        #expect(SnapFrameResolver.target(of: .leftHalf, for: rect(0, 0, 10, 10), after: nil, on: [], cyclesSizes: true) == nil)
    }

    @Test func theTargetIsOnTheWindowsDisplayInItsVisibleFrame() {
        #expect(target(.leftHalf, for: rect(100, 100, 500, 400)) == rect(0, 25, 840, 1025))
        #expect(target(.fill, for: rect(2000, 100, 500, 400)) == second.visibleFrame)
    }
}
