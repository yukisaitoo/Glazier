import DesktopModel
@testable import SpaceSwitching
import Testing
import TestSupport

@Suite struct SpaceJumpResolverTests {
    private func window(on spaces: [UInt64], isMinimized: Bool = false, isOfHiddenApp: Bool = false) -> DesktopWindow {
        .madeUp(7, spaceIDs: spaces, isMinimized: isMinimized, isOfHiddenApp: isOfHiddenApp)
    }

    /// One display with three desktops, showing the one at `current`.
    private func oneDisplay(current: UInt64) -> [DesktopSpaceRow] {
        [DesktopSpaceRow(displayIdentifier: "A1B2", spaces: [.init(id: 4), .init(id: 44), .init(id: 61)], current: current)]
    }

    private func jump(
        to window: DesktopWindow, rows: [DesktopSpaceRow], pointerDisplay: String? = "A1B2", isGestureUp: Bool = false
    ) -> SpaceJumpResolver.Jump? {
        SpaceJumpResolver.jump(to: window, rows: rows, pointerDisplay: pointerDisplay, isGestureUp: isGestureUp)
    }

    private func next(after jump: SpaceJumpResolver.Jump?, rows: [DesktopSpaceRow], pointerDisplay: String? = "A1B2") throws
        -> SpaceJumpResolver.Next {
        SpaceJumpResolver.next(after: try #require(jump), rows: rows, pointerDisplay: pointerDisplay)
    }

    @Test func aWindowOnTheNextSpaceIsOneAway() {
        let jump = jump(to: window(on: [44]), rows: oneDisplay(current: 4))
        #expect(jump == .init(displayIdentifier: "A1B2", space: 44, current: 4, index: 1, distance: 1))
    }

    @Test func aWindowSeveralSpacesToTheLeftIsThatFarAway() {
        let jump = jump(to: window(on: [4]), rows: oneDisplay(current: 61))
        #expect(jump == .init(displayIdentifier: "A1B2", space: 4, current: 61, index: 0, distance: -2))
    }

    @Test func aWindowOnTheSpaceThatIsShowingNeedsNoJump() {
        #expect(jump(to: window(on: [44]), rows: oneDisplay(current: 44)) == nil)
    }

    /// The faked swipe moves the display the pointer is on.
    @Test func aWindowOnAnotherDisplayIsJumpedToOnlyWithThePointerThere() {
        let rows = oneDisplay(current: 4) + [
            DesktopSpaceRow(displayIdentifier: "C3D4", spaces: [.init(id: 80), .init(id: 81)], current: 80)
        ]
        #expect(jump(to: window(on: [81]), rows: rows) == nil)
        #expect(jump(to: window(on: [81]), rows: rows, pointerDisplay: nil) == nil)
        let there = jump(to: window(on: [81]), rows: rows, pointerDisplay: "C3D4")
        #expect(there == .init(displayIdentifier: "C3D4", space: 81, current: 80, index: 1, distance: 1))
    }

    @Test func displaysThatShareTheirSpacesAreOneRowWhateverThePointerIsOn() {
        let rows = [DesktopSpaceRow(displayIdentifier: "Main", spaces: [.init(id: 4), .init(id: 44)], current: 4)]
        #expect(jump(to: window(on: [44]), rows: rows)?.distance == 1)
    }

    @Test func aWindowOnAnotherDisplaysShowingSpaceNeedsNoJump() {
        let rows = oneDisplay(current: 4) + [DesktopSpaceRow(displayIdentifier: "C3D4", spaces: [.init(id: 80)], current: 80)]
        #expect(jump(to: window(on: [80]), rows: rows) == nil)
    }

    @Test func nothingJumpsUnderMissionControl() {
        #expect(jump(to: window(on: [44]), rows: oneDisplay(current: 4), isGestureUp: true) == nil)
    }

    @Test func aMinimisedWindowAndAWindowOfAHiddenAppAreLeftToMacOS() {
        #expect(jump(to: window(on: [44], isMinimized: true), rows: oneDisplay(current: 4)) == nil)
        #expect(jump(to: window(on: [44], isOfHiddenApp: true), rows: oneDisplay(current: 4)) == nil)
    }

    @Test func aWindowOnNoKnownSpaceOrOnSeveralIsLeftToMacOS() {
        #expect(jump(to: window(on: []), rows: oneDisplay(current: 4)) == nil)
        #expect(jump(to: window(on: [44, 61]), rows: oneDisplay(current: 4)) == nil)
    }

    @Test func aWindowWhoseSpaceIsInNoRowIsLeftToMacOS() {
        #expect(jump(to: window(on: [99]), rows: oneDisplay(current: 4)) == nil)
        #expect(jump(to: window(on: [44]), rows: []) == nil)
    }

    @Test func aFullScreenSpaceIsNeitherJumpedToNorJumpedFrom() {
        let spaces: [DesktopSpaceRow.Space] = [.init(id: 4), .init(id: 44), .init(id: 70, isDesktop: false)]
        let onADesktop = [DesktopSpaceRow(displayIdentifier: "A1B2", spaces: spaces, current: 4)]
        let inFullScreen = [DesktopSpaceRow(displayIdentifier: "A1B2", spaces: spaces, current: 70)]
        #expect(jump(to: window(on: [70]), rows: onADesktop) == nil)
        #expect(jump(to: window(on: [44]), rows: inFullScreen) == nil)
        #expect(jump(to: window(on: [44]), rows: onADesktop)?.distance == 1)
    }

    @Test func aFullScreenSpaceIsNotCrossed() {
        let spaces: [DesktopSpaceRow.Space] = [.init(id: 4), .init(id: 70, isDesktop: false), .init(id: 44)]
        let rows = [DesktopSpaceRow(displayIdentifier: "A1B2", spaces: spaces, current: 4)]
        #expect(jump(to: window(on: [44]), rows: rows) == nil)
    }

    @Test func aRowThatDoesNotListItsOwnCurrentSpaceIsNotJumpedOn() {
        let rows = [DesktopSpaceRow(displayIdentifier: "A1B2", spaces: [.init(id: 4), .init(id: 44)], current: 99)]
        #expect(jump(to: window(on: [44]), rows: rows) == nil)
    }

    @Test func aJumpOfTwoTakesASecondStepAndArrives() throws {
        let first = jump(to: window(on: [61]), rows: oneDisplay(current: 4))
        let rest = SpaceJumpResolver.Jump(displayIdentifier: "A1B2", space: 61, current: 44, index: 2, distance: 1)
        #expect(first?.distance == 2)
        #expect(try next(after: first, rows: oneDisplay(current: 44)) == .step(rest))
        #expect(try next(after: rest, rows: oneDisplay(current: 61)) == .arrived)
    }

    /// Another display's Space changed. A second step now could come on top of the one under way.
    @Test func aChangeThatDidNotMoveThisDisplayIsWaitedOut() throws {
        let first = jump(to: window(on: [61]), rows: oneDisplay(current: 4))
        #expect(try next(after: first, rows: oneDisplay(current: 4)) == .wait)
    }

    @Test func aDisplayThatGotNoNearerEndsTheJump() throws {
        let first = jump(to: window(on: [61]), rows: oneDisplay(current: 44))
        #expect(try next(after: first, rows: oneDisplay(current: 4)) == .giveUp)
    }

    @Test func aPointerOrADisplayThatWentAwayMidwayEndsTheJump() throws {
        let other = DesktopSpaceRow(displayIdentifier: "C3D4", spaces: [.init(id: 80)], current: 80)
        let first = jump(to: window(on: [61]), rows: oneDisplay(current: 4) + [other])
        #expect(try next(after: first, rows: oneDisplay(current: 44) + [other], pointerDisplay: "C3D4") == .giveUp)
        #expect(try next(after: first, rows: [other]) == .giveUp)
    }
}
