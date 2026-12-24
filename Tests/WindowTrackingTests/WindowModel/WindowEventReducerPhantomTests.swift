import XCTest
@testable import WindowTracking

/// Pins the reducer's phantom-related EFFECTS across the CGS pass (`cgsWindowListsRead`), the order events,
/// attention, and the transparent re-read. Drives `WindowEventReducer.reduce` directly and inspects the
/// returned effects, because
/// `.removeWindowlessPlaceholder` is display-side: the replay harness deliberately swallows it, so a
/// scenario replay cannot observe it. See docs/window-tracking/spaces-and-visibility.md.
final class WindowEventReducerPhantomTests: XCTestCase {

    private static let slackPid: pid_t = 89789
    private static let slackWid: CGWindowID = 140743
    private static let otherPid: pid_t = 1471
    private static let otherWid: CGWindowID = 194

    /// Slack's real window, on the current Space, latched phantom by an earlier CGS pass.
    ///
    /// The kernel reads the WindowServer's ordered-in bit, so a test that means "this window is on screen"
    /// says so on the window (`isOrderedIn`) rather than by putting its wid in a list argument.
    private func slackWindow(latchedPhantom: Bool = true, lastFocusOrder: Int = 0,
                             isOrderedIn: Bool = false) -> TrackedWindow {
        trackedWindow(Self.slackWid, Self.slackPid, "Slack", order: lastFocusOrder,
            size: CGSize(width: 2056, height: 1204), position: CGPoint(x: 0, y: 40),
            cgsPhantomLatch: latchedPhantom, isOrderedIn: isOrderedIn, creationOrder: 1)
    }

    private func state(_ windows: [TrackedWindow], appIsActive: Bool = false) -> TrackedWindowState {
        var s = TrackedWindowState()
        s.windows = windows
        s.apps[Self.slackPid] = TrackedApp(
            state: ApplicationState(pid: Self.slackPid, bundleIdentifier: "com.tinyspeck.slackmacgap",
                                    localizedName: "Slack", isHidden: false),
            isActive: appIsActive)
        s.apps[Self.otherPid] = TrackedApp(
            state: ApplicationState(pid: Self.otherPid, bundleIdentifier: "com.google.Chrome",
                                    localizedName: "Google Chrome", isHidden: false),
            isActive: false)
        s.visibleSpaces = [1]
        s.frontmostPid = appIsActive ? Self.slackPid : nil
        return s
    }

    private func dropsPlaceholder(_ effects: [ReducerEffect]) -> Bool {
        effects.contains(.removeWindowlessPlaceholder(pid: Self.slackPid))
    }

    func testSnapshotSilenceDoesNotJudgeAWindowCreatedAfterIssue() {
        var s = state([slackWindow(latchedPhantom: false)])
        let effects = WindowEventReducer.reduce(&s,
            .cgsWindowListsRead(visible: [], all: [], queried: []))
        XCTAssertFalse(s.windows[0].cgsPhantomLatch)
        XCTAssertTrue(effects.isEmpty)
    }

    // MARK: - A. Un-phantoming drops the app's stale windowless placeholder

    /// Slack's window is latched phantom, so its app also carries a windowless placeholder tile. The CGS
    /// pass then lists the window as visible and clears the verdict. Without the effect the placeholder
    /// survives forever and the app shows TWO tiles. Un-phantoming drops the placeholder and never ADDS one.
    func testUnphantomingEmitsRemoveWindowlessPlaceholder() {
        var s = state([slackWindow(latchedPhantom: true)])
        XCTAssertTrue(s.isPhantom(s.windows[0]), "precondition: latched and off screen")
        let effects = WindowEventReducer.reduce(&s, .cgsWindowListsRead(
            visible: [Self.slackWid], all: [Self.slackWid], queried: [Self.slackWid]))
        XCTAssertFalse(s.isPhantom(s.windows[0]))
        XCTAssertTrue(dropsPlaceholder(effects))
        XCTAssertFalse(effects.contains(.addWindowlessPlaceholder(pid: Self.slackPid)))
    }

