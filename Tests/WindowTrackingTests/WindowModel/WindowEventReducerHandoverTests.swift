import XCTest
@testable import WindowTracking

/// The handover edge (`recordHandover`), and the group it hands to a tab window made by the switch.
///
/// The resolver's rules on `replacedByWid` and `replacedWid` only work when the event stream writes the edge. Its two
/// halves are the outgoing tab's 1326 and the incoming tab's 1325 on the same Space. They come in either order, so both
/// are tested here, and `TestScenarioSimulator.HandoverOrder` fuzzes them end to end.
final class WindowEventReducerHandoverTests: XCTestCase {
    private func handoverState() -> TrackedWindowState {
        terminalState(windows: [terminalTab(100, spaceIds: [3], lastFocusOrder: 0), terminalTab(101, spaceIds: [], lastFocusOrder: 1)])
    }

    func testHandoverIsRecordedWhenTheLeaveLandsFirst() {
        let harness = TestReducerRunner(initial: handoverState())
        harness.run([
            .input(.spaceMembershipChanged(wid: 100, spaceId: 3, added: false, now: 10.0, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 101, spaceId: 3, added: true, now: 10.01, inSpaceTransition: false)),
        ])
        XCTAssertEqual(harness.state.window(100)?.replacedByWid, 101)
        XCTAssertEqual(harness.state.window(101)?.replacedWid, 100)
    }

    /// The same handover, delivered the other way round — the join first, its paired leave lagging. This is
    /// the order every capture shows, and the pairing must not
    /// depend on it.
    func testHandoverIsRecordedWhenTheJoinLandsFirst() {
        let harness = TestReducerRunner(initial: handoverState())
        harness.run([
            .input(.spaceMembershipChanged(wid: 101, spaceId: 3, added: true, now: 10.0, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 100, spaceId: 3, added: false, now: 10.01, inSpaceTransition: false)),
        ])
        XCTAssertEqual(harness.state.window(100)?.replacedByWid, 101)
        XCTAssertEqual(harness.state.window(101)?.replacedWid, 100)
    }

    /// macOS publishes a new tab at 0x0 and sizes it later.
    func testATabAwaitsItsSuccessorUntilThatHasASize() {
        var s = handoverState()
        let (outgoing, incoming) = (s.windowIndex(100)!, s.windowIndex(101)!)
        XCTAssertFalse(s.awaitsSuccessor(s.windows[outgoing]))
        s.windows[outgoing].replacedByWid = 101
        s.windows[incoming].size = .zero
        XCTAssertTrue(s.awaitsSuccessor(s.windows[outgoing]))
        s.windows[incoming].size = CGSize(width: 800, height: 600)
        XCTAssertFalse(s.awaitsSuccessor(s.windows[outgoing]))
    }

    /// Time-pairing alone crosses wires between apps — one app's tab backgrounding while another's window
    /// arrives on the same Space is a coincidence, not a handover. The pid is known here, so it is checked
    /// here, rather than left for a consumer to catch later.
    func testHandoverIsNotRecordedAcrossApps() {
        var s = handoverState()
        s.windows.append(terminalTab(200, pid: 700, spaceIds: []))
        s.apps[700] = TrackedApp(state: ApplicationState(pid: 700, bundleIdentifier: "com.other",
            localizedName: "Other", isHidden: false), isActive: false)
        let harness = TestReducerRunner(initial: s)
        harness.run([
            .input(.spaceMembershipChanged(wid: 100, spaceId: 3, added: false, now: 10.0, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 200, spaceId: 3, added: true, now: 10.01, inSpaceTransition: false)),
        ])
        XCTAssertNil(harness.state.window(100)?.replacedByWid)
        XCTAssertNil(harness.state.window(200)?.replacedWid)
    }

    /// A Space SWITCH emits joins and leaves for many unrelated windows at once, and any pairing among them
    /// is invented. Muted for the same reason discovery is.
    func testHandoverIsNotRecordedDuringASpaceTransition() {
        let harness = TestReducerRunner(initial: handoverState())
        harness.run([
            .input(.spaceMembershipChanged(wid: 100, spaceId: 3, added: false, now: 10.0, inSpaceTransition: true)),
            .input(.spaceMembershipChanged(wid: 101, spaceId: 3, added: true, now: 10.01, inSpaceTransition: true)),
        ])
        XCTAssertNil(harness.state.window(100)?.replacedByWid)
        XCTAssertNil(harness.state.window(101)?.replacedWid)
    }

