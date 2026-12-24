import XCTest
@testable import WindowTracking

/// Which group and place a tab gets when its discovery lands late, from a scan or at launch.
final class WindowEventReducerTabDiscoveryTests: XCTestCase {
    /// Two Finder windows at one frame share the tab title "lwouis", captured at launch. Every window is newly tracked
    /// then and none was created, so the tab bar of the first must not claim the second.
    func testAWindowFoundAtLaunchDoesNotClaimAnotherWindowAtItsFrame() {
        func finderWindow(_ wid: CGWindowID, _ title: String) -> TrackedWindow {
            terminalTab(wid, title: title, size: CGSize(width: 920, height: 436), position: CGPoint(x: 220, y: 176), spaceIds: [3])
        }
        for wasCreated in [false, true] {
            let harness = TestReducerRunner(initial: terminalState(windows: [finderWindow(73977, "lwouis")]))
            if wasCreated { harness.run([.input(.windowCreated(wid: 73888, now: 10, inSpaceTransition: false))]) }
            harness.run([
                .track(finderWindow(73888, "Applications")),
                .input(.discoveryLanded(wid: 73888, accepted: true, newlyTracked: true, adoptedAsInactiveTab: false,
                                        queriedSpaceIds: [3], isOrderedIn: true, tabTitles: ["lwouis", "Applications"],
                                        tabGroupToken: nil)),
            ])
            XCTAssertEqual(harness.state.groups.siblingWids(of: 73977) != nil, wasCreated,
                           "a new tab does claim the one it replaced")
        }
    }

    /// A tab minted by a switch, then FULLSCREENED before its discovery lands, must keep the fullscreen Space
    /// it was given — not be forced Space-less as a backgrounded tab, which would make it phantom and leave
    /// its window with no tile.
    ///
    /// Both look the same to `pendingSpaceRemoval`, which remembers that an UNTRACKED wid left a Space:
    /// a backgrounding tab leaves its Space and stays nowhere, while a window going fullscreen leaves its old
    /// Space having just joined a new one. So the pending removal stores the Space it left, and counts only
    /// when the discovery query returns nothing or that same Space (which the per-window CGS query reports
    /// stale right after backgrounding).
    func testMintedTabThatGoesFullscreenBeforeDiscoveryKeepsItsSpace() {
        var s = TrackedWindowState()
        s.apps[1] = TrackedApp(state: ApplicationState(pid: 1, bundleIdentifier: "com.apple.finder",
            localizedName: "Finder", isHidden: false), isActive: true)
        s.visibleSpaces = [100]
        s.frontmostPid = 1
        let harness = TestReducerRunner(initial: s)
        harness.run([
            // the minted tab announces itself on the windowed Space, still untracked
            .input(.spaceMembershipChanged(wid: 5, spaceId: 1, added: true, now: 100.0, inSpaceTransition: false)),
            // the user fullscreens: it joins the fullscreen Space, then leaves the windowed one
            .input(.spaceMembershipChanged(wid: 5, spaceId: 100, added: true, now: 100.1, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 5, spaceId: 1, added: false, now: 100.2, inSpaceTransition: false)),
            // discovery finally lands, and CGS agrees it is on the fullscreen Space
            .track(finderTab(5, pid: 1, size: CGSize(width: 1440, height: 900), spaceIds: [100], fullscreen: true)),
            .input(.discoveryLanded(wid: 5, accepted: true, newlyTracked: true, adoptedAsInactiveTab: false,
                                    queriedSpaceIds: [100], isOrderedIn: true, tabTitles: nil, tabGroupToken: nil)),
        ])
        XCTAssertEqual(harness.violations, [])
        XCTAssertEqual(harness.state.window(5)?.spaceIds, [100])
        XCTAssertFalse(harness.state.isPhantom(harness.state.window(5)!))
    }

