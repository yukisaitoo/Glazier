import XCTest
@testable import WindowTracking

/// What a read of a window's tab bar changes: the group, the tab count, and a window torn out of it.
final class WindowEventReducerTabReadTests: XCTestCase {
    func testUnknownTabReadCannotOverwriteTheLastCompletedObservation() {
        var tracked = terminalTab(20, spaceIds: [3])
        tracked.tabGroupObservation = .group(titles: ["A", "B"], token: 42)
        tracked.tabCount = 2
        let harness = TestReducerRunner(initial: terminalState(windows: [tracked]))
        harness.run([.input(.titleAndTabsRead(wid: 20, tabGroup: .unknown,
            reconcileTabs: true, changedSoFar: false))])
        XCTAssertEqual(harness.state.window(20)?.tabGroupObservation,
            .group(titles: ["A", "B"], token: 42))
        XCTAssertEqual(harness.state.window(20)?.tabCount, 2)
    }

    func testCompletedStandaloneObservationIsDistinctFromUnknown() {
        var tracked = terminalTab(20, spaceIds: [3])
        tracked.tabGroupObservation = .group(titles: ["A", "B"], token: 42)
        tracked.tabCount = 2
        let harness = TestReducerRunner(initial: terminalState(windows: [tracked]))
        harness.run([.input(.titleAndTabsRead(wid: 20, tabGroup: .standalone,
            reconcileTabs: true, changedSoFar: false))])
        XCTAssertEqual(harness.state.window(20)?.tabGroupObservation, .standalone)
        XCTAssertEqual(harness.state.window(20)?.tabCount, 0)
    }

    /// The group token doing the job `recentPairingWindow` does by timing: two tabs whose AX titles name
    /// nobody (composed titles) and whose frames share no cluster (the tab bar resized one of them)
    /// still end up in one group, because each named the same `AXTabGroup` element while it was selected.
    /// The tell is that no pairing WINDOW is involved: the second read lands whenever it lands.
    func testTabsJoinOneGroupByTokenWhenTitlesAndFramesNameNobody() {
        var s = TrackedWindowState()
        s.addFinder()
        s.windows = [
            finderTab(20, size: CGSize(width: 1017, height: 610), spaceIds: [1], focus: 0, title: "Downloads"),
            finderTab(21, size: CGSize(width: 1017, height: 565), spaceIds: [], focus: 1, title: "Documents"),
        ]
        s.visibleSpaces = [1]
        let harness = TestReducerRunner(initial: s)
        // 20 is the selected tab, and its read is what says WHICH element this group is
        harness.run([.input(.titleAndTabsRead(wid: 20, tabTitles: ["1. bash", "2. ssh"], tabGroupToken: 4242,
                                              reconcileTabs: true, changedSoFar: false))])
        XCTAssertNil(harness.state.groups.siblingWids(of: 20), "titles alone name nobody")
        // the user switches tabs: 21 comes on-screen, 20 backgrounds (the two halves the reducer otherwise
        // has to pair on a clock — here they only set the physical state, they decide nothing)
        harness.run([
            .input(.spaceMembershipChanged(wid: 21, spaceId: 1, added: true, now: 100.0, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 20, spaceId: 1, added: false, now: 100.4, inSpaceTransition: false)),
        ])
        // ...and 21's own read names the SAME element, long after any pairing window would have closed
        harness.run([.input(.titleAndTabsRead(wid: 21, tabTitles: ["1. bash", "2. ssh"], tabGroupToken: 4242,
                                              reconcileTabs: true, changedSoFar: false))])
        XCTAssertEqual(harness.state.groups.siblingWids(of: 21)?.sorted(), [20, 21],
            "the shared AXTabGroup element groups them where titles and frames cannot")
        XCTAssertEqual(harness.violations, [], "convergence: \(harness.trace)")
    }