    /// The negative side: listed in no visible list, an off-screen latched window stays phantom.
    func testCgsPassAloneCannotClearAnOffScreenWindow() {
        var s = state([slackWindow(latchedPhantom: true)])
        XCTAssertTrue(s.isPhantom(s.windows[0]), "precondition: latched and off screen")
        let effects = WindowEventReducer.reduce(&s, .cgsWindowListsRead(
            visible: [], all: [Self.slackWid], queried: [Self.slackWid]))
        XCTAssertTrue(s.isPhantom(s.windows[0]), "the CGS pass alone cannot clear an off-screen window")
        XCTAssertFalse(dropsPlaceholder(effects))
    }

    /// The same flip, on the order-in. The window coming back on screen is a WindowServer
    /// order-in, which lands ~250ms before the CGS pass would have run — so the placeholder must be dropped
    /// from THERE, or Slack keeps a real tile and a windowless one at the same time.
    func testOrderInUnphantomsAndDropsThePlaceholder() {
        var s = state([slackWindow(latchedPhantom: true)])
        XCTAssertTrue(s.isPhantom(s.windows[0]), "precondition: latched and off screen")
        let effects = WindowEventReducer.reduce(&s, .windowOrderedIn(wid: Self.slackWid, now: 10,
            inSpaceTransition: false))
        XCTAssertFalse(s.isPhantom(s.windows[0]))
        XCTAssertTrue(dropsPlaceholder(effects))
    }

    /// The opposite edge is deliberately NOT symmetric, and this pins the asymmetry so nobody "fixes" it.
    /// Going off screen is not evidence of anything on its own — a minimize, a Space move and an app-hide
    /// all look like it — so the synchronous verdict keeps a window that still holds a Space, and only the
    /// authoritative CGS pass may latch it phantom. Un-phantoming is the direction that can be decided from
    /// one fact, which is why only that half rides the order event.
    func testOrderOutAloneDoesNotPhantomAWindowThatStillHoldsASpace() {
        var s = state([slackWindow(latchedPhantom: false, isOrderedIn: true)])
        XCTAssertFalse(s.isPhantom(s.windows[0]), "precondition: on screen, not phantom")
        let effects = WindowEventReducer.reduce(&s, .windowOrderedOut(wid: Self.slackWid,
            inSpaceTransition: false))
        XCTAssertFalse(s.isPhantom(s.windows[0]))
        XCTAssertFalse(effects.contains(.addWindowlessPlaceholder(pid: Self.slackPid)))
    }

    /// The same asymmetry for a window an earlier CGS pass latched: the order-in that brought it back is what
    /// beat the latch, so a later order-out (minimized, hidden, or moved off the visible Space) must not put
    /// the latch back in charge and swap the window for an icon placeholder.
    func testAnOrderInClearsTheLatchSoALaterOrderOutDoesNotRephantom() {
        var s = state([slackWindow(latchedPhantom: true)])
        _ = WindowEventReducer.reduce(&s, .windowOrderedIn(wid: Self.slackWid, now: 10, inSpaceTransition: false))
        let effects = WindowEventReducer.reduce(&s, .windowOrderedOut(wid: Self.slackWid,
            inSpaceTransition: false))
        XCTAssertFalse(s.isPhantom(s.windows[0]))
        XCTAssertFalse(effects.contains(.addWindowlessPlaceholder(pid: Self.slackPid)))
    }

    /// No flip, no placeholder drop: a steady-state pass must not churn the list on every CGS read.
    func testNoFlipDropsNoPlaceholder() {
        var s = state([slackWindow(latchedPhantom: false, isOrderedIn: true)])
        let effects = WindowEventReducer.reduce(&s, .cgsWindowListsRead(
            visible: [Self.slackWid], all: [Self.slackWid], queried: [Self.slackWid]))
        XCTAssertFalse(dropsPlaceholder(effects))
    }

    // MARK: - B. An on-screen window is never a phantom