    /// Two events far enough apart are not one event. The window is `recentPairingWindow`, shared with every
    /// other pairing in the reducer.
    func testHandoverIsNotRecordedOutsideThePairingWindow() {
        let harness = TestReducerRunner(initial: handoverState())
        harness.run([
            .input(.spaceMembershipChanged(wid: 100, spaceId: 3, added: false, now: 10.0, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 101, spaceId: 3, added: true, now: 12.0, inSpaceTransition: false)),
        ])
        XCTAssertNil(harness.state.window(100)?.replacedByWid)
        XCTAssertNil(harness.state.window(101)?.replacedWid)
    }

    /// The edge is about the CURRENT state, so it expires when either end moves again: a window that rejoins
    /// a Space is no longer the one that was replaced.
    func testHandoverIsClearedWhenTheReplacedWindowComesBack() {
        let harness = TestReducerRunner(initial: handoverState())
        harness.run([
            .input(.spaceMembershipChanged(wid: 100, spaceId: 3, added: false, now: 10.0, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 101, spaceId: 3, added: true, now: 10.01, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 100, spaceId: 3, added: true, now: 20.0, inSpaceTransition: false)),
        ])
        XCTAssertNil(harness.state.window(100)?.replacedByWid)
    }

    /// **The MINTED switch.** Finder mints a brand-new wid per tab switch with no create event, so the
    /// incoming half of the handover is a wid we have never seen — and it is the case with the least other
    /// evidence, since a minted tab shares no size cluster with the frozen siblings it belongs to and
    /// fullscreen exposes no AXTabGroup to re-read. The edge is held (`pendingHandoverEdge`) and applied when
    /// the wid is discovered.
    func testHandoverToAnUntrackedWidIsAppliedAtItsDiscovery() {
        let harness = TestReducerRunner(initial: terminalState(windows: [terminalTab(100, spaceIds: [3], lastFocusOrder: 0)]))
        harness.run([
            .input(.spaceMembershipChanged(wid: 900, spaceId: 3, added: true, now: 10.0, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 100, spaceId: 3, added: false, now: 10.01, inSpaceTransition: false)),
            .track(terminalTab(900, spaceIds: [3])),
            .input(.discoveryLanded(wid: 900, accepted: true, newlyTracked: true, adoptedAsInactiveTab: false,
                                    queriedSpaceIds: [3], isOrderedIn: true, tabTitles: nil, tabGroupToken: nil)),
        ])
        XCTAssertEqual(harness.state.window(100)?.replacedByWid, 900)
        XCTAssertEqual(harness.state.window(900)?.replacedWid, 100)
    }

    /// The pid check `recordHandover` does inline for two tracked windows has to happen at CONSUMPTION when
    /// one side was untracked — that is the first moment the pid exists. A coincidence between two apps must
    /// not survive the wait.
    func testPendingHandoverIsDroppedWhenTheDiscoveredWidBelongsToAnotherApp() {
        var s = terminalState(windows: [terminalTab(100, spaceIds: [3], lastFocusOrder: 0)])
        s.apps[700] = TrackedApp(state: ApplicationState(pid: 700, bundleIdentifier: "com.other",
            localizedName: "Other", isHidden: false), isActive: false)
        let harness = TestReducerRunner(initial: s)
        harness.run([
            .input(.spaceMembershipChanged(wid: 900, spaceId: 3, added: true, now: 10.0, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 100, spaceId: 3, added: false, now: 10.01, inSpaceTransition: false)),
            .track(terminalTab(900, pid: 700, spaceIds: [3])),
            .input(.discoveryLanded(wid: 900, accepted: true, newlyTracked: true, adoptedAsInactiveTab: false,
                                    queriedSpaceIds: [3], isOrderedIn: true, tabTitles: nil, tabGroupToken: nil)),
        ])
        XCTAssertNil(harness.state.window(100)?.replacedByWid)
        XCTAssertNil(harness.state.window(900)?.replacedWid)
        XCTAssertNil(harness.state.groups.groupId(of: 900))
    }

