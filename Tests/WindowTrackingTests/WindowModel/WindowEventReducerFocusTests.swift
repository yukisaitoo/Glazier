import XCTest
@testable import WindowTracking

/// Pins what may move the window order, and what may not. See docs/window-tracking/focus.md.
final class WindowEventReducerFocusTests: XCTestCase {

    private static let reaperPid: pid_t = 15690
    private static let finderPid: pid_t = 681
    private static let reaperMainWid: CGWindowID = 4274   // "Country Dance - REAPER v7.78"
    private static let reaperDialogWid: CGWindowID = 4557 // "Insert Multiple Media Items"
    private static let finderWid: CGWindowID = 664        // "Liebesleid"

    /// A one-Space state with the REAPER and Finder apps, the given windows and the given frontmost pid.
    private func state(_ windows: [TrackedWindow], frontmost: pid_t) -> TrackedWindowState {
        var s = TrackedWindowState()
        s.windows = windows
        s.apps[Self.reaperPid] = ApplicationState(pid: Self.reaperPid,
            bundleIdentifier: "com.cockos.reaper", localizedName: "REAPER", isHidden: false)
        s.apps[Self.finderPid] = ApplicationState(pid: Self.finderPid,
            bundleIdentifier: "com.apple.finder", localizedName: "Finder", isHidden: false)
        s.frontmostPid = frontmost
        s.visibleSpaces = [1]
        return s
    }

    private func order(_ state: TrackedWindowState, _ wid: CGWindowID) -> Int? {
        state.window(wid)?.lastFocusOrder
    }

    // MARK: the front of the MRU after a removal

    /// Another app holds slot 1, but focus never crosses apps because a window closed: the frontmost app's
    /// own next window takes the front, and `.applyFocus` names it so the live model agrees.
    func testRemovingTheFocusedWindowPromotesTheFrontmostAppsNextWindow() {
        var s = state([
            trackedWindow(Self.reaperDialogWid, Self.reaperPid, "Insert Multiple Media Items", order: 0),
            trackedWindow(Self.finderWid, Self.finderPid, "Liebesleid", order: 1),
            trackedWindow(Self.reaperMainWid, Self.reaperPid, "Country Dance - REAPER v7.78", order: 2),
        ], frontmost: Self.reaperPid)
        let effects = WindowEventReducer.reduce(&s, .windowDestroyed(wid: Self.reaperDialogWid))
        XCTAssertTrue(effects.contains(.applyFocus(Self.reaperMainWid)))
        XCTAssertEqual(order(s, Self.reaperMainWid), 0)
    }

    /// An ordinary close of a background window leaves slot 0 alone — nothing to repair, nothing bumped.
    func testRemovingANonFrontWindowPromotesNothing() {
        var s = state([
            trackedWindow(Self.reaperMainWid, Self.reaperPid, "Country Dance - REAPER v7.78", order: 0),
            trackedWindow(Self.finderWid, Self.finderPid, "Liebesleid", order: 1),
            trackedWindow(Self.reaperDialogWid, Self.reaperPid, "Insert Multiple Media Items", order: 2),
        ], frontmost: Self.reaperPid)
        let effects = WindowEventReducer.reduce(&s, .windowDestroyed(wid: Self.reaperDialogWid))
        XCTAssertFalse(effects.contains { if case .applyFocus = $0 { return true } else { return false } })
        XCTAssertEqual(order(s, Self.reaperMainWid), 0)
    }

    /// The frontmost app's last window closes: there is nothing of its own left to promote, so the order stands.
    func testRemovingTheFrontmostAppsOnlyWindowPromotesNothing() {
        var s = state([
            trackedWindow(Self.reaperMainWid, Self.reaperPid, "Country Dance - REAPER v7.78", order: 0),
            trackedWindow(Self.finderWid, Self.finderPid, "Liebesleid", order: 1),
        ], frontmost: Self.reaperPid)
        let effects = WindowEventReducer.reduce(&s, .windowDestroyed(wid: Self.reaperMainWid))
        XCTAssertFalse(effects.contains { if case .applyFocus = $0 { return true } else { return false } })
    }