    /// Slack reopened from the Dock: CGS still tags the window invisible and reports no Space for it, while
    /// the WindowServer has it ordered in. It must not be flagged phantom — otherwise it is hidden while
    /// still holding MRU slot 0, and the switcher's "previously-focused window" default skips a window and
    /// lands on the wrong app. The verdict comes from the ordered-in bit, a fact about the window; it does
    /// not depend on MRU order or on the frontmost app.
    func testOnScreenWindowSurvivesTheOrderedOutSignal() {
        var s = state([slackWindow(latchedPhantom: false, lastFocusOrder: 0, isOrderedIn: true)],
                      appIsActive: true)
        _ = WindowEventReducer.reduce(&s, .cgsWindowListsRead(
            visible: [], all: [Self.slackWid], queried: [Self.slackWid]))
        XCTAssertFalse(s.isPhantom(s.windows[0]))
        XCTAssertFalse(s.windows[0].cgsPhantomLatch, "the CGS pass latched a window the WindowServer shows on screen")
    }

    /// The same window while the WindowServer is NOT showing it: that is the `orderOut:` / `show:false`
    /// family, and it is a phantom whether or not its app happens to be frontmost.
    func testOrderedOutWindowIsFlaggedEvenWhenItsAppIsFrontmost() {
        var s = state([slackWindow(latchedPhantom: false, lastFocusOrder: 0)], appIsActive: true)
        _ = WindowEventReducer.reduce(&s, .cgsWindowListsRead(
            visible: [], all: [Self.slackWid], queried: [Self.slackWid]))
        XCTAssertTrue(s.isPhantom(s.windows[0]))
    }

    // MARK: - C. Attention clears a stale phantom immediately

    func testAttentionRefreshesAlphaWithoutAssumingTheWindowIsOpaque() {
        var window = slackWindow(latchedPhantom: false, isOrderedIn: true)
        window.alpha = 0
        var s = state([window], appIsActive: true)
        let effects = WindowEventReducer.reduce(&s, .attentionCommitted(wid: Self.slackWid,
            observed: Self.slackWid, at: 10))
        XCTAssertTrue(effects.contains(.queryWindowServerState(wids: [Self.slackWid])))
        XCTAssertEqual(s.window(Self.slackWid)?.alpha, 0, "focus cannot invent a compositing alpha")
        XCTAssertTrue(s.isPhantom(s.window(Self.slackWid)!))
    }

    /// An already-real window changes nothing: no spurious placeholder removal on every decision.
    func testAttentionOnARealWindowEmitsNoPlaceholderRemoval() {
        var s = state([slackWindow(latchedPhantom: false, lastFocusOrder: 3)], appIsActive: true)
        let effects = WindowEventReducer.reduce(&s, .attentionCommitted(wid: Self.slackWid,
            observed: Self.slackWid, at: 10.0))
        XCTAssertFalse(dropsPlaceholder(effects))
    }


    /// The CGS pass runs only when a list is shown, a beat after it appears, so a window the user has just focused
    /// could still be hidden by a stale latch. Attention is proof: it clears the latch at once, and drops the
    /// placeholder its app grew while it looked windowless.
    func testTheReopenedWindowsLatchIsCleared() {
        // Another app's window in front gives the MRU somewhere to shift the bump to.
        var s = state([slackWindow(latchedPhantom: true, lastFocusOrder: 1),
            trackedWindow(Self.otherWid, Self.otherPid, "Chrome", order: 0)], appIsActive: true)
        XCTAssertTrue(s.isPhantom(s.windows[0]), "precondition: latched phantom")
        let effects = WindowEventReducer.reduce(&s, .attentionCommitted(wid: Self.slackWid,
            observed: Self.slackWid, at: 10.0))
        XCTAssertFalse(s.isPhantom(s.windows[0]))
        XCTAssertEqual(s.window(Self.slackWid)?.lastFocusOrder, 0)
        XCTAssertTrue(dropsPlaceholder(effects))
    }

    // MARK: - D. An app whose last window turns phantom gets its placeholder in the SAME pass