    /// A new tab opened while Glazier's launch scan is in flight: the scan saw the outgoing tab on screen, and
    /// its Space removal arrived before discovery. The per-window order-out subscription may not yet exist.
    /// The stale snapshot must not keep the outgoing tab separate from its group.
    func testATabBackgroundedBeforeItsDiscoveryLandsJoinsTheGroup() {
        // The user is in the new tab (101); the outgoing one (100) is behind it.
        let finderWindow = { (wid: CGWindowID, spaceIds: [UInt64]) in
            terminalTab(wid, title: "lwouis", size: CGSize(width: 920, height: 436),
                        position: CGPoint(x: 391, y: 272), spaceIds: spaceIds, lastFocusOrder: wid == 101 ? 0 : 1)
        }
        for sawOrderOut in [false, true] {
            let harness = TestReducerRunner(initial: terminalState(windows: []))
            if sawOrderOut { harness.run([.input(.windowOrderedOut(wid: 100, inSpaceTransition: false))]) }
            harness.run([
                .input(.spaceMembershipChanged(wid: 101, spaceId: 3, added: true, now: 10.0, inSpaceTransition: false)),
                .input(.spaceMembershipChanged(wid: 100, spaceId: 3, added: false, now: 10.0, inSpaceTransition: false)),
                .track(finderWindow(100, [3])),
                .input(.discoveryLanded(wid: 100, accepted: true, newlyTracked: true, adoptedAsInactiveTab: false,
                                        queriedSpaceIds: [], isOrderedIn: true, tabTitles: nil, tabGroupToken: nil)),
                .track(finderWindow(101, [3])),
                .input(.discoveryLanded(wid: 101, accepted: true, newlyTracked: true, adoptedAsInactiveTab: false,
                                        queriedSpaceIds: [3], isOrderedIn: true, tabTitles: ["lwouis", "lwouis", "lwouis"],
                                        tabGroupToken: nil)),
                .track(finderWindow(99, [])),
                .input(.discoveryLanded(wid: 99, accepted: true, newlyTracked: true, adoptedAsInactiveTab: true,
                                        queriedSpaceIds: [], isOrderedIn: false, tabTitles: nil, tabGroupToken: nil)),
            ])
            XCTAssertEqual(harness.violations, [], "sawOrderOut=\(sawOrderOut)")
            XCTAssertEqual(harness.state.groups.siblingWids(of: 101)?.sorted(), [99, 100, 101],
                           "sawOrderOut=\(sawOrderOut): \(harness.trace)")
            XCTAssertTrue(harness.state.groups.isTabbed(100), "sawOrderOut=\(sawOrderOut)")
            XCTAssertEqual(harness.state.window(100)?.isOrderedIn, false, "sawOrderOut=\(sawOrderOut)")
        }
    }

    /// The user clicks a background tab while it is being adopted. The join says that it is the active tab now.
    func testABackgroundTabClickedWhileItIsAdoptedIsOnItsSpace() {
        let size = CGSize(width: 900, height: 600)
        let join = TestReducerRunner.Step.input(.spaceMembershipChanged(wid: 2, spaceId: 1, added: true, now: 10,
                                                                        inSpaceTransition: false))
        let leave = TestReducerRunner.Step.input(.spaceMembershipChanged(wid: 2, spaceId: 1, added: false, now: 10.1,
                                                                         inSpaceTransition: false))
        for (steps, spaces) in [([join], [UInt64(1)]), ([join, leave], [])] {
            var s = TrackedWindowState()
            s.addFinder()
            s.windows = [finderTab(5, size: size, position: CGPoint(x: 400, y: 300), spaceIds: [1])]
            s.visibleSpaces = [1]
            let harness = TestReducerRunner(initial: s)
            harness.run(steps + [
                .track(finderTab(2, size: size, spaceIds: [])),
                .input(.discoveryLanded(wid: 2, accepted: true, newlyTracked: true, adoptedAsInactiveTab: true,
                                        queriedSpaceIds: [], isOrderedIn: false, tabTitles: nil, tabGroupToken: nil)),
            ])
            XCTAssertEqual(harness.state.window(2)?.spaceIds, spaces)
            XCTAssertEqual(harness.state.window(2)?.isOrderedIn, !spaces.isEmpty)
        }
    }

    /// Adopting an inactive tab never wipes the fullscreen active's Space. The scan starts while the window is still
    /// windowed, and its answer lands after the window has gone fullscreen, for a tab at the fullscreen frame.
    /// Announced to geometry as `newlyDiscovered`, the contract for "the brand-new ACTIVE tab that just took over",
    /// the Space-less tab would be elected the group's visible and its empty Space given to every member, so every
    /// member would go phantom and the window would show no tile.
    func testAdoptedInactiveTabDoesNotWipeTheFullscreenActivesSpace() {
        let fs = CGSize(width: 1440, height: 900)
        var s = TrackedWindowState()
        s.addFinder()
        s.windows = [finderTab(1, size: fs, spaceIds: [100], fullscreen: true, focus: 0)]
        s.visibleSpaces = [100]
        let harness = TestReducerRunner(initial: s)
        harness.run([
            .track(finderTab(2, size: fs, spaceIds: [])),
            .input(.discoveryLanded(wid: 2, accepted: true, newlyTracked: true, adoptedAsInactiveTab: true,
                                    queriedSpaceIds: [], isOrderedIn: true, tabTitles: nil, tabGroupToken: nil)),
        ])
        XCTAssertEqual(harness.violations, [])
        XCTAssertEqual(harness.state.window(1)?.spaceIds, [100])
        XCTAssertFalse(harness.state.isTabbed(harness.state.window(1)!))
        XCTAssertFalse(harness.state.isPhantom(harness.state.window(1)!))
        XCTAssertTrue(harness.state.isTabbed(harness.state.window(2)!), "\(harness.trace)")
    }