    /// A completed read whose titles name no window: a group shrinks only on a POSITIVE signal.
    func testTitlesThatNameNothingKeepTheGroup() {
        var s = TrackedWindowState()
        s.addFinder()
        let sz = CGSize(width: 1017, height: 610)
        s.windows = [
            finderTab(20, size: sz, spaceIds: [1], focus: 0, title: "Downloads — -zsh — 140×35"),
            finderTab(21, size: sz, spaceIds: [], focus: 1, title: "Documents — -zsh — 140×35"),
        ]
        s.visibleSpaces = [1]
        s.formGroup([20, 21], representative: 20, reason: "fixture")
        let harness = TestReducerRunner(initial: s)
        harness.run([.input(.titleAndTabsRead(wid: 20, tabTitles: ["nothing", "matches"], tabGroupToken: nil, reconcileTabs: true,
                                              changedSoFar: false))])
        XCTAssertEqual(harness.state.groups.siblingWids(of: 20)?.sorted(), [20, 21],
            "a read that named nothing must not dissolve the group")
        XCTAssertEqual(harness.state.groups.representativeByGroup.values.sorted(), [20])
    }

    /// A title read that CHANGES group membership must leave the state at a reconcile fixed point, so derived
    /// per-member facts — above all the fullscreen mirror, copied from each group's active tab — are current:
    /// a tab that left a fullscreen group must not keep wearing that group's fullscreen flag.
    /// The move here is a background tab dragged from a fullscreen window into a windowed one. The title path
    /// cannot claim it (its fullscreen window is still on screen), but the token path can: a dragged tab reads
    /// the destination's `AXTabGroup` element from then on.
    func testTitleReadThatChangesMembershipLeavesAFixedPoint() {
        var s = TrackedWindowState()
        s.addFinder()
        let windowed = CGSize(width: 900, height: 600)
        s.windows = [
            finderTab(20, size: windowed, spaceIds: [1], focus: 0),                                  // windowed active
            finderTab(30, size: CGSize(width: 1440, height: 900), spaceIds: [100], fullscreen: true, focus: 1),
            finderTab(21, size: windowed, spaceIds: [100], borrowed: true, fullscreen: true, focus: 2), // frozen tab of 30
        ]
        s.windows[0].isOrderedIn = true
        s.windows[1].isOrderedIn = true
        s.windows[2].isFullscreenMirrored = true      // its fullscreen flag is MIRRORED from 30, not its own
        s.visibleSpaces = [1]
        s.formGroup([30, 21], representative: 30, reason: "fixture")
        s.groups.recordToken(7, for: 30)
        s.groups.recordToken(42, for: 20)
        let harness = TestReducerRunner(initial: s)
        harness.run([
            // dropped into 20's bar, 21 is selected there and reads 20's element; with 20 still on screen it
            // names no claimable window, so the group it came from is kept
            .input(.titleAndTabsRead(wid: 21, tabGroup: .group(titles: ["lwouis", "lwouis"], token: 42),
                                     reconcileTabs: true, changedSoFar: false)),
            // the user selects 20 again, and its read claims 21 by that element
            .input(.titleAndTabsRead(wid: 20, tabGroup: .group(titles: ["lwouis", "lwouis"], token: 42),
                                     reconcileTabs: true, changedSoFar: false)),
        ])
        XCTAssertEqual(harness.violations, [], "convergence: \(harness.trace)")
        XCTAssertEqual(harness.state.groups.siblingWids(of: 21)?.sorted(), [20, 21], "\(harness.trace)")
        XCTAssertFalse(harness.state.window(21)!.isFullscreen, "stale mirror survived the move")
        XCTAssertFalse(harness.state.window(21)!.isFullscreenMirrored)
    }