    /// A minimized window is off screen and never received the focus the closing window gave up.
    func testMinimizedWindowsAreNotPromoted() {
        var s = state([
            trackedWindow(Self.reaperDialogWid, Self.reaperPid, "Insert Multiple Media Items", order: 0),
            trackedWindow(Self.reaperMainWid, Self.reaperPid, "Country Dance - REAPER v7.78", order: 1,
                isMinimized: true),
            trackedWindow(Self.finderWid, Self.finderPid, "Liebesleid", order: 2),
        ], frontmost: Self.reaperPid)
        let effects = WindowEventReducer.reduce(&s, .windowDestroyed(wid: Self.reaperDialogWid))
        XCTAssertFalse(effects.contains(.applyFocus(Self.reaperMainWid)))
    }

    func testMinimizingTheFocusedWindowPromotesTheFrontmostAppsNextWindow() {
        var s = state([
            trackedWindow(Self.reaperDialogWid, Self.reaperPid, "Dialog", order: 0),
            trackedWindow(Self.finderWid, Self.finderPid, "Liebesleid", order: 1),
            trackedWindow(Self.reaperMainWid, Self.reaperPid, "Main", order: 2),
        ], frontmost: Self.reaperPid)
        s.carried.offScreen.insert(Self.reaperDialogWid)
        let snapshot = WsWindowSnapshot(wid: Self.reaperDialogWid, position: CGPoint(x: 10, y: 10),
            size: CGSize(width: 800, height: 600), isFullscreen: false, isVisible: false, isMinimized: true)
        let effects = WindowEventReducer.reduce(&s, .windowServerStateRead([snapshot]))
        XCTAssertTrue(effects.contains(.applyFocus(Self.reaperMainWid)))
        XCTAssertEqual(s.mruFrontWid, Self.reaperMainWid)
    }

    /// A phantom is not something the user can see either, so it never takes the slot.
    func testPhantomWindowsAreNotPromoted() throws {
        let phantom: CGWindowID = 4600
        var s = state([
            trackedWindow(Self.reaperDialogWid, Self.reaperPid, "Insert Multiple Media Items", order: 0),
            trackedWindow(phantom, Self.reaperPid, "phantom", order: 1, cgsPhantomLatch: true),
            trackedWindow(Self.reaperMainWid, Self.reaperPid, "Country Dance - REAPER v7.78", order: 2),
        ], frontmost: Self.reaperPid)
        XCTAssertTrue(try XCTUnwrap(s.window(phantom)).isPhantom, "precondition: a phantom")
        let effects = WindowEventReducer.reduce(&s, .windowDestroyed(wid: Self.reaperDialogWid))
        XCTAssertTrue(effects.contains(.applyFocus(Self.reaperMainWid)))
        XCTAssertFalse(effects.contains(.applyFocus(phantom)))
    }

    // MARK: nothing physical may move the order

    /// Finder in front with REAPER's window behind it; used by the attention tests in this section.
    private func twoAppState() -> TrackedWindowState {
        var s = state([trackedWindow(Self.reaperMainWid, Self.reaperPid, "REAPER", order: 1),
                       trackedWindow(Self.finderWid, Self.finderPid, "Finder", order: 0)],
                      frontmost: Self.finderPid)
        s.now = 100
        return s
    }

    /// **Physical events are not attention.** A raw focus event is the WindowServer saying a window came
    /// forward. That is not the user going there, and it may not say so.
    func testAFocusEventCannotMoveTheOrder() {
        var s = twoAppState()
        _ = WindowEventReducer.reduce(&s, .windowFocused(wid: Self.reaperMainWid, now: 100))
        XCTAssertEqual(s.mruFrontWid, Self.finderWid,
                       "an 808 moved the front; physical evidence is not attention")
    }

