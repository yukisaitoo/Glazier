import XCTest
@testable import WindowTracking

/// The order of windows when nobody focused one: the guess from their stacking at startup, and windows shown
/// again.
final class WindowEventReducerFocusOrderTests: XCTestCase {
    /// A z-order seed on a cold model (every `focusedAt` still 0) still reports the wids it moved and asks for
    /// a repaint (see `seedFocusOrderFromZOrder`).
    func testZOrderReportsWhatItMovedOnAColdModel() {
        let harness = TestReducerRunner(initial: terminalState(windows: [
            terminalTab(100, spaceIds: [3], lastFocusOrder: 0),
            terminalTab(101, spaceIds: [3], lastFocusOrder: 1),
            terminalTab(102, spaceIds: [3], lastFocusOrder: 2)]))
        harness.run([.input(.zOrderRead(widsTopFirst: [102, 100, 101]))])
        XCTAssertEqual(harness.state.mruWids, [102, 100, 101])
        XCTAssertEqual(harness.refreshes.flatMap { $0.wids }.sorted(), [100, 101, 102])
        XCTAssertTrue(harness.trace.contains { $0.contains("zOrder seed reordered") }, "\(harness.trace)")
    }

    /// ...but a window we WATCHED being focused keeps its place. A real focus is knowledge; stacking is a
    /// guess. The visible-Space query cannot see a focused tab that has backgrounded into its own window (live
    /// capture, 2026-08-02), so a seed written over the focus order would send it to the back.
    func testZOrderNeverDemotesAWindowThatWasActuallyFocused() {
        var focused = terminalTab(100, spaceIds: [3], lastFocusOrder: 0)
        focused.focusedAt = 10.0
        let harness = TestReducerRunner(initial: terminalState(windows: [
            focused,
            terminalTab(101, spaceIds: [3], lastFocusOrder: 1),
            terminalTab(102, spaceIds: [3], lastFocusOrder: 2)]))
        harness.run([.input(.zOrderRead(widsTopFirst: [101, 102]))])   // 100 is off-screen, hence absent
        XCTAssertEqual(harness.violations, [])
        XCTAssertEqual(harness.state.mruWids, [100, 101, 102])
    }

    /// The other side of it: a seed that genuinely changes nothing must stay silent, or every startup seed
    /// repaints for no reason.
    func testZOrderThatChangesNothingSaysNothing() {
        let harness = TestReducerRunner(initial: terminalState(windows: [
            terminalTab(100, spaceIds: [3], lastFocusOrder: 0),
            terminalTab(101, spaceIds: [3], lastFocusOrder: 1),
            terminalTab(102, spaceIds: [3], lastFocusOrder: 2)]))
        harness.run([.input(.zOrderRead(widsTopFirst: [100, 101, 102]))])
        XCTAssertEqual(harness.state.mruWids, [100, 101, 102])
        XCTAssertEqual(harness.refreshes.flatMap { $0.wids }, [])
        XCTAssertFalse(harness.trace.contains { $0.contains("zOrder seed reordered") })
    }

    /// A window the query cannot see — a background tab, another Space, minimized — is not being ranked by
    /// it. Those keep their relative order, behind the ones it did see.
    func testZOrderPutsWindowsItCannotSeeBehindTheStackedOnes() {
        let harness = TestReducerRunner(initial: terminalState(windows: [
            terminalTab(100, spaceIds: [], lastFocusOrder: 0),
            terminalTab(101, spaceIds: [], lastFocusOrder: 1),
            terminalTab(102, spaceIds: [3], lastFocusOrder: 2)]))
        harness.run([.input(.zOrderRead(widsTopFirst: [102]))])
        XCTAssertEqual(harness.state.mruWids, [102, 100, 101])
    }

