import CoreGraphics
import DesktopModel
@testable import Snapping
import Testing

/// Presses of a shortcut one after another, through the history, the repeat policy and the frame resolver, on a
/// window that takes whatever frame it is given unless it has a smallest width.
private final class PressedWindow {
    let display = DesktopDisplay(
        id: 1, frame: CGRect(x: 0, y: 0, width: 1680, height: 1050), visibleFrame: CGRect(x: 0, y: 0, width: 1680, height: 1050))
    let history = SnapHistory()
    var frame = CGRect(x: 200, y: 150, width: 700, height: 500)
    var smallestWidth: CGFloat = 0
    var cyclesSizes = true
    /// How many presses changed nothing because the window was already at its target.
    var pressesThatWroteNothing = 0

    @discardableResult
    func press(_ layout: SnapLayout) -> CGRect {
        let last = history.last(of: 7, nowAt: frame)
        guard let target = SnapFrameResolver.target(of: layout, for: frame, after: last, on: [display], cyclesSizes: cyclesSizes) else {
            return frame
        }
        if target == frame { pressesThatWroteNothing += 1 }
        let before = frame
        frame = CGRect(x: target.minX, y: target.minY, width: max(target.width, smallestWidth), height: target.height)
        history.record(layout, endingAt: frame, from: before, for: 7)
        return frame
    }
}

struct SnapCycleTests {
    private func widths(_ window: PressedWindow, _ layout: SnapLayout, presses: Int) -> [CGFloat] {
        (0..<presses).map { _ in window.press(layout).width }
    }

    @Test func theLeftHalfPressedFourTimesGoesHalfTwoThirdsOneThirdHalf() {
        let window = PressedWindow()
        #expect(widths(window, .leftHalf, presses: 4) == [840, 1120, 560, 840])
        #expect(window.frame.minX == 0)
    }

    @Test func theRightHalfCyclesAgainstTheRightEdge() {
        let window = PressedWindow()
        let frames = (0..<4).map { _ in window.press(.rightHalf) }
        #expect(frames.map(\.width) == [840, 1120, 560, 840])
        #expect(frames.allSatisfy { $0.maxX == 1680 })
    }

    @Test func theTopAndBottomHalvesCycleTheirHeight() {
        let top = PressedWindow(), bottom = PressedWindow()
        #expect((0..<4).map { _ in top.press(.topHalf).height } == [525, 700, 350, 525])
        let frames = (0..<4).map { _ in bottom.press(.bottomHalf) }
        #expect(frames.map(\.height) == [525, 700, 350, 525])
        #expect(frames.allSatisfy { $0.maxY == 1050 && $0.width == 1680 })
    }

    @Test func aWindowMovedByHandStartsAgainAtAHalf() {
        let window = PressedWindow()
        window.press(.leftHalf)
        window.press(.leftHalf)
        window.frame = window.frame.offsetBy(dx: 30, dy: 0)
        #expect(window.press(.leftHalf).width == 840)
        #expect(window.press(.leftHalf).width == 1120)
    }

    @Test func anotherLayoutStartsAtAHalfAndSoDoesComingBack() {
        let window = PressedWindow()
        window.press(.leftHalf)
        window.press(.leftHalf)
        #expect(window.press(.rightHalf) == CGRect(x: 840, y: 0, width: 840, height: 1050))
        #expect(window.press(.leftHalf).width == 840)
    }

    @Test func aWindowThatTakesAnotherSizeThanAskedStillCycles() {
        let window = PressedWindow()
        window.smallestWidth = 900
        // Asked for 840, 1120, 560, 840: it takes 900 where less is asked, and the count goes on all the same.
        #expect(widths(window, .leftHalf, presses: 5) == [900, 1120, 900, 900, 1120])
    }

    @Test func aWindowPutOnTheHalfByHandGoesToTwoThirdsOnTheSecondPress() {
        let window = PressedWindow()
        window.frame = CGRect(x: 0, y: 0, width: 840, height: 1050)
        #expect(window.press(.leftHalf).width == 840)
        #expect(window.pressesThatWroteNothing == 1)
        #expect(window.press(.leftHalf).width == 1120)
    }

    @Test func fillTheScreenPressedTwiceChangesNothingTheSecondTime() {
        let window = PressedWindow()
        #expect(window.press(.fill) == window.display.visibleFrame)
        #expect(window.press(.fill) == window.display.visibleFrame)
        #expect(window.pressesThatWroteNothing == 1)
    }

    @Test func withCyclingOffAHalfStaysAHalf() {
        let window = PressedWindow()
        window.cyclesSizes = false
        #expect(widths(window, .leftHalf, presses: 3) == [840, 840, 840])
        #expect(window.pressesThatWroteNothing == 2)
    }
}
