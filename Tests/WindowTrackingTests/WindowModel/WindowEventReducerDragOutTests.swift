import XCTest
@testable import WindowTracking

/// A join that is a tab switch, told from a tab dragged out of its window.
final class WindowEventReducerDragOutTests: XCTestCase {
    /// A tab torn out of its window is still at the parent's frame when the first check runs, 0.4s after its
    /// join, and no leave pairs with that join because the parent's active tab never moved. The first check must
    /// stay undecided on "same frame": calling it a switch would end the checks before the no-leave test, which
    /// needs the pairing window to have elapsed, can run, and the torn-out window would stay hidden in the group.
    func testASameFrameDragOutIsConfirmedOnceThePairingWindowElapses() {
        var s = terminalState(windows: [terminalTab(100, spaceIds: [3], lastFocusOrder: 0),
                                terminalTab(101, spaceIds: [], lastFocusOrder: 1)])
        s.formGroup([100, 101], representative: 100, reason: "test")
        let harness = TestReducerRunner(initial: s)
        harness.run([
            .input(.spaceMembershipChanged(wid: 101, spaceId: 3, added: true, now: 10.0, inSpaceTransition: false)),
            .input(.dragOutCheck(wid: 101, previousRepWid: 100, attempt: 0)),
        ])
        XCTAssertNotNil(harness.state.groups.groupId(of: 101), "nothing is decided at the first check")
        XCTAssertTrue(harness.pendingTimers.contains {
            if case .scheduleDragOutCheck(101, 100, 1) = $0 { return true } else { return false }
        }, "the first check must schedule the second: \(harness.pendingTimers)")
        harness.run([.input(.dragOutCheck(wid: 101, previousRepWid: 100, attempt: 1))])
        XCTAssertNil(harness.state.groups.groupId(of: 101))
    }

    /// A→B→A inside the drag-out window: the user switches to tab B and straight back to A. B's leave clears
    /// its handover edge and normalize lends it the group's Space, so at B's second check A stands genuinely
    /// on the Space and B appears to share it. B left again: it is a background tab, not a torn-out window,
    /// and splitting it off would leave a ghost tile.
    func testSwitchingAwayAndStraightBackIsNotADragOut() {
        var s = terminalState(windows: [terminalTab(100, spaceIds: [3], lastFocusOrder: 0),
                                terminalTab(101, spaceIds: [], lastFocusOrder: 1)])
        s.formGroup([100, 101], representative: 100, reason: "test")
        let harness = TestReducerRunner(initial: s)
        harness.run([
            .input(.spaceMembershipChanged(wid: 101, spaceId: 3, added: true, now: 10.0, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 100, spaceId: 3, added: false, now: 10.01, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 100, spaceId: 3, added: true, now: 10.3, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 101, spaceId: 3, added: false, now: 10.31, inSpaceTransition: false)),
            .input(.dragOutCheck(wid: 101, previousRepWid: 100, attempt: 0)),
            .input(.dragOutCheck(wid: 100, previousRepWid: 101, attempt: 0)),
            .input(.dragOutCheck(wid: 101, previousRepWid: 100, attempt: 1)),
        ])
        XCTAssertEqual(harness.state.groups.siblingWids(of: 100)?.sorted(), [100, 101], "\(harness.trace)")
        XCTAssertTrue(harness.state.groups.isTabbed(101))
    }

    /// A background tab dragged out of a window starts at its parent's frame, so only the missing leave tells it from
    /// a tab switch, and that needs the Space it joined to count as its own. The parent's queued tab read lands
    /// before the check and still finds the dragged-out tab in the group: it must not mark that Space as lent.
    func testAParentsTabReadDoesNotHideADragOut() {
        let size = CGSize(width: 900, height: 600)
        var s = TrackedWindowState()
        s.addFinder()
        s.windows = [finderTab(1, size: size, spaceIds: [1], focus: 0, title: "a"),
                     finderTab(2, size: size, spaceIds: [1], borrowed: true, focus: 1, title: "b"),
                     finderTab(3, size: size, spaceIds: [1], borrowed: true, focus: 2, title: "c")]
        s.windows[0].isOrderedIn = true
        s.visibleSpaces = [1]
        s.formGroup([1, 2, 3], representative: 1, reason: "fixture")
        let harness = TestReducerRunner(initial: s)
        harness.run([
            .input(.spaceMembershipChanged(wid: 2, spaceId: 1, added: true, now: 10.0, inSpaceTransition: false)),
            .input(.windowOrderedIn(wid: 2, now: 10.0, inSpaceTransition: false)),
            .input(.titleAndTabsRead(wid: 1, tabTitles: ["a", "c"], tabGroupToken: 7, reconcileTabs: true,
                                     changedSoFar: false)),
            .input(.dragOutCheck(wid: 2, previousRepWid: 1, attempt: 0)),
            .input(.dragOutCheck(wid: 2, previousRepWid: 1, attempt: 1)),
        ])
        XCTAssertNil(harness.state.groups.siblingWids(of: 2), "\(harness.trace)")
        XCTAssertEqual(harness.state.groups.siblingWids(of: 1).map(Set.init), [1, 3])
        XCTAssertFalse(harness.state.isTabbed(harness.state.window(1)!))
        XCTAssertFalse(harness.state.isPhantom(harness.state.window(2)!))
    }

    /// Two same-size windows of one app, the bottom one's background tabs filed under the top one because
    /// their frozen origin is where the top one now sits. Switching to one of those tabs in the
    /// bottom window groups it with the bottom window's outgoing tab, and the union must not follow the
    /// wrong link into the top window, which is still on screen at its own frame: it would be hidden as a tab.
    func testALinkToAWindowShownElsewhereIsNotFollowedIntoTheGroup() {
        let size = CGSize(width: 1000, height: 440)
        func finderWindow(_ wid: CGWindowID, y: CGFloat, onScreen: Bool, focus: Int) -> TrackedWindow {
            var w = terminalTab(wid, title: "lwouis", size: size, position: CGPoint(x: 80, y: y),
                           spaceIds: onScreen ? [3] : [], lastFocusOrder: focus)
            w.isOrderedIn = onScreen
            return w
        }
        var s = terminalState(windows: [finderWindow(20, y: 600, onScreen: true, focus: 0),
                                finderWindow(10, y: 80, onScreen: true, focus: 1),
                                finderWindow(11, y: 80, onScreen: false, focus: 2),
                                finderWindow(12, y: 80, onScreen: false, focus: 3)])
        s.formGroup([10, 11, 12], representative: 10, reason: "test")
        let harness = TestReducerRunner(initial: s)
        harness.run([
            .input(.spaceMembershipChanged(wid: 11, spaceId: 3, added: true, now: 10.0, inSpaceTransition: false)),
            .input(.windowOrderedOut(wid: 20, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 20, spaceId: 3, added: false, now: 10.0, inSpaceTransition: false)),
            .input(.windowOrderedIn(wid: 11, now: 10.0, inSpaceTransition: false)),
            .input(.windowServerStateRead([WsWindowSnapshot(wid: 11, position: CGPoint(x: 80, y: 600), size: size,
                                                            isFullscreen: false, isVisible: true)])),
        ])
        XCTAssertFalse(harness.state.groups.siblingWids(of: 11)?.contains(10) ?? false)
        XCTAssertFalse(harness.state.isTabbed(harness.state.window(10)!))
        XCTAssertFalse(harness.state.isPhantom(harness.state.window(10)!))
    }
}