    /// A mint that is SUPERSEDED before discovery ever reaches it (a second switch, or a tab opened on top)
    /// never becomes a window, so the edge naming it must die with it rather than wait forever — the same
    /// drain the creation flag and the focus promotion get.
    func testPendingHandoverIsDrainedWhenTheMintIsSuperseded() {
        let harness = TestReducerRunner(initial: terminalState(windows: [terminalTab(100, spaceIds: [3], lastFocusOrder: 0)]))
        harness.run([
            .input(.spaceMembershipChanged(wid: 900, spaceId: 3, added: true, now: 10.0, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 100, spaceId: 3, added: false, now: 10.01, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 900, spaceId: 3, added: false, now: 10.2, inSpaceTransition: false)),
        ])
        XCTAssertNil(harness.state.carried.pendingHandoverEdge[900])
    }

    /// The OTHER way a mint never becomes a window: admission rejects it at discovery (for example, an
    /// auxiliary panel). A wid rejected by admission leaves no pending handover or group-inheritance entry
    /// (the rationale is at the drain in `WindowEventReducer`).
    func testPendingHandoverIsDrainedWhenTheMintIsRejectedByAdmission() {
        let harness = TestReducerRunner(initial: terminalState(windows: [terminalTab(100, spaceIds: [3], lastFocusOrder: 0)]))
        harness.run([
            .input(.spaceMembershipChanged(wid: 900, spaceId: 3, added: true, now: 10.0, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 100, spaceId: 3, added: false, now: 10.01, inSpaceTransition: false)),
            .input(.discoveryLanded(wid: 900, accepted: false, newlyTracked: false, adoptedAsInactiveTab: false,
                                    queriedSpaceIds: [], isOrderedIn: true, tabTitles: nil, tabGroupToken: nil)),
        ])
        XCTAssertNil(harness.state.carried.pendingHandoverEdge[900])
        XCTAssertNil(harness.state.carried.pendingGroupInheritance[900])
    }

    /// Entering fullscreen changes the visible Space before the topology callback catches up. The exact
    /// handover still names the minted successor, so group inheritance must not depend on the stale snapshot.
    func testFullscreenHandoverInheritsItsGroupWhileVisibleSpacesAreStale() {
        var s = terminalState(windows: [terminalTab(100, spaceIds: [30], lastFocusOrder: 0),
                                terminalTab(101, spaceIds: [], lastFocusOrder: 1)])
        s.formGroup([100, 101], representative: 100, reason: "test")
        s.visibleSpaces = [3]
        let harness = TestReducerRunner(initial: s)
        harness.run([
            .input(.windowCreated(wid: 900, now: 10.0, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 900, spaceId: 30, added: true, now: 10.01,
                                           inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 100, spaceId: 30, added: false, now: 10.02,
                                           inSpaceTransition: false)),
        ])
        XCTAssertEqual(harness.state.carried.pendingGroupInheritance[900]?.sorted(), [100, 101])
    }

    /// During a Space transition no handover edge is recorded, so the time fallback is what hands the group to
    /// a minted tab that joined the same Space a moment before the outgoing tab left.
    func testMintedTabSwitchDuringASpaceTransitionInheritsTheGroup() {
        var s = terminalState(windows: [terminalTab(100, spaceIds: [3], lastFocusOrder: 0),
                                terminalTab(101, spaceIds: [], lastFocusOrder: 1)])
        s.formGroup([100, 101], representative: 100, reason: "test")
        let harness = TestReducerRunner(initial: s)
        harness.run([
            .input(.spaceMembershipChanged(wid: 900, spaceId: 3, added: true, now: 10.0, inSpaceTransition: true)),
            .input(.spaceMembershipChanged(wid: 100, spaceId: 3, added: false, now: 10.01, inSpaceTransition: true)),
        ])
        XCTAssertEqual(harness.state.carried.pendingGroupInheritance[900]?.sorted(), [100, 101])
    }

