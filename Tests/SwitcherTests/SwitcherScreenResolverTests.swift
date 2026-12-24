import CoreGraphics
import DesktopModel
@testable import Switcher
import Testing

@Suite struct SwitcherScreenResolverTests {
    /// The main display, with a second one to its right.
    private let main = DesktopDisplay(
        id: 1, frame: CGRect(x: 0, y: 0, width: 1680, height: 1050), visibleFrame: CGRect(x: 0, y: 25, width: 1680, height: 1025))
    private let second = DesktopDisplay(
        id: 2, frame: CGRect(x: 1680, y: 0, width: 1920, height: 1080), visibleFrame: CGRect(x: 1680, y: 0, width: 1920, height: 1080))

    private func display(
        _ showOn: SwitcherScreenResolver.ShowOn, window: CGRect? = nil, pointer: CGPoint = .zero, menuBar: CGDirectDisplayID? = nil
    ) -> CGDirectDisplayID? {
        SwitcherScreenResolver.display(
            showOn, displays: [main, second], focusedWindowFrame: window, pointer: pointer, displayWithActiveMenuBar: menuBar)?.id
    }

    @Test func theScreenWithTheMenuBarIsTheMainDisplay() {
        let onTheSecond = CGRect(x: 2000, y: 100, width: 400, height: 300)
        #expect(display(.screenWithMenuBar, window: onTheSecond, pointer: CGPoint(x: 2500, y: 500)) == 1)
    }

    @Test func theScreenWithThePointerIsTheOneThePointerIsOn() {
        #expect(display(.screenWithPointer, pointer: CGPoint(x: 2500, y: 500)) == 2)
        #expect(display(.screenWithPointer, pointer: CGPoint(x: 100, y: 500)) == 1)
        #expect(display(.screenWithPointer, pointer: CGPoint(x: -50, y: -50)) == 1)
    }

    @Test func theActiveScreenIsTheOneMostOfTheFocusedWindowIsOn() {
        #expect(display(.activeScreen, window: CGRect(x: 2000, y: 100, width: 400, height: 300)) == 2)
        #expect(display(.activeScreen, window: CGRect(x: 1500, y: 100, width: 400, height: 300)) == 2)
        #expect(display(.activeScreen, window: CGRect(x: 1400, y: 100, width: 400, height: 300)) == 1)
    }

    @Test func withNoFocusedWindowTheActiveScreenIsTheOneWithTheLitMenuBar() {
        #expect(display(.activeScreen, menuBar: 2) == 2)
        #expect(display(.activeScreen, window: CGRect(x: 9000, y: 9000, width: 10, height: 10), menuBar: 2) == 2)
    }

    @Test func theLitMenuBarSaysTheUserHasLeftTheLastFocusedWindow() {
        let onTheMain = CGRect(x: 100, y: 100, width: 400, height: 300)
        #expect(display(.activeScreen, window: onTheMain, menuBar: 2) == 2)
        #expect(display(.activeScreen, window: onTheMain, menuBar: 1) == 1)
        // across both displays, the larger part still decides
        #expect(display(.activeScreen, window: CGRect(x: 1400, y: 100, width: 400, height: 300), menuBar: 2) == 1)
    }

    @Test func failingAllThatItIsTheMainDisplay() {
        #expect(display(.activeScreen) == 1)
        #expect(display(.activeScreen, menuBar: 77) == 1)
    }

    @Test func withNoDisplayThereIsNoAnswer() {
        for showOn in SwitcherScreenResolver.ShowOn.allCases {
            #expect(SwitcherScreenResolver.display(
                showOn, displays: [], focusedWindowFrame: nil, pointer: .zero, displayWithActiveMenuBar: nil) == nil)
        }
    }
}