    /// Two picks in a row in the switcher, both of the same app, 219 ms apart in a captured log. The first activates the
    /// app. The second moves inside the app already in front, which activates nothing, so only the app's own answer says
    /// that the user moved. Focusing a window that has the focus sends nothing either, so an answer left unused is
    /// never made good.
    func testTwoPicksInTheSameAppBothMoveTheOrder() {
        let appA = terminalTab(100, spaceIds: [3], lastFocusOrder: 1)
        let appB = terminalTab(101, spaceIds: [3], lastFocusOrder: 2)
        let other = terminalTab(200, pid: 700, spaceIds: [3], lastFocusOrder: 0)   // the app picked away from
        var s = terminalState(windows: [appA, appB, other], frontmostPid: 700)
        s.apps[700] = TrackedApp(state: ApplicationState(pid: 700, bundleIdentifier: "com.tencent.xinWeChat",
            localizedName: "WeChat", isHidden: false), isActive: true)
        let harness = TestReducerRunner(initial: s)
        harness.run([
            // pick 1: the app's window A. The activation arrives, then the app names A
            .setFrontmost(pid: 500),
            .input(.appActivated(pid: 500, now: 10.0)),
            .input(.attentionCommitted(wid: 100, observed: 100, at: 10.0)),
            // pick 2, a beat later: window B of the app already in front, and the app names B. No activation
            // follows, and the 808 it produces is not attention.
            .input(.attentionCommitted(wid: 101, observed: 101, at: 10.219)),
        ])
        XCTAssertEqual(harness.violations, [])
        XCTAssertEqual(harness.state.window(101)?.lastFocusOrder, 0, "the second pick was heard")
        XCTAssertEqual(harness.state.window(100)?.lastFocusOrder, 1)
    }

    /// An app that HIDES its window instead of closing it (WeChat to the tray) keeps the CGWindow, so
    /// reopening re-shows the SAME wid — no create event, no 808, just an order-in of a wid we had removed.
    /// Discovery then takes ~80ms, and a user switching inside that gap must not strand the window at the
    /// very back of the MRU, behind even the windowless placeholders (Weixin on the last tile). It must land
    /// where its order-in earns: behind the window focused during the gap, ahead of everything older.
    func testReshownWindowLandsBehindWhatWasFocusedDuringItsDiscoveryGap() {
        let focusedInGap = terminalTab(100, spaceIds: [3], lastFocusOrder: 0)
        let older = terminalTab(101, spaceIds: [3], lastFocusOrder: 1)
        var s = terminalState(windows: [focusedInGap, older], frontmostPid: 600)
        s.apps[600] = TrackedApp(state: ApplicationState(pid: 600, bundleIdentifier: "com.tencent.xinWeChat",
            localizedName: "WeChat", isHidden: false), isActive: true)
        let harness = TestReducerRunner(initial: s)
        harness.run([
            // WeChat is frontmost and re-shows its hidden window: untracked wid, so only a discovery is armed
            .input(.windowOrderedIn(wid: 150, now: 10.0, inSpaceTransition: false)),
            // the user switches to another app's window before that discovery lands
            .setFrontmost(pid: 500),
            .input(.attentionCommitted(wid: 100, observed: 100, at: 10.1)),
            .track(terminalTab(150, pid: 600, spaceIds: [3])),
            .input(.discoveryLanded(wid: 150, accepted: true, newlyTracked: true, adoptedAsInactiveTab: false,
                                    queriedSpaceIds: [3], isOrderedIn: true, tabTitles: nil, tabGroupToken: nil)),
        ])
        XCTAssertEqual(harness.violations, [])
        XCTAssertEqual(harness.state.window(100)?.lastFocusOrder, 0, "the window focused during the gap keeps the front")
        // Its app was frontmost at the order-in, so discovery places it at the order-in's time (a
        // circumstantial promotion), behind the attention that came after it.
        XCTAssertNotNil(harness.state.window(150))
        XCTAssertEqual(harness.state.window(150)?.lastFocusOrder, 1, "behind the window focused during the gap")
        XCTAssertEqual(harness.state.window(101)?.lastFocusOrder, 2, "ahead of everything older")
    }