    /// Stock Terminal, whose titles never name a tab: geometry forms {100, 101} on 100's count of 2 alone.
    /// Window 102, stacked at the same frame, is then moved to another desktop: ordered out, then Space-less.
    /// The links the first fold wrote must not confirm the second, or 102 is folded in, lent the Space and
    /// hidden as a tab while the count still says the window has only one background tab. An AX read in
    /// between whose titles name nobody must not confirm them either.
    func testACountOnlyGroupDoesNotAbsorbASeparateSameFrameWindow() {
        var s = terminalState(windows: [terminalTab(100, spaceIds: [3], lastFocusOrder: 0),
                                terminalTab(101, spaceIds: [], lastFocusOrder: 2),
                                terminalTab(102, spaceIds: [3], lastFocusOrder: 1)])
        s.windows[0].tabCount = 2
        s.windows[0].isOrderedIn = true
        s.windows[2].isOrderedIn = true
        let harness = TestReducerRunner(initial: s)
        harness.run([.input(.windowOrderedOut(wid: 101, inSpaceTransition: false))])
        XCTAssertEqual(harness.state.groups.siblingWids(of: 100)?.sorted(), [100, 101], "the count-only fold")
        harness.run([
            // Terminal's tab titles name no window, so this read keeps 101 by the stability rule alone and
            // confirms nothing: the group must stay count-only
            .input(.titleAndTabsRead(wid: 100, tabGroup: .group(titles: ["x", "y"], token: nil), reconcileTabs: true,
                                     changedSoFar: false)),
            .input(.windowOrderedOut(wid: 102, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 102, spaceId: 3, added: false, now: 10.0, inSpaceTransition: false)),
        ])
        XCTAssertNil(harness.state.groups.groupId(of: 102), "\(harness.trace)")
        XCTAssertEqual(harness.state.groups.siblingWids(of: 100)?.sorted(), [100, 101])
    }

    /// Closing the active tab of a fullscreen window leaves its other tab in no group, still wearing the
    /// fullscreen flag copied from the closed one. The next reconcile asks the WindowServer once, keeps the
    /// value until the answer lands, and the answer replaces it.
    func testAWindowLeftInNoGroupWithAMirroredFullscreenFlagIsAskedOnce() {
        var s = TrackedWindowState()
        s.addFinder()
        s.windows = [
            finderTab(20, size: CGSize(width: 900, height: 600), spaceIds: [1], focus: 0),
            finderTab(30, size: CGSize(width: 1440, height: 900), spaceIds: [100], fullscreen: true, focus: 1),
            finderTab(21, size: CGSize(width: 900, height: 600), spaceIds: [100], borrowed: true, fullscreen: true, focus: 2),
        ]
        s.windows[0].isOrderedIn = true
        s.windows[2].isFullscreenMirrored = true
        s.visibleSpaces = [1]
        s.formGroup([30, 21], representative: 30, reason: "fixture")
        let harness = TestReducerRunner(initial: s)
        harness.run([
            .input(.windowDestroyed(wid: 30)),
            .input(.windowOrderedOut(wid: 20, inSpaceTransition: false)),
            .input(.windowOrderedOut(wid: 20, inSpaceTransition: false)),
        ])
        let asked = harness.requests.filter {
            if case .queryWindowServerState(let wids) = $0 { return wids.contains(21) } else { return false }
        }
        XCTAssertEqual(asked.count, 1, "\(harness.trace)")
        XCTAssertTrue(harness.state.window(21)!.isFullscreen, "kept until the answer lands")
        harness.run([.input(.windowServerStateRead([WsWindowSnapshot(wid: 21, position: .zero,
            size: CGSize(width: 900, height: 600), isFullscreen: false, isVisible: true)]))])
        XCTAssertFalse(harness.state.window(21)!.isFullscreen, "\(harness.trace)")
        XCTAssertFalse(harness.state.window(21)!.isFullscreenMirrored)
        XCTAssertTrue(harness.state.carried.fullscreenRechecksAsked.isEmpty)
    }