    /// The minted-tab pairing must require the SAME Space. It is a time-based pair — an untracked wid joins,
    /// a representative leaves a beat later — so without matching the Space, a tab joining one window's
    /// fullscreen Space gets paired with an unrelated window's representative leaving the windowed Space, and
    /// the two windows are merged into one group.
    func testMintedTabPairingIgnoresARepresentativeLeavingAnotherSpace() {
        var s = TrackedWindowState()
        s.addFinder()
        s.windows = [
            finderTab(10, size: CGSize(width: 900, height: 600), spaceIds: [1], focus: 0),          // windowed window
            finderTab(11, size: CGSize(width: 900, height: 600), spaceIds: [1], borrowed: true, focus: 1),
        ]
        s.visibleSpaces = [1, 100]
        s.formGroup([10, 11], representative: 10, reason: "fixture")
        let harness = TestReducerRunner(initial: s)
        harness.run([
            // an untracked tab joins the FULLSCREEN Space of some other window
            .input(.spaceMembershipChanged(wid: 99, spaceId: 100, added: true, now: 100.0, inSpaceTransition: false)),
            // the WINDOWED window's representative leaves ITS Space a beat later — unrelated
            .input(.spaceMembershipChanged(wid: 10, spaceId: 1, added: false, now: 100.01, inSpaceTransition: false)),
            .track(finderTab(99, size: CGSize(width: 1440, height: 900), spaceIds: [100], fullscreen: true, focus: 0)),
            .input(.discoveryLanded(wid: 99, accepted: true, newlyTracked: true, adoptedAsInactiveTab: false,
                                    queriedSpaceIds: [100], isOrderedIn: true, tabTitles: nil, tabGroupToken: nil)),
        ])
        XCTAssertEqual(harness.violations, [])
        XCTAssertFalse(harness.state.groups.siblingWids(of: 99)?.contains(10) ?? false,
                       "merged two windows via the time-based pairing: \(harness.trace)")
    }

    /// A minted tab arrives wearing the frame it had as a BACKGROUND tab, and nothing will correct it: the
    /// order-in that moved it onto its parent's frame fires before we ever subscribe to that wid, and a
    /// background tab gets no geometry events. So the group formation has to ask the WindowServer, exactly as
    /// the tracked half of the same handover does on its Space-join. Measured live (2026-08-29): clicking a
    /// background window's tab fronted that window, and its new active tab still sat at the OTHER window's
    /// cascade position — a frame every geometry rule then reasons from.
    func testMintedTabSwitchRefreshesTheIncomingFrameFromTheWindowServer() {
        var s = terminalState(windows: [terminalTab(100, spaceIds: [30], lastFocusOrder: 0),
                                terminalTab(101, spaceIds: [], lastFocusOrder: 1)])
        s.formGroup([100, 101], representative: 100, reason: "test")
        s.visibleSpaces = [3]
        let harness = TestReducerRunner(initial: s)
        harness.run([
            .input(.windowCreated(wid: 900, now: 10.0, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 900, spaceId: 30, added: true, now: 10.01,
                                           inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 100, spaceId: 30, added: false, now: 10.02,
                                           inSpaceTransition: false)),
            .track(terminalTab(900, spaceIds: [30])),
            .input(.discoveryLanded(wid: 900, accepted: true, newlyTracked: true, adoptedAsInactiveTab: false,
                                    queriedSpaceIds: [30], isOrderedIn: true, tabTitles: nil,
                                    tabGroupToken: nil)),
        ])
        XCTAssertEqual(harness.state.groups.siblingWids(of: 900)?.sorted(), [100, 101, 900])
        let asked = harness.requests.contains {
            if case .queryWindowServerState(let wids) = $0 { return wids.contains(900) && wids.contains(100) }
            return false
        }
        XCTAssertTrue(asked, "the minted tab's frame was never re-read from the WindowServer")
    }

    /// The handover names the tab to show and must not shrink the group. The tab bar read in the same discovery can
    /// group the new tab with more tabs than the outgoing one had, as measured with a tab opened while the first scan
    /// still ran, and `formGroup` takes a set exactly. 102 kept the height it had before the tab bar, so only its token
    /// links it, and no geometry pass would put it back.
    func testMintedTabSwitchKeepsTheTabsTheTitlesAlreadyGrouped() {
        var s = terminalState(windows: [terminalTab(100, title: "t", spaceIds: [30], lastFocusOrder: 0),
                                terminalTab(101, title: "t", spaceIds: [], lastFocusOrder: 1),
                                terminalTab(102, title: "t", size: CGSize(width: 757, height: 543), lastFocusOrder: 2)])
        s.groups.recordToken(5031, for: 102)
        s.formGroup([100, 101], representative: 100, reason: "test")
        s.visibleSpaces = [3]
        let harness = TestReducerRunner(initial: s)
        harness.run([
            .input(.windowCreated(wid: 900, now: 10.0, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 900, spaceId: 30, added: true, now: 10.01,
                                           inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 100, spaceId: 30, added: false, now: 10.02,
                                           inSpaceTransition: false)),
            .track(terminalTab(900, title: "t", spaceIds: [30])),
            .input(.discoveryLanded(wid: 900, accepted: true, newlyTracked: true, adoptedAsInactiveTab: false,
                                    queriedSpaceIds: [30], isOrderedIn: true,
                                    tabTitles: ["t", "t", "t", "t"], tabGroupToken: 5031)),
        ])
        XCTAssertEqual(harness.state.groups.siblingWids(of: 900)?.sorted(), [100, 101, 102, 900])
        XCTAssertFalse(harness.state.groups.isTabbed(900))
    }