    /// On a FULLSCREEN Finder window, switching the visible tab to "Movies" then immediately opening the
    /// switcher must show "Movies". A fullscreen switch to a REUSED background wid reaches physical discovery
    /// with no promotion attached — no 808, no create, and (the wid untracked at its Space-join) no
    /// `pendingFocusPromotion` — so the switched-to tab is learned only via the show's AX scan, which
    /// `.track`s it at the BACK of the MRU. Geometry elects it as the group's visible (`newlyDiscovered`),
    /// but `groupRepresentative` picks by focus order, so a background sibling focused more recently would
    /// win the tile. Discovery fronts the elected-visible newly-discovered tab so it represents its group at
    /// once.
    func testFullscreenTabSwitchToAReusedWidFrontsItAtDiscovery() {
        var s = TrackedWindowState()
        s.addFinder()
        let fs = CGSize(width: 1440, height: 900)
        // The group's other tabs as they stand before the switch is discovered: Space-less background tabs
        // of the fullscreen window, both focused MORE RECENTLY than the tab about to be discovered. (They're
        // ungrouped + Space-less here → phantom-hidden, the state right after their old active backgrounded;
        // the currently-focused window is a separate on-screen window, so neither hidden tab is the front.)
        s.windows = [
            finderTab(200, size: CGSize(width: 900, height: 600), spaceIds: [22], focus: 0),  // the current front
            finderTab(39, size: fs, spaceIds: [], fullscreen: true, focus: 1),   // more recent than 134 → would wrongly win the tile
            finderTab(141, size: fs, spaceIds: [], fullscreen: true, focus: 2),
        ]
        s.visibleSpaces = [22]
        let harness = TestReducerRunner(initial: s)
        // The AX scan discovers the switched-to "Movies" tab: tracked at the BACK of the MRU, on the
        // fullscreen Space, with NO preceding focus / create / Space-join event to have fronted it.
        harness.run([
            .track(finderTab(134, size: fs, spaceIds: [22], fullscreen: true, focus: 0, title: "Movies")),
            .input(.discoveryLanded(wid: 134, accepted: true, newlyTracked: true, adoptedAsInactiveTab: false,
                                    queriedSpaceIds: [22], isOrderedIn: true, tabTitles: nil, tabGroupToken: nil)),
        ])
        XCTAssertEqual(harness.violations, [], "convergence: \(harness.trace)")
        // The switched-to tab represents its group — the switcher shows "Movies", not a background sibling.
        let gid = harness.state.groups.groupId(of: 134)
        XCTAssertNotNil(gid, "the fullscreen tabs grouped: \(harness.trace)")
        XCTAssertEqual(gid.flatMap { harness.state.groups.representativeByGroup[$0] }, 134,
                       "the newly-discovered active tab must represent, not the more-recently-focused sibling: \(harness.trace)")
        XCTAssertEqual(harness.state.groups.siblingWids(of: 134)?.sorted(), [39, 134, 141])
        XCTAssertEqual(harness.state.window(134)?.lastFocusOrder, 0, "the switched-to tab was fronted at discovery")
    }

    /// Clicking a background tab fronts it even when we never managed to GROUP it.
    ///
    /// Finder's tabs share one title and keep a stale frame while they are backgrounded, so the AX-title
    /// match names nothing and geometry sees two different positions: the tab sits tracked, Space-less and
    /// ordered-out, linked to nobody. The switch is then a Space-join for a window `isTabbed` says nothing
    /// about. A gate that writes no focus for it lets the group that forms a beat later, once the tab is
    /// on-screen and readable, re-elect the tab the user just LEFT as the one it draws — the wrong tab, for
    /// good.
    func testSwitchingToAnAdoptedButUngroupedTabFrontsIt() {
        var active = terminalTab(549, spaceIds: [3], lastFocusOrder: 0)
        active.isOrderedIn = true
        let adopted = terminalTab(544, lastFocusOrder: 1)          // no Space, not ordered in, in no group
        let harness = TestReducerRunner(initial: terminalState(windows: [active, adopted]))
        harness.run([.input(.spaceMembershipChanged(wid: 544, spaceId: 3, added: true, now: 100.0,
                                                    inSpaceTransition: false))])
        XCTAssertEqual(harness.violations, [])
        XCTAssertEqual(harness.state.mruWids, [544, 549])
        // and that is what decides the tile once the group finally forms
        let members = [harness.state.window(549)!, harness.state.window(544)!].map { harness.state.tabWindow($0) }
        XCTAssertEqual(TabGroupResolver.groupRepresentative(members), 544)
    }

    /// The same shape with the app in the BACKGROUND is not a tab switch the user made, and must not front
    /// anything: a window quietly rejoining a Space is not attention.
    func testAnUngroupedTabJoiningASpaceOfAnInactiveAppDoesNotFront() {
        var s = terminalState(windows: [terminalTab(549, spaceIds: [3], lastFocusOrder: 0), terminalTab(544, lastFocusOrder: 1)])
        s.apps[500]?.isActive = false
        s.frontmostPid = nil
        let harness = TestReducerRunner(initial: s)
        harness.run([.input(.spaceMembershipChanged(wid: 544, spaceId: 3, added: true, now: 100.0,
                                                    inSpaceTransition: false))])
        XCTAssertEqual(harness.state.mruWids, [549, 544])
    }
}