    func testParentTabReadKeepsTheDetachedWindowAsTheNextSwitchTarget() {
        var parent = terminalTab(20, title: "parent", spaceIds: [3], lastFocusOrder: 0)
        let background = terminalTab(21, title: "window title", lastFocusOrder: 3)
        var detached = terminalTab(22, title: "detached", size: CGSize(width: 757, height: 552),
                              position: CGPoint(x: 683, y: 132), spaceIds: [3], lastFocusOrder: 1)
        let browser = terminalTab(23, pid: 600, spaceIds: [3], lastFocusOrder: 2)
        parent.isOrderedIn = true
        detached.isOrderedIn = true
        detached.alpha = 0
        detached.tabGroupObservation = .standalone
        var s = terminalState(windows: [parent, detached, browser, background])
        s.apps[600] = TrackedApp(state: ApplicationState(pid: 600, bundleIdentifier: "com.brave.Browser",
            localizedName: "Brave Browser", isHidden: false))
        s.formGroup([21, 22], representative: 22, reason: "fixture")
        s.groups.recordToken(42, for: 21)
        s.groups.recordToken(42, for: 22)
        let focusEffects = WindowEventReducer.reduce(&s, .attentionCommitted(wid: 22, observed: 22, at: 1))
        let refresh = ReducerEffect.queryWindowServerState(wids: [22])
        XCTAssertTrue(focusEffects.contains(refresh), "the detached window's animation-time alpha needs a fresh read")
        _ = WindowEventReducer.reduce(&s, .windowServerStateRead([
            WsWindowSnapshot(wid: 22, position: detached.position!, size: detached.size!,
                isFullscreen: false, isVisible: true, isMinimized: false, alpha: 1),
        ]))
        _ = WindowEventReducer.reduce(&s, .attentionCommitted(wid: 20, observed: 20, at: 2))
        _ = WindowEventReducer.reduce(&s, .titleAndTabsRead(wid: 20,
            tabGroup: .group(titles: ["parent", "tab title"], token: 42),
            reconcileTabs: true, changedSoFar: false))
        XCTAssertEqual(s.groups.siblingWids(of: 20)?.sorted(), [20, 21])
        XCTAssertNil(s.groups.groupId(of: 22))
        let switchable = s.windows.filter { !s.isTabbed($0) && !s.isPhantom($0) }
            .sorted { $0.lastFocusOrder < $1.lastFocusOrder }
        XCTAssertEqual(switchable.compactMap { $0.wid }, [20, 22, 23])
        XCTAssertEqual(TestReducerRunner(initial: s).violations, [])
    }

    private func activeTabTornIntoWindowState() -> TrackedWindowState {
        let size = CGSize(width: 920, height: 436)
        var escaped = terminalTab(20, title: "Escaped", size: size, position: CGPoint(x: 550, y: 520),
                             spaceIds: [3], lastFocusOrder: 0)
        var remaining = terminalTab(21, title: "Remaining", size: size, position: CGPoint(x: 507, y: 456),
                               spaceIds: [3], lastFocusOrder: 1)
        var background = terminalTab(22, title: "Background", size: size, position: CGPoint(x: 507, y: 456),
                                spaceIds: [3], spaceIsBorrowed: true, lastFocusOrder: 2)
        escaped.tabCount = 3
        remaining.tabCount = 3
        background.tabCount = 3
        escaped.isOrderedIn = true
        escaped.spaceMembershipObservation = .known([3])
        remaining.isOrderedIn = true
        remaining.spaceMembershipObservation = .known([3])
        let observation = TabGroupObservation.group(titles: ["Escaped", "Remaining", "Background"], token: 42)
        escaped.tabGroupObservation = observation
        remaining.tabGroupObservation = observation
        background.tabGroupObservation = observation
        var s = terminalState(windows: [escaped, remaining, background])
        s.formGroup([20, 21, 22], representative: 20, reason: "fixture")
        // Until the split verdict, the second ordered-in member is the sanctioned drag-out transition.
        s.held.insert(21)
        return s
    }

