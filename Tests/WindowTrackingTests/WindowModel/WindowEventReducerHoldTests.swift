import XCTest
@testable import WindowTracking

/// What a hold keeps drawn while a tab swap is under way, and the Spaces lent to a group's members.
final class WindowEventReducerHoldTests: XCTestCase {
    /// A Cmd+T burst, as logged on macOS 26.6.2: the user's window (100) backgrounds behind the first new tab
    /// and is held, then that tab (101) backgrounds behind the next one before its own discovery lands.
    /// Holding 101 too would draw two tiles for one window until the group forms.
    func testASecondTabBackgroundedBeforeDiscoveryIsNotHeldBesideTheFirst() {
        let finderWindow = { (wid: CGWindowID, spaceIds: [UInt64]) in
            terminalTab(wid, title: "Recents", size: CGSize(width: 920, height: 436),
                        position: CGPoint(x: 162, y: 117), spaceIds: spaceIds, lastFocusOrder: 0)
        }
        let harness = TestReducerRunner(initial: terminalState(windows: [finderWindow(100, [3])]))
        harness.run([
            .input(.windowCreated(wid: 101, now: 10.0, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 101, spaceId: 3, added: true, now: 10.0, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 100, spaceId: 3, added: false, now: 10.0, inSpaceTransition: false)),
            .input(.windowCreated(wid: 102, now: 10.12, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 102, spaceId: 3, added: true, now: 10.12, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 101, spaceId: 3, added: false, now: 10.12, inSpaceTransition: false)),
            .track(finderWindow(101, [])),
            .input(.discoveryLanded(wid: 101, accepted: true, newlyTracked: true, adoptedAsInactiveTab: false,
                                    queriedSpaceIds: [], isOrderedIn: false, tabTitles: nil, tabGroupToken: nil)),
        ])
        XCTAssertEqual(harness.violations, [])
        XCTAssertEqual(harness.state.held, [100], "trace: \(harness.trace)")
    }

    /// A Cmd+T burst, as logged on macOS 27: a middle tab's discovery lands after the burst's last tab has
    /// been discovered and is already drawn at the same frame. Holding the late tab too, ungrouped, would draw a
    /// second tile until the next release check.
    func testATabDiscoveredAfterItsReplacementIsDrawnIsNotHeld() {
        let finderWindow = { (wid: CGWindowID, spaceIds: [UInt64]) in
            terminalTab(wid, title: "lwouis", size: CGSize(width: 812, height: 452),
                        position: CGPoint(x: 449, y: 429), spaceIds: spaceIds, lastFocusOrder: 0)
        }
        let harness = TestReducerRunner(initial: terminalState(windows: [finderWindow(100, [3])]))
        harness.run([
            .input(.windowCreated(wid: 101, now: 10.0, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 101, spaceId: 3, added: true, now: 10.0, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 100, spaceId: 3, added: false, now: 10.0, inSpaceTransition: false)),
            .input(.windowCreated(wid: 102, now: 10.5, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 102, spaceId: 3, added: true, now: 10.5, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 101, spaceId: 3, added: false, now: 10.5, inSpaceTransition: false)),
            .input(.windowCreated(wid: 103, now: 11.0, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 103, spaceId: 3, added: true, now: 11.0, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 102, spaceId: 3, added: false, now: 11.0, inSpaceTransition: false)),
            .track(finderWindow(103, [3])),
            .input(.discoveryLanded(wid: 103, accepted: true, newlyTracked: true, adoptedAsInactiveTab: false,
                                    queriedSpaceIds: [3], isOrderedIn: true, tabTitles: ["lwouis", "lwouis", "lwouis", "lwouis"],
                                    tabGroupToken: nil)),
            .input(.holdReleaseCheck(wid: 100, attempt: 0)),
            .track(finderWindow(101, [])),
            .input(.discoveryLanded(wid: 101, accepted: true, newlyTracked: true, adoptedAsInactiveTab: false,
                                    queriedSpaceIds: [], isOrderedIn: false, tabTitles: nil, tabGroupToken: nil)),
        ])
        XCTAssertEqual(harness.violations, [])
        XCTAssertFalse(harness.state.held.contains(101), "trace: \(harness.trace)")
        XCTAssertEqual(harness.state.groups.siblingWids(of: 103)?.sorted(), [100, 101, 103])
    }