    func testAnOrderInCannotMoveTheOrder() {
        var s = twoAppState()
        _ = WindowEventReducer.reduce(&s, .windowOrderedIn(wid: Self.reaperMainWid, now: 100,
                                                           inSpaceTransition: false))
        XCTAssertEqual(s.mruFrontWid, Self.finderWid)
    }

    /// Bringing forward the least recent of three windows moves every rank, but only two windows are captured:
    /// the one now in front and the one that held the front. The window between them kept its pixels.
    func testAFocusCapturesOnlyTheNewAndThePreviousFront() {
        var s = state([trackedWindow(Self.reaperMainWid, Self.reaperPid, "REAPER", order: 2),
                       trackedWindow(Self.reaperDialogWid, Self.reaperPid, "Insert", order: 1),
                       trackedWindow(Self.finderWid, Self.finderPid, "Finder", order: 0)],
                      frontmost: Self.finderPid)
        s.now = 100
        let effects = WindowEventReducer.reduce(&s, .attentionCommitted(wid: Self.reaperMainWid, at: 100))
        XCTAssertEqual(s.mruFrontWid, Self.reaperMainWid)
        XCTAssertEqual(s.window(Self.reaperDialogWid)?.lastFocusOrder, 2)
        XCTAssertTrue(effects.contains(.refreshUi(wids: [Self.reaperMainWid, Self.finderWid], onlyWhileSwitcherOpen: false)),
                      "\(effects)")
    }

    /// A commit naming a window nobody tracks is ignored rather than fabricating one.
    func testCommittedAttentionForAnUnknownWindowIsIgnored() {
        var s = twoAppState()
        let effects = WindowEventReducer.reduce(&s, .attentionCommitted(wid: 999_999, at: 100))
        XCTAssertTrue(effects.isEmpty)
        XCTAssertEqual(s.mruFrontWid, Self.finderWid)
    }

    // MARK: a window being born

    /// The birth sequence the WindowServer actually emits, from the live capture: a create, a join of the
    /// visible Space, then discovery once the OS has sized the window (it is published at 0×0 first).
    private func birthSteps(_ wid: CGWindowID, _ pid: pid_t, _ title: String) -> [TestReducerRunner.Step] {
        [.input(.windowCreated(wid: wid, now: 100, inSpaceTransition: false)),
         .input(.spaceMembershipChanged(wid: wid, spaceId: 1, added: true, now: 100,
                                        inSpaceTransition: false)),
         .track(trackedWindow(wid, pid, title, order: 0)),
         .input(.discoveryLanded(wid: wid, accepted: true, newlyTracked: true, spaceMembership: .known([1]), isOrderedIn: true))]
    }

    /// **A window being born is not the user going to it**, seen live. The user is in Finder while an app
    /// finishes launching behind them; its windows must be discovered without taking the front. The join of
    /// the visible Space asserts a promotion, which is right for a REUSED wid arriving with no create event
    /// (a tab switch mints no create) and wrong for every birth.
    func testAWindowBornInTheBackgroundDoesNotTakeTheFront() {
        var s = state([trackedWindow(Self.finderWid, Self.finderPid, "Finder", order: 0)], frontmost: Self.finderPid)
        s.now = 100
        let harness = TestReducerRunner(initial: s)
        harness.run(birthSteps(Self.reaperDialogWid, Self.reaperPid, "Untitled"))
        XCTAssertEqual(harness.state.mruFrontWid, Self.finderWid,
                       "a window opening behind the user took the front from where they actually were")
        XCTAssertNotNil(harness.state.window(Self.reaperDialogWid), "and it must still be discovered")
    }

