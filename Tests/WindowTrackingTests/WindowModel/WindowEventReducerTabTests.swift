import CoreGraphics
import Foundation
import Testing
@testable import WindowTracking

/// A window with tabs has one tile, the tab in front, and it follows from the Spaces alone: a background tab is on none.
/// See docs/window-tracking/tabs.md. The orders of events are those macOS was seen to send.
struct WindowEventReducerTabTests {
    private static let terminal: pid_t = 500, other: pid_t = 700
    /// The tabs of one window, and a tab nobody has seen yet.
    private static let front: CGWindowID = 10, back: CGWindowID = 11, new: CGWindowID = 12
    /// Another app's window, used last before the tabs.
    private static let elsewhere: CGWindowID = 90

    private static func tab(_ wid: CGWindowID, order: Int, inFront: Bool, space: UInt64 = 1) -> TrackedWindow {
        var tab = trackedWindow(wid, terminal, order: order, spaceIds: inFront ? [space] : [], isOrderedIn: inFront)
        tab.spaceMembershipObservation = .known(tab.spaceIds)
        return tab
    }

    private static func state(_ windows: [TrackedWindow]) -> TrackedWindowState {
        var state = TrackedWindowState()
        state.windows = windows
        state.visibleSpaces = [1]
        state.frontmostPid = terminal
        return state
    }

    /// One Terminal window with two tabs, in front of another app's window.
    private static func runner() -> TestReducerRunner {
        TestReducerRunner(initial: state([
            tab(front, order: 0, inFront: true), trackedWindow(elsewhere, other, order: 1, isOrderedIn: true),
            tab(back, order: 2, inFront: false)
        ]))
    }

    private static func goes(_ wid: CGWindowID, at now: TimeInterval) -> TestReducerRunner.Step {
        .input(.spaceMembershipChanged(wid: wid, spaceId: 1, added: false, now: now, inSpaceTransition: false))
    }

    private static func comes(_ wid: CGWindowID, at now: TimeInterval) -> TestReducerRunner.Step {
        .input(.spaceMembershipChanged(wid: wid, spaceId: 1, added: true, now: now, inSpaceTransition: false))
    }

    private static func lands(_ wid: CGWindowID, on spaces: [UInt64], isOrderedIn: Bool) -> [TestReducerRunner.Step] {
        [.track(trackedWindow(wid, terminal, order: 0)),
         .input(.discoveryLanded(wid: wid, accepted: true, newlyTracked: true, spaceMembership: .known(spaces),
                                 isOrderedIn: isOrderedIn))]
    }

    @Test func onlyTheTabInFrontIsListed() {
        #expect(Self.runner().listed == [Self.front, Self.elsewhere])
    }

    /// The two halves of a switch come in either order, up to a quarter of a second apart.
    @Test(arguments: [true, false])
    func aSwitchToAKnownTabSwapsTheTileAndTheFocus(leavesFirst: Bool) {
        let runner = Self.runner()
        let halves = [Self.goes(Self.front, at: 10), Self.comes(Self.back, at: 10)]
        runner.run(leavesFirst ? halves : halves.reversed())
        #expect(runner.listed == [Self.back, Self.elsewhere])
        // Before the app has said which window has the focus: a snap must not go to the other app's window.
        #expect(runner.state.mruFrontWid == Self.back)
    }

    /// The full check had taken the tab for gone, and no word from the user says otherwise.
    @Test func aTabThatComesForwardInAnotherAppDoesNotTakeTheFocus() {
        let runner = Self.runner()
        runner.run([.input(.appActivated(pid: Self.other, now: 9)), .input(.attentionCommitted(wid: Self.elsewhere, at: 9)),
                    .input(.cgsWindowListsRead(visible: [Self.front], all: [Self.front], queried: [Self.front, Self.back])),
                    Self.goes(Self.front, at: 10), Self.comes(Self.back, at: 10)])
        #expect(runner.listed == [Self.back, Self.elsewhere])
        #expect(runner.state.mruFrontWid == Self.elsewhere)
    }

    /// The known cost: from the leave until the new tab is found, the window has no tile.
    @Test func aNewTabIsLookedForAtOnceAndTakesTheTileWhenItIsFound() {
        let runner = Self.runner()
        runner.run([.input(.windowCreated(wid: Self.new, now: 10, inSpaceTransition: false)),
                    Self.comes(Self.new, at: 10.01), Self.goes(Self.front, at: 10.02)])
        #expect(runner.requests.contains(.discoverWindow(wid: Self.new)))
        #expect(runner.listed == [Self.elsewhere])
        runner.run(Self.lands(Self.new, on: [1], isOrderedIn: true))
        #expect(runner.listed == [Self.new, Self.elsewhere])
    }