    /// Window 100 with background tab 101; a switch mints 900, then a new tab 901 supersedes it before discovery
    /// and is discovered itself, so 900 waits to join with peers [100, 101].
    private func supersededMintFixture() -> TrackedWindowState {
        var s = terminalState(windows: [terminalTab(100, spaceIds: [3], lastFocusOrder: 0),
                                terminalTab(101, spaceIds: [], lastFocusOrder: 1)])
        s.formGroup([100, 101], representative: 100, reason: "test")
        return s
    }

    private func supersededMintSteps() -> [TestReducerRunner.Step] {
        [
            .input(.spaceMembershipChanged(wid: 900, spaceId: 3, added: true, now: 10.0, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 100, spaceId: 3, added: false, now: 10.01, inSpaceTransition: false)),
            .input(.windowCreated(wid: 901, now: 10.1, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 901, spaceId: 3, added: true, now: 10.11, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 900, spaceId: 3, added: false, now: 10.12, inSpaceTransition: false)),
            .track(terminalTab(901, spaceIds: [3])),
            .input(.discoveryLanded(wid: 901, accepted: true, newlyTracked: true, adoptedAsInactiveTab: false,
                                    queriedSpaceIds: [3], isOrderedIn: true, tabTitles: nil, tabGroupToken: nil)),
        ]
    }

    /// A mint superseded on a Space the visible list does not name still hands its pending group to the mint
    /// that replaced it, rather than keeping it and later re-forming the group around a background tab.
    func testSupersededMintOnASpaceNotListedVisibleHandsItsGroupOn() {
        var s = terminalState(windows: [terminalTab(100, spaceIds: [30], lastFocusOrder: 0),
                                terminalTab(101, spaceIds: [], lastFocusOrder: 1)])
        s.formGroup([100, 101], representative: 100, reason: "test")
        let harness = TestReducerRunner(initial: s)
        harness.run([
            .input(.windowCreated(wid: 900, now: 10.0, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 900, spaceId: 30, added: true, now: 10.01, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 100, spaceId: 30, added: false, now: 10.02, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 901, spaceId: 30, added: true, now: 10.60, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 900, spaceId: 30, added: false, now: 10.61, inSpaceTransition: false)),
        ])
        XCTAssertEqual(harness.state.carried.pendingGroupInheritance[901]?.sorted(), [100, 101, 900])
        XCTAssertNil(harness.state.carried.pendingGroupInheritance[900])
    }

    /// A superseded mint is paired with its successor by time alone, so the successor can be a separate window
    /// of the same app created a moment earlier on another Space. A mint that then lands on screen, ordered in
    /// on its own fullscreen Space, is not anybody's background tab and keeps its own tile.
    func testSupersededMintThatLandsOnScreenDoesNotJoinItsSuccessorsGroup() {
        var rep = terminalTab(100, spaceIds: [2], lastFocusOrder: 0)
        var tab = terminalTab(101, spaceIds: [], lastFocusOrder: 1)
        var mint = terminalTab(200, spaceIds: [2])
        rep.isFullscreen = true
        rep.isOrderedIn = true
        tab.isFullscreen = true
        mint.isFullscreen = true
        var s = terminalState(windows: [rep, tab])
        s.formGroup([100, 101], representative: 100, reason: "test")
        s.visibleSpaces = [2]
        let harness = TestReducerRunner(initial: s)
        harness.run([
            .input(.spaceMembershipChanged(wid: 200, spaceId: 2, added: true, now: 10.0, inSpaceTransition: false)),
            .input(.windowOrderedOut(wid: 100, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 100, spaceId: 2, added: false, now: 10.01, inSpaceTransition: false)),
            .setSpaces(visible: [1]),
            .input(.windowCreated(wid: 300, now: 10.1, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 200, spaceId: 2, added: false, now: 10.2, inSpaceTransition: false)),
            .track(terminalTab(300, size: CGSize(width: 600, height: 400), position: CGPoint(x: 40, y: 40), spaceIds: [1])),
            .input(.discoveryLanded(wid: 300, accepted: true, newlyTracked: true, adoptedAsInactiveTab: false,
                                    queriedSpaceIds: [1], isOrderedIn: true, tabTitles: nil, tabGroupToken: nil)),
            .input(.spaceMembershipChanged(wid: 200, spaceId: 2, added: true, now: 10.3, inSpaceTransition: false)),
            .track(mint),
            .input(.discoveryLanded(wid: 200, accepted: true, newlyTracked: true, adoptedAsInactiveTab: false,
                                    queriedSpaceIds: [2], isOrderedIn: true, tabTitles: nil, tabGroupToken: nil)),
        ])
        XCTAssertFalse(harness.state.groups.siblingWids(of: 300)?.contains(200) ?? false, "\(harness.trace)")
        XCTAssertTrue(harness.state.carried.pendingGroupMembership.isEmpty)
    }