    /// Dragging the selected Finder tab out leaves two windows on screen on one Space, and the dragged one reads
    /// standalone. Two settled, distinct frames tell it from a tab switch, so it gets its own tile.
    ///
    /// The second state is a real one, captured live. A tab displaced before it was dragged out is recorded standalone
    /// already, so the read is no group to standalone edge. And it may still wear a lent Space, because every pass
    /// that keeps a group coherent lends one, while CGS places the window on a Space in its own right.
    func testATabTornIntoItsOwnWindowLeavesTheGroupOnceItsFrameSettles() {
        for wasRecordedStandalone in [false, true] {
            var initial = activeTabTornIntoWindowState()
            if wasRecordedStandalone, let i = initial.windowIndex(20) {
                initial.windows[i].tabGroupObservation = .standalone
                initial.windows[i].spaceIsBorrowed = true
            }
            let harness = TestReducerRunner(initial: initial)
            harness.run([.input(.titleAndTabsRead(wid: 20, tabGroup: .standalone, reconcileTabs: true, changedSoFar: false))])
            for attempt in 0...1 {
                XCTAssertEqual(harness.pendingTimers, [.scheduleStandaloneTabCheck(wid: 20, siblingWid: 21, attempt: attempt)],
                               "recorded before: \(wasRecordedStandalone)")
                harness.run([.input(.standaloneTabCheck(wid: 20, siblingWid: 21, attempt: attempt))])
            }
            XCTAssertEqual(harness.pendingTimers, [])
            XCTAssertEqual(harness.violations, [], "convergence: \(harness.trace)")
            XCTAssertNil(harness.state.groups.groupId(of: 20), "the torn-out window needs its own tile")
            XCTAssertEqual(harness.state.groups.siblingWids(of: 21)?.sorted(), [21, 22])
            XCTAssertEqual(harness.state.window(20)?.tabCount, 0)
        }
    }

    /// An INACTIVE tab answers standalone on every read and must never arm the split: it is ordered out,
    /// which is the physical fact that separates it from a window that escaped its group.
    func testStandaloneAnswerFromAnOrderedOutTabArmsNothing() {
        var initial = activeTabTornIntoWindowState()
        if let i = initial.windowIndex(20) { initial.windows[i].isOrderedIn = false }
        let harness = TestReducerRunner(initial: initial)
        harness.run([
            .input(.titleAndTabsRead(wid: 20, tabGroup: .standalone,
                                     reconcileTabs: true, changedSoFar: false)),
        ])
        XCTAssertEqual(harness.violations, [], "convergence: \(harness.trace)")
        XCTAssertEqual(harness.state.groups.siblingWids(of: 20)?.sorted(), [20, 21, 22])
        XCTAssertTrue(harness.trace.contains { $0.contains("standalone #20 peer=none") })
    }

    /// A tab switch can briefly answer standalone too. If AX names the group again before the physical
    /// confirmation fires, that newer answer wins and membership remains intact.
    func testTransientStandaloneAnswerCannotSplitARecoveredTabGroup() {
        let harness = TestReducerRunner(initial: activeTabTornIntoWindowState())
        harness.run([
            .input(.titleAndTabsRead(wid: 20, tabGroup: .standalone,
                                     reconcileTabs: true, changedSoFar: false)),
            .input(.standaloneTabCheck(wid: 20, siblingWid: 21, attempt: 0)),
            .input(.titleAndTabsRead(wid: 20,
                                     tabGroup: .group(titles: ["Escaped", "Remaining", "Background"], token: 42),
                                     reconcileTabs: true, changedSoFar: false)),
            .input(.standaloneTabCheck(wid: 20, siblingWid: 21, attempt: 1)),
        ])
        XCTAssertEqual(harness.violations, [], "convergence: \(harness.trace)")
        XCTAssertEqual(harness.state.groups.siblingWids(of: 20)?.sorted(), [20, 21, 22])
        XCTAssertFalse(harness.trace.contains { $0.contains("standalone split confirmed") })
    }
}