    /// It joins the Space and is not created: that is the user going to a tab that was there before Glazier.
    @Test func aTabSeenForTheFirstTimeTakesTheTileAndTheFocus() {
        let runner = Self.runner()
        runner.run([Self.comes(Self.new, at: 10), Self.goes(Self.front, at: 10.01)])
        #expect(runner.requests.contains(.discoverWindow(wid: Self.new)))
        runner.run(Self.lands(Self.new, on: [1], isOrderedIn: true))
        #expect(runner.listed == [Self.new, Self.elsewhere])
        #expect(runner.state.mruFrontWid == Self.new)
    }

    /// Two new tabs in quick succession: the first is in the background before it is found, and its answer is old.
    @Test func aTabThatWentToTheBackBeforeItWasFoundIsNotListed() {
        let runner = Self.runner()
        runner.run([.input(.windowCreated(wid: Self.new, now: 10, inSpaceTransition: false)), Self.comes(Self.new, at: 10),
                    Self.goes(Self.front, at: 10), .input(.windowCreated(wid: 13, now: 10.1, inSpaceTransition: false)),
                    Self.comes(13, at: 10.1), Self.goes(Self.new, at: 10.1)])
        runner.run(Self.lands(Self.new, on: [1], isOrderedIn: true) + Self.lands(13, on: [1], isOrderedIn: true))
        #expect(runner.listed == [13, Self.elsewhere])
    }

    @Test func closingTheTabInFrontShowsTheNext() {
        let runner = Self.runner()
        runner.run([Self.goes(Self.front, at: 10), Self.comes(Self.back, at: 10), .input(.windowDestroyed(wid: Self.front))])
        #expect(runner.listed == [Self.back, Self.elsewhere])
        #expect(runner.state.mruFrontWid == Self.back)
    }

    /// The tab dragged out keeps its Space and the one behind it joins.
    @Test func aTabDraggedOutIsAWindowOfItsOwn() {
        let runner = Self.runner()
        runner.run([Self.comes(Self.back, at: 10)])
        #expect(runner.listed == [Self.front, Self.back, Self.elsewhere])
    }

    /// macOS marks every tab of a minimized window as minimized.
    @Test func aMinimizedWindowKeepsOneTile() {
        let runner = Self.runner()
        let frame = runner.state.windows[0]
        let minimized = [Self.front, Self.back].map {
            WsWindowSnapshot(wid: $0, position: frame.position ?? .zero, size: frame.size ?? .zero, isFullscreen: false,
                             isVisible: false, isMinimized: true)
        }
        runner.run([.input(.windowOrderedOut(wid: Self.front, inSpaceTransition: false)),
                    .input(.windowOrderedOut(wid: Self.back, inSpaceTransition: false)), .input(.windowServerStateRead(minimized))])
        #expect(runner.state.window(Self.back)?.isMinimized == true)
        #expect(runner.listed == [Self.front, Self.elsewhere])
    }

    /// The full check runs when the switcher opens.
    @Test func theFullCheckKeepsOneTileAlsoForAHiddenApp() {
        let runner = Self.runner()
        for isHidden in [false, true] {
            var state = runner.state
            state.apps[Self.terminal] = ApplicationState(pid: Self.terminal, bundleIdentifier: nil, localizedName: nil, isHidden: isHidden)
            if isHidden { state.windows[0].isOrderedIn = false }
            let all: Set<CGWindowID> = [Self.front, Self.elsewhere]
            let checked = TestReducerRunner(initial: state).run([
                .input(.cgsWindowListsRead(visible: isHidden ? [Self.elsewhere] : all, all: all, queried: all.union([Self.back])))
            ])
            #expect(checked.listed == [Self.front, Self.elsewhere], "app hidden: \(isHidden)")
        }
    }

    /// Selected after the full check has taken it for gone, the tab is back at once.
    @Test func aBackgroundTabTheFullCheckJudgedComesForward() {
        let runner = Self.runner()
        runner.run([.input(.cgsWindowListsRead(visible: [Self.front], all: [Self.front], queried: [Self.front, Self.back])),
                    Self.goes(Self.front, at: 10), Self.comes(Self.back, at: 10)])
        #expect(runner.listed.contains(Self.back))
    }

    /// Windows snapped to one frame look the same in every way but their Spaces, and each has a background tab.
    @Test func windowsAtOneFrameAreNeverTakenForEachOthersTabs() {
        let fronts: [CGWindowID] = [20, 22, 24]
        let runner = TestReducerRunner(initial: Self.state(fronts.enumerated().flatMap { index, wid in
            [Self.tab(wid, order: index, inFront: true), Self.tab(wid + 1, order: 3 + index, inFront: false)]
        }))
        #expect(runner.listed == fronts)
        runner.run([Self.goes(22, at: 10), Self.comes(23, at: 10)])
        #expect(runner.listed == [20, 23, 24])
    }
}