    /// A held fullscreen tile stays held while a SEPARATE fullscreen window of the same app, on another
    /// Space, has the identical frame: that window is not its replacement. A ⌘T burst inside a fullscreen
    /// Finder window churns UNTRACKED wids on the fullscreen Space, so the tracked active's own 1326 arms the
    /// hold; releasing it to the look-alike would leave nothing drawn for the window, so it would go phantom
    /// and its tile would vanish. The events are transcribed from a live capture.
    func testFullscreenBurstKeepsTheHeldTileWhileAnotherFullscreenWindowExists() {
        let fs = CGSize(width: 1440, height: 900)
        var s = TrackedWindowState()
        s.addFinder()
        s.windows = [
            finderTab(91409, size: fs, spaceIds: [5335], fullscreen: true, focus: 0),   // the window being burst into
            finderTab(75934, size: fs, spaceIds: [4594], fullscreen: true, focus: 1),   // a SEPARATE window, same frame
        ]
        s.visibleSpaces = [5335]
        let harness = TestReducerRunner(initial: s)
        harness.run([
            // 19:36:51.242 the burst's tabs churn as untracked wids on the fullscreen Space
            .input(.spaceMembershipChanged(wid: 91483, spaceId: 5335, added: true, now: 100.0, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 91484, spaceId: 5335, added: true, now: 100.001, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 91410, spaceId: 5335, added: false, now: 100.002, inSpaceTransition: false)),
            // 19:36:51.245 the tracked active backgrounds behind the newest tab ⇒ the hold arms
            .input(.spaceMembershipChanged(wid: 91409, spaceId: 5335, added: false, now: 100.003, inSpaceTransition: false)),
            // 19:36:51.499 the Spaces re-query confirms it is on no Space (CGS probed it: empty)
            .input(.spacesSynced(windowToSpaces: [91409: [], 75934: [4594]], queried: [91409, 75934],
                answered: [91409, 75934], placedByWindowServer: [], topologyChanged: false)),
            // ~19:36:51.6 the hold-release check fires while the burst is still going
            .input(.holdReleaseCheck(wid: 91409, attempt: 0)),
        ])
        XCTAssertEqual(harness.violations, [])
        // the tile is still standing: held, therefore not phantom, therefore drawn
        XCTAssertTrue(harness.state.held.contains(91409), "trace: \(harness.trace)")
        XCTAssertFalse(harness.state.isPhantom(harness.state.window(91409)!))
        // and the unrelated fullscreen window is untouched on its own Space
        XCTAssertEqual(harness.state.window(75934)?.spaceIds, [4594])
    }

    /// Two windows of one app fill the screen. A new tab opens in one of them, and its discovery takes longer than the
    /// first look at the hold. The other window is at the same frame and is not the replacement.
    func testASameFrameNeighbourDoesNotEndTheHoldWhileTheNewTabIsStillComing() {
        let size = CGSize(width: 1440, height: 900)
        var s = TrackedWindowState()
        s.addFinder()
        s.windows = [finderTab(1, size: size, spaceIds: [1], focus: 0), finderTab(2, size: size, spaceIds: [1], focus: 1)]
        for i in s.windows.indices { s.windows[i].isOrderedIn = true }
        s.visibleSpaces = [1]
        let harness = TestReducerRunner(initial: s)
        harness.run([
            .input(.windowCreated(wid: 3, now: 10, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 3, spaceId: 1, added: true, now: 10.01, inSpaceTransition: false)),
            .input(.windowOrderedOut(wid: 1, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 1, spaceId: 1, added: false, now: 10.02, inSpaceTransition: false)),
            .input(.holdReleaseCheck(wid: 1, attempt: 0)),
        ])
        XCTAssertTrue(harness.state.held.contains(1), "\(harness.trace)")
        XCTAssertFalse(harness.state.isPhantom(harness.state.window(1)!))
        harness.run([
            .track(finderTab(3, size: size, spaceIds: [1])),
            .input(.discoveryLanded(wid: 3, accepted: true, newlyTracked: true, adoptedAsInactiveTab: false,
                                    queriedSpaceIds: [1], isOrderedIn: true, tabTitles: ["lwouis", "lwouis"], tabGroupToken: 7)),
            .input(.holdReleaseCheck(wid: 1, attempt: 1)),
        ])
        XCTAssertEqual(harness.state.held, [])
        XCTAssertEqual(harness.state.groups.siblingWids(of: 3).map(Set.init), [1, 3])
    }