    /// A superseded mint joins the window it was superseded in, not wherever its successor is when the mint is
    /// finally discovered: a successor torn out into a window of its own (which then gains a tab) no longer
    /// stands for the mint's window.
    func testSupersededMintDoesNotFollowItsSuccessorIntoAnotherWindow() {
        let first = TestReducerRunner(initial: supersededMintFixture())
        first.run(supersededMintSteps())
        XCTAssertEqual(first.state.groups.siblingWids(of: 901)?.sorted(), [100, 101, 901])
        var torn = first.state
        let elsewhere = CGPoint(x: 80, y: 600)
        torn.windows.append(terminalTab(1100, position: elsewhere, spaceIds: [3], lastFocusOrder: torn.windows.count))
        if let i = torn.windowIndex(901) {
            torn.windows[i].position = elsewhere
            torn.windows[i].spaceIds = []
        }
        _ = torn.removeFromGroup(901, reason: "test")
        torn.formGroup([1100, 901], representative: 1100, reason: "test")
        let second = TestReducerRunner(initial: torn)
        second.run([
            .track(terminalTab(900, spaceIds: [])),
            .input(.discoveryLanded(wid: 900, accepted: true, newlyTracked: true, adoptedAsInactiveTab: true,
                                    queriedSpaceIds: [], isOrderedIn: false, tabTitles: nil, tabGroupToken: nil)),
        ])
        XCTAssertEqual(second.state.groups.siblingWids(of: 1100)?.sorted(), [901, 1100], "\(second.trace)")
        XCTAssertEqual(second.state.groups.siblingWids(of: 100)?.sorted(), [100, 101, 900], "\(second.trace)")
        XCTAssertTrue(second.state.carried.pendingGroupMembership.isEmpty)
    }

    /// The successor closing first does not strand the mint: its window's other members still name the group.
    func testSupersededMintStillJoinsItsWindowAfterItsSuccessorCloses() {
        let harness = TestReducerRunner(initial: supersededMintFixture())
        harness.run(supersededMintSteps() + [
            .input(.windowDestroyed(wid: 901)),
            .track(terminalTab(900, spaceIds: [])),
            .input(.discoveryLanded(wid: 900, accepted: true, newlyTracked: true, adoptedAsInactiveTab: true,
                                    queriedSpaceIds: [], isOrderedIn: false, tabTitles: nil, tabGroupToken: nil)),
        ])
        XCTAssertEqual(harness.state.groups.siblingWids(of: 100)?.sorted(), [100, 101, 900], "\(harness.trace)")
        XCTAssertTrue(harness.state.carried.pendingGroupMembership.isEmpty)
    }

    /// A waiting mint's entry ends with its window: each member that goes is struck from it, and the last one
    /// takes the entry with it.
    func testAWaitingMintIsForgottenWhenItsWindowsMembersAreGone() {
        let harness = TestReducerRunner(initial: supersededMintFixture())
        harness.run(supersededMintSteps() + [.input(.windowDestroyed(wid: 100))])
        XCTAssertEqual(harness.state.carried.pendingGroupMembership[900], [101], "\(harness.trace)")
        harness.run([.input(.windowDestroyed(wid: 101))])
        XCTAssertNil(harness.state.carried.pendingGroupMembership[900], "\(harness.trace)")
    }
}