    /// The other half of the placeholder's lifecycle: the app is now windowless, so its placeholder comes with this
    /// verdict. The shell's per-app sweep runs BEFORE the verdicts are applied and judges the previous latch, so left
    /// to it the app has no place in the focus order until the next sweep.
    func testLastWindowTurningPhantomEmitsAddWindowlessPlaceholder() {
        var s = state([slackWindow(latchedPhantom: false)])
        let effects = WindowEventReducer.reduce(&s, .cgsWindowListsRead(
            visible: [], all: [Self.slackWid], queried: [Self.slackWid]))
        XCTAssertTrue(s.isPhantom(s.windows[0]), "precondition: the weak signal must have flagged it")
        XCTAssertTrue(effects.contains(.addWindowlessPlaceholder(pid: Self.slackPid)))
        XCTAssertFalse(dropsPlaceholder(effects))
    }

    /// One window of several turning phantom leaves the app with something to show, so no placeholder: that
    /// is the duplicate-tile bug in the other direction.
    func testPhantomWithAnotherRealWindowLeftEmitsNoAdd() {
        let secondWid: CGWindowID = Self.slackWid + 1
        var second = slackWindow(latchedPhantom: false, lastFocusOrder: 1, isOrderedIn: true)
        second.wid = secondWid
        second.id = "wid-\(secondWid)"
        var s = state([slackWindow(latchedPhantom: false), second])
        let effects = WindowEventReducer.reduce(&s, .cgsWindowListsRead(
            visible: [secondWid], all: [Self.slackWid, secondWid], queried: [Self.slackWid, secondWid]))
        XCTAssertTrue(s.isPhantom(s.windows[0]), "precondition: only the first window flipped")
        XCTAssertFalse(s.isPhantom(s.windows[1]))
        XCTAssertFalse(effects.contains(.addWindowlessPlaceholder(pid: Self.slackPid)))
    }

    // MARK: - E. A window read on screen and fully transparent is read again

    private func snapshot(alpha: Float, isVisible: Bool = true) -> ReducerInput {
        .windowServerStateRead([WsWindowSnapshot(wid: Self.slackWid, position: CGPoint(x: 0, y: 40),
                                                 size: CGSize(width: 2056, height: 1204), isFullscreen: false,
                                                 isVisible: isVisible, alpha: alpha)])
    }

    private func rereads(_ effects: [ReducerEffect]) -> Bool {
        effects.contains(.queryWindowServerStateLater(wids: [Self.slackWid]))
    }

    /// Finder fades the window a tab is dragged out of (macOS 27.0.1). Read mid-fade and never again, the torn-out
    /// window would keep alpha 0 and be hidden as a phantom.
    func testAWindowOnScreenAndFullyTransparentIsReadAgain() {
        var s = state([slackWindow(latchedPhantom: false, isOrderedIn: true)])
        XCTAssertTrue(rereads(WindowEventReducer.reduce(&s, snapshot(alpha: 0))))
    }

    /// An invisible reminder window stays transparent: it is not polled for the life of the window.
    func testTheReReadsOfATransparentWindowAreBounded() {
        var s = state([slackWindow(latchedPhantom: false, isOrderedIn: true)])
        for _ in 0..<WindowEventReducer.transparentRereadLimit {
            XCTAssertTrue(rereads(WindowEventReducer.reduce(&s, snapshot(alpha: 0))))
        }
        XCTAssertFalse(rereads(WindowEventReducer.reduce(&s, snapshot(alpha: 0))))
    }

    func testAnOpaqueReadResetsTheBound() {
        var s = state([slackWindow(latchedPhantom: false, isOrderedIn: true)])
        for _ in 0..<WindowEventReducer.transparentRereadLimit { _ = WindowEventReducer.reduce(&s, snapshot(alpha: 0)) }
        XCTAssertFalse(rereads(WindowEventReducer.reduce(&s, snapshot(alpha: 1))))
        XCTAssertTrue(rereads(WindowEventReducer.reduce(&s, snapshot(alpha: 0))))
    }

    /// Off screen, a transparent window is not mid-animation on screen: nothing to re-read.
    func testATransparentWindowOffScreenIsNotReadAgain() {
        var s = state([slackWindow(latchedPhantom: false, isOrderedIn: true)])
        XCTAssertFalse(rereads(WindowEventReducer.reduce(&s, snapshot(alpha: 0, isVisible: false))))
    }
}