    /// Leaving a group drops no Space, and the lent mark stays, so that no claim rule takes the window for one on screen
    /// in its own right. Only evidence may empty the Space: a sync that places the window nowhere, or a 1326.
    ///
    /// "Move Tab to New Window" forms the group again around the two that stayed, which lets the torn-out window go. An
    /// empty `spaceIds` says that CGS places the window nowhere, and it is on Space 3: its tile would be gone until
    /// the next sync (515 ms, measured).
    func testLeavingAGroupKeepsTheLentSpaceSoALiveWindowIsNotHidden() {
        var s = terminalState(windows: [terminalTab(1, spaceIds: [3], lastFocusOrder: 2),
                                terminalTab(2, spaceIds: [3], spaceIsBorrowed: true, lastFocusOrder: 0),
                                terminalTab(3, spaceIds: [3], lastFocusOrder: 1)])
        s.formGroup([1, 2], representative: 2, reason: "test")
        s.formGroup([1, 3], representative: 1, reason: "test")   // exact-set: 2 is ungrouped
        let tornOut = s.window(2)!
        XCTAssertEqual(tornOut.spaceIds, [3],
                       "leaving a group must not assert 'CGS places this window nowhere' on its own")
        XCTAssertTrue(tornOut.spaceIsBorrowed,
                      "the Space stays OUR annotation, so every claim rule still sees through it")
        XCTAssertFalse(s.isPhantom(tornOut), "the window the user just tore out must keep its tile")
    }

    /// A representative that goes Space-less must not borrow a Space that CONTRADICTS the one it just left.
    /// Background tabs carry borrowed Spaces, and a tab left over from the window's pre-fullscreen life still
    /// carries the OLD windowed Space. Borrowing that back would put a fullscreen group on a Space it has long
    /// left; its own tabs would then read as "genuinely on-screen" and could no longer be claimed, so the
    /// window would flash two tiles. A borrowed source is still accepted: every tab of a windowed window has a
    /// borrowed Space, and refusing those makes the representative vanish mid-swap.
    func testRepresentativeDoesNotBorrowASpaceItJustLeft() {
        var s = TrackedWindowState()
        s.addFinder()
        let fs = CGSize(width: 1440, height: 900)
        s.windows = [
            finderTab(1, size: fs, spaceIds: [1], borrowed: true, fullscreen: true, focus: 1),   // stale pre-fullscreen borrow
            finderTab(2, size: fs, spaceIds: [100], fullscreen: true, focus: 0),     // the rep; its 1326 is next
        ]
        s.visibleSpaces = [100]
        s.formGroup([2, 1], representative: 2, reason: "fixture")
        let harness = TestReducerRunner(initial: s)
        // the Space switch takes the fullscreen window off its Space for a beat
        harness.run([.input(.spaceMembershipChanged(wid: 2, spaceId: 100, added: false, now: 100.0,
                                                    inSpaceTransition: false))])
        XCTAssertNotEqual(harness.state.window(2)?.spaceIds, [1],
                          "borrowed the stale Space of the window's pre-fullscreen life: \(harness.trace)")
    }

    /// ...but a borrowed source on the Space it just left is accepted.
    func testRepresentativeBorrowsABorrowedSpaceItJustLeft() {
        var s = TrackedWindowState()
        s.addFinder()
        let fs = CGSize(width: 1440, height: 900)
        s.windows = [
            finderTab(1, size: fs, spaceIds: [100], borrowed: true, fullscreen: true, focus: 1),
            finderTab(2, size: fs, spaceIds: [100], fullscreen: true, focus: 0),
        ]
        s.visibleSpaces = [100]
        s.formGroup([2, 1], representative: 2, reason: "fixture")
        let harness = TestReducerRunner(initial: s)
        harness.run([.input(.spaceMembershipChanged(wid: 2, spaceId: 100, added: false, now: 100.0,
                                                    inSpaceTransition: false))])
        XCTAssertEqual(harness.state.window(2)?.spaceIds, [100], "\(harness.trace)")
    }
}