    /// The same order-in, but the window turns out to belong to an app that was NOT frontmost when it
    /// appeared. An untracked order-in is circumstantial — it only means focus for the frontmost app's own
    /// window — and the pid can only be checked once discovery names it. No promotion.
    func testReshownWindowOfAnAppThatWasNotFrontmostIsNotPromoted() {
        let front = terminalTab(100, spaceIds: [3], lastFocusOrder: 0)
        var s = terminalState(windows: [front], frontmostPid: 500)
        s.apps[600] = TrackedApp(state: ApplicationState(pid: 600, bundleIdentifier: "com.tencent.xinWeChat",
            localizedName: "WeChat", isHidden: false), isActive: false)
        let harness = TestReducerRunner(initial: s)
        harness.run([
            .input(.windowOrderedIn(wid: 150, now: 10.0, inSpaceTransition: false)),
            .track(terminalTab(150, pid: 600, spaceIds: [3])),
            .input(.discoveryLanded(wid: 150, accepted: true, newlyTracked: true, adoptedAsInactiveTab: false,
                                    queriedSpaceIds: [3], isOrderedIn: true, tabTitles: nil, tabGroupToken: nil)),
        ])
        XCTAssertEqual(harness.violations, [])
        XCTAssertEqual(harness.state.window(100)?.lastFocusOrder, 0)
        XCTAssertEqual(harness.state.window(150)?.lastFocusOrder, 1, "appended, not promoted")
    }

    /// Leaving fullscreen must not re-front the app's other windows. Recorded on macOS 26 with two Chrome
    /// windows and another app's window between them in the MRU: fullscreen the front Chrome window, then
    /// leave fullscreen. Nobody focuses the other Chrome window, but the desktop Space comes back on screen
    /// and every window on it is ordered in. Nothing physical may move the order, so "Chrome(1)/Other/
    /// Chrome(2)" must stay that way.
    ///
    /// The timestamps are the capture's. In the capture the Space notification landed 519ms after the last
    /// order-in, so it is not replayed: `inSpaceTransition` was false for the whole re-show and could never
    /// have been the gate.
    func testLeavingFullscreenDoesNotRefrontTheAppsOtherWindows() {
        let wentFullscreen = terminalTab(37901, spaceIds: [4], lastFocusOrder: 0)
        let otherApp = terminalTab(44617, pid: 700, spaceIds: [4], lastFocusOrder: 1)
        let sibling = terminalTab(51081, spaceIds: [4], lastFocusOrder: 2)
        var s = terminalState(windows: [wentFullscreen, otherApp, sibling])
        s.apps[700] = TrackedApp(state: ApplicationState(pid: 700, bundleIdentifier: "com.anthropic.claudefordesktop",
            localizedName: "Claude", isHidden: false), isActive: false)
        let harness = TestReducerRunner(initial: s)
        harness.run([
            // entering fullscreen takes the desktop Space off screen; these 816s beat the Space notification
            .input(.windowOrderedIn(wid: 37901, now: 22.015, inSpaceTransition: false)),
            .input(.windowOrderedOut(wid: 37901, inSpaceTransition: false)),
            .input(.windowOrderedOut(wid: 44617, inSpaceTransition: false)),
            .input(.windowOrderedOut(wid: 51081, inSpaceTransition: false)),
            // leaving it brings them back, still ahead of the Space notification
            .input(.windowOrderedIn(wid: 37901, now: 26.196, inSpaceTransition: false)),
            .input(.windowOrderedIn(wid: 44617, now: 26.206, inSpaceTransition: false)),
            .input(.windowOrderedIn(wid: 51081, now: 26.206, inSpaceTransition: false)),
            .input(.windowFocused(wid: 37901, now: 26.216)),
        ])
        XCTAssertEqual(harness.violations, [])
        XCTAssertEqual(harness.state.window(37901)?.lastFocusOrder, 0, "the window we fullscreened keeps the front")
        XCTAssertEqual(harness.state.window(44617)?.lastFocusOrder, 1, "the other app's window was not overtaken")
        XCTAssertEqual(harness.state.window(51081)?.lastFocusOrder, 2, "the untouched sibling stayed where it was")
    }
}
