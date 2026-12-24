import CoreGraphics
import DesktopModel
@testable import Snapping
import Testing

/// Presses of a shortcut one after another on one made-up window, each a whole `SnapRequest`.
private final class PressedWindow {
    let screen = rect(0, 0, 1680, 1050)
    let window = MadeUpWindow(rect(200, 150, 700, 500))
    private let history = SnapHistory()
    private let cyclesSizes: Bool

    init(cyclesSizes: Bool = true) {
        self.cyclesSizes = cyclesSizes
    }

    @discardableResult
    func press(_ layout: SnapLayout) -> SnapOutcome {
        let display = DesktopDisplay(id: 1, frame: screen, visibleFrame: screen)
        let request = SnapRequest(
            windowID: 7, layout: layout, displays: [display], cyclesSizes: cyclesSizes, bundleIdentifier: nil,
            assistiveTechnologyIsOn: false)
        return request.run(on: window, history: history).outcome
    }

    /// The window's frame after each of `presses` presses.
    func frames(_ layout: SnapLayout, presses: Int) -> [CGRect] {
        (0..<presses).map { _ in
            press(layout)
            return window.current
        }
    }
}

struct SnapCycleTests {
    @Test func theLeftHalfPressedFourTimesGoesHalfTwoThirdsOneThirdHalf() {
        let frames = PressedWindow().frames(.leftHalf, presses: 4)
        #expect(frames.map(\.width) == [840, 1120, 560, 840])
        #expect(frames.allSatisfy { $0.minX == 0 })
    }

    @Test func theRightHalfCyclesAgainstTheRightEdge() {
        let frames = PressedWindow().frames(.rightHalf, presses: 4)
        #expect(frames.map(\.width) == [840, 1120, 560, 840])
        #expect(frames.allSatisfy { $0.maxX == 1680 })
    }

    @Test func theTopAndBottomHalvesCycleTheirHeight() {
        #expect(PressedWindow().frames(.topHalf, presses: 4).map(\.height) == [525, 700, 350, 525])
        let frames = PressedWindow().frames(.bottomHalf, presses: 4)
        #expect(frames.map(\.height) == [525, 700, 350, 525])
        #expect(frames.allSatisfy { $0.maxY == 1050 && $0.width == 1680 })
    }

    @Test func aWindowMovedByHandStartsAgainAtAHalf() {
        let pressed = PressedWindow()
        _ = pressed.frames(.leftHalf, presses: 2)
        pressed.window.current.origin.x += 30
        #expect(pressed.frames(.leftHalf, presses: 2).map(\.width) == [840, 1120])
    }

    @Test func anotherLayoutStartsAtAHalfAndSoDoesComingBack() {
        let pressed = PressedWindow()
        _ = pressed.frames(.leftHalf, presses: 2)
        #expect(pressed.press(.rightHalf) == .placed(rect(840, 0, 840, 1050)))
        #expect(pressed.press(.leftHalf) == .placed(rect(0, 0, 840, 1050)))
    }

    @Test func aWindowThatTakesAnotherSizeThanAskedStillCycles() {
        let pressed = PressedWindow()
        pressed.window.sizeRule = { size, _ in CGSize(width: max(size.width, 900), height: size.height) }
        // Asked for 840, 1120, 560, 840: it takes 900 where less is asked, and the count goes on all the same.
        #expect(pressed.frames(.leftHalf, presses: 5).map(\.width) == [900, 1120, 900, 900, 1120])
    }

    @Test func fillTheScreenPressedTwiceChangesNothingTheSecondTime() {
        let pressed = PressedWindow()
        #expect(pressed.press(.fill) == .placed(pressed.screen))
        #expect(pressed.press(.fill) == .alreadyThere)
    }

    @Test func withCyclingOffAHalfStaysAHalf() {
        let pressed = PressedWindow(cyclesSizes: false)
        #expect(pressed.press(.leftHalf) == .placed(rect(0, 0, 840, 1050)))
        #expect(pressed.press(.leftHalf) == .alreadyThere)
        #expect(pressed.press(.leftHalf) == .alreadyThere)
    }
}
