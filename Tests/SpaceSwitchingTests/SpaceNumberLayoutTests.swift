import Foundation
@testable import SpaceSwitching
import Testing

@Suite struct SpaceNumberLayoutTests {
    private typealias Screen = SpaceNumberLayout.Screen

    // A built-in screen with a menu bar and a Dock, and a second screen to its right with a menu bar only.
    private let builtIn = Screen(
        frame: CGRect(x: 0, y: 0, width: 1512, height: 982), visibleFrame: CGRect(x: 0, y: 70, width: 1512, height: 880), display: "A"
    )
    private let second = Screen(
        frame: CGRect(x: 1512, y: 0, width: 2560, height: 1440), visibleFrame: CGRect(x: 1512, y: 0, width: 2560, height: 1410),
        display: "B"
    )

    private func frame(_ pointer: CGPoint, display: String? = nil, fallback: Screen? = nil) -> CGRect? {
        SpaceNumberLayout.frame(display: display, pointer: pointer, screens: [builtIn, second], fallback: fallback)
    }

    @Test func theBoxIsCenteredOnTheUsablePartOfTheScreen() {
        #expect(frame(CGPoint(x: 100, y: 100)) == CGRect(x: 686, y: 440, width: 140, height: 140))
    }

    @Test func theBoxGoesToTheScreenThePointerIsOn() {
        #expect(frame(CGPoint(x: 2000, y: 700)) == CGRect(x: 2722, y: 635, width: 140, height: 140))
    }

    /// A window picked on the other display switches that one, and the pointer can leave the display a step was made on.
    @Test func theDisplayThatSwitchedBeatsThePointer() {
        #expect(frame(CGPoint(x: 100, y: 100), display: "B") == frame(CGPoint(x: 2000, y: 700)))
        #expect(frame(CGPoint(x: 2000, y: 700), display: "A") == frame(CGPoint(x: 100, y: 100)))
    }

    @Test func aNameNoScreenHasLeavesItToThePointer() {
        #expect(frame(CGPoint(x: 2000, y: 700), display: "Main") == frame(CGPoint(x: 2000, y: 700)))
        let unnamed = Screen(frame: builtIn.frame, visibleFrame: builtIn.visibleFrame)
        #expect(SpaceNumberLayout.frame(display: nil, pointer: CGPoint(x: 2000, y: 700), screens: [unnamed, second], fallback: nil)
            == frame(CGPoint(x: 2000, y: 700)))
    }

    @Test func aPointerOnTheTopEdgeIsOnThatScreen() {
        #expect(frame(CGPoint(x: 100, y: 982)) == frame(CGPoint(x: 100, y: 100)))
        #expect(frame(CGPoint(x: 2000, y: 1440)) == frame(CGPoint(x: 2000, y: 700)))
    }

    @Test func aPointerOnNoScreenUsesTheFallback() {
        #expect(frame(CGPoint(x: -50, y: 5000), fallback: second) == frame(CGPoint(x: 2000, y: 700)))
        #expect(frame(CGPoint(x: -50, y: 5000)) == nil)
    }
}