    /// The same rule when the born window belongs to the app the user is ALREADY in, seen live: twenty
    /// windows opening at once is not twenty visits, so the window they were on keeps the front. Being in
    /// the app is what makes this the harder half — the frontmost-app test the circumstantial promotion
    /// applies would pass here.
    func testABurstOfWindowsBornInTheFrontmostAppDoesNotMoveTheFront() {
        var s = state([trackedWindow(Self.reaperMainWid, Self.reaperPid, "REAPER", order: 0),
                       trackedWindow(Self.finderWid, Self.finderPid, "Finder", order: 1)],
                      frontmost: Self.reaperPid)
        s.now = 100
        let harness = TestReducerRunner(initial: s)
        for (i, wid) in [CGWindowID(5001), 5002, 5003].enumerated() {
            harness.run(birthSteps(wid, Self.reaperPid, "Burst \(i)"))
        }
        XCTAssertEqual(harness.state.mruFrontWid, Self.reaperMainWid,
                       "windows being born in the frontmost app moved the front off the window the user was on")
    }

    // MARK: App Exposé — the re-show around a pick

    /// A long-unfocused window of the front app.
    private static let reaperStaleWid: CGWindowID = 4601

    /// The wids in the order the switcher would draw them.
    private func mruWids(_ state: TrackedWindowState) -> [CGWindowID] {
        state.windows.sorted { $0.lastFocusOrder < $1.lastFocusOrder }.map(\.wid)
    }

    /// **Picking a window in App Exposé moves that window, and nothing else.**
    ///
    /// App Exposé shows every window of the front app, and the pick puts them all back at once: a burst of
    /// order-ins in the OS's layout order rather than the user's, with no order-out in front of them, either
    /// side of the click that named the window they chose. Read as in-app raises, those order-ins walk the
    /// app's OTHER windows to the top behind the pick, putting a window untouched for hours at the front of
    /// the switcher.
    ///
    /// Another app's window sits BETWEEN the app's own windows in the order, because that is what makes the
    /// damage visible: with them already adjacent, a burst that re-fronts all three changes nothing anybody
    /// can see.
    func testAnAppExposePickMovesOnlyThePickedWindow() {
        var s = state([
            trackedWindow(Self.reaperMainWid, Self.reaperPid, "where the user was", order: 0),
            trackedWindow(Self.finderWid, Self.finderPid, "Finder", order: 1),
            trackedWindow(Self.reaperDialogWid, Self.reaperPid, "another window of the app", order: 2),
            trackedWindow(Self.reaperStaleWid, Self.reaperPid, "not opened in a long time", order: 3),
        ], frontmost: Self.reaperPid)
        s.now = 100
        let harness = TestReducerRunner(initial: s)
        let reshow = { (wid: CGWindowID, now: TimeInterval) -> TestReducerRunner.Step in
            .input(.windowOrderedIn(wid: wid, now: now, inSpaceTransition: false))
        }
        // the OS starts putting the desktop back before the click has been decided
        harness.run([reshow(Self.reaperDialogWid, 100.1), reshow(Self.reaperMainWid, 100.2)])
        XCTAssertEqual(mruWids(harness.state),
                       [Self.reaperMainWid, Self.finderWid, Self.reaperDialogWid, Self.reaperStaleWid],
                       "the re-show burst moved the order on its own; an 815 says a window is on screen, "
                       + "never that the user went to it")
        // the click on the thumbnail, which is the one thing here that names a window
        harness.run([.input(.attentionCommitted(wid: Self.reaperStaleWid, at: 100.3))])
        // and the tail of the same burst, arriving after the pick
        harness.run([reshow(Self.reaperStaleWid, 100.4), reshow(Self.reaperDialogWid, 100.5),
                     .input(.windowFocused(wid: Self.reaperStaleWid, now: 100.5))])
        XCTAssertEqual(mruWids(harness.state),
                       [Self.reaperStaleWid, Self.reaperMainWid, Self.finderWid, Self.reaperDialogWid],
                       "App Exposé's pick moved more than the window it picked: the windows the user never "
                       + "chose came back at the front, ahead of the other app's window they had used since")
    }
}
