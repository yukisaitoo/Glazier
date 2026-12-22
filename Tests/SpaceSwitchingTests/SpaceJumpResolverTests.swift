import DesktopModel
import SpaceSwitching
import Testing

@Suite struct SpaceJumpResolverTests {
    private let settings = SpaceSettings(isEnabled: true, isSmooth: false, overridesSwipe: false, detectsOverlays: true)

    private func window(on spaces: [UInt64], isMinimized: Bool = false, isOfHiddenApp: Bool = false) -> DesktopWindow {
        DesktopWindow(
            id: 7, processID: 70, bundleIdentifier: "com.example.app", title: "A window", frame: nil, spaceIDs: spaces,
            isMinimized: isMinimized, isFullscreen: false, isOfHiddenApp: isOfHiddenApp, isInactiveTab: false, focusRank: 0)
    }

    /// One display with three desktops, showing the one at `current`.
    private func oneDisplay(current: UInt64) -> [DesktopSpaceRow] {
        [DesktopSpaceRow(displayIdentifier: "A1B2", spaces: [.init(id: 4), .init(id: 44), .init(id: 61)], current: current)]
    }

    private func jump(
        to window: DesktopWindow, rows: [DesktopSpaceRow], settings: SpaceSettings? = nil, isGestureUp: Bool = false
    ) -> SpaceJumpResolver.Jump? {
        SpaceJumpResolver.jump(to: window, rows: rows, settings: settings ?? self.settings, isGestureUp: isGestureUp)
    }

    @Test func aWindowOnTheNextSpaceIsOneAway() {
        let jump = jump(to: window(on: [44]), rows: oneDisplay(current: 4))
        #expect(jump == .init(displayIdentifier: "A1B2", space: 44, otherSpaces: [4, 61], index: 1, distance: 1))
    }

    @Test func aWindowSeveralSpacesToTheLeftIsThatFarAway() {
        let jump = jump(to: window(on: [4]), rows: oneDisplay(current: 61))
        #expect(jump == .init(displayIdentifier: "A1B2", space: 4, otherSpaces: [44, 61], index: 0, distance: -2))
    }

    @Test func aWindowOnTheSpaceThatIsShowingNeedsNoJump() {
        #expect(jump(to: window(on: [44]), rows: oneDisplay(current: 44)) == nil)
    }

    @Test func aWindowOnAnotherDisplaysHiddenSpaceJumpsOnThatDisplay() {
        let rows = oneDisplay(current: 4) + [
            DesktopSpaceRow(displayIdentifier: "C3D4", spaces: [.init(id: 80), .init(id: 81)], current: 80)
        ]
        let jump = jump(to: window(on: [81]), rows: rows)
        #expect(jump == .init(displayIdentifier: "C3D4", space: 81, otherSpaces: [80], index: 1, distance: 1))
    }

    @Test func aWindowOnAnotherDisplaysShowingSpaceNeedsNoJump() {
        let rows = oneDisplay(current: 4) + [DesktopSpaceRow(displayIdentifier: "C3D4", spaces: [.init(id: 80)], current: 80)]
        #expect(jump(to: window(on: [80]), rows: rows) == nil)
    }

    @Test func theQuickSlideLeavesThePickToMacOS() {
        var settings = settings
        settings.isSmooth = true
        #expect(jump(to: window(on: [44]), rows: oneDisplay(current: 4), settings: settings) == nil)
    }

    @Test func theJumpCanBeTurnedOff() {
        var settings = settings
        settings.jumpsToPickedWindow = false
        #expect(jump(to: window(on: [44]), rows: oneDisplay(current: 4), settings: settings) == nil)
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
        #expect(jump(to: window(on: [44]), rows: onADesktop)?.otherSpaces == [4, 70])
    }

    @Test func aRowThatDoesNotListItsOwnCurrentSpaceIsNotJumpedOn() {
        let rows = [DesktopSpaceRow(displayIdentifier: "A1B2", spaces: [.init(id: 4), .init(id: 44)], current: 99)]
        #expect(jump(to: window(on: [44]), rows: rows) == nil)
    }
}
