import XCTest
@testable import WindowTracking

/// The order of windows across several picks, and when windows are shown again.
final class WindowEventReducerFocusOrderTests: XCTestCase {
    /// Terminal (pid 500) with Space 3 on screen.
    private func state(_ windows: [TrackedWindow], frontmostPid: pid_t = 500) -> TrackedWindowState {
        var state = TrackedWindowState()
        state.windows = windows
        state.apps[500] = ApplicationState(pid: 500, bundleIdentifier: "com.apple.Terminal", localizedName: "Terminal", isHidden: false)
        state.visibleSpaces = [3]
        state.frontmostPid = frontmostPid
        return state
    }

    /// Two picks in a row in the switcher, both of the same app, 219 ms apart in a captured log. The first activates the
    /// app. The second moves inside the app already in front, which activates nothing, so only the app's own answer says
    /// that the user moved. Focusing a window that has the focus sends nothing either, so an answer left unused is
    /// never made good.
    func testTwoPicksInTheSameAppBothMoveTheOrder() {
        let appA = trackedWindow(100, 500, order: 1, spaceIds: [3])
        let appB = trackedWindow(101, 500, order: 2, spaceIds: [3])
        let other = trackedWindow(200, 700, order: 0, spaceIds: [3])   // the app picked away from
        var s = state( [appA, appB, other], frontmostPid: 700)
        s.apps[700] = ApplicationState(pid: 700, bundleIdentifier: "com.tencent.xinWeChat",
            localizedName: "WeChat", isHidden: false)
        let harness = TestReducerRunner(initial: s)
        harness.run([
            // pick 1: the app's window A. The activation arrives, then the app names A
            .input(.appActivated(pid: 500, now: 10.0)),
            .input(.attentionCommitted(wid: 100, at: 10.0)),
            // pick 2, a beat later: window B of the app already in front, and the app names B. No activation
            // follows, and the 808 it produces is not attention.
            .input(.attentionCommitted(wid: 101, at: 10.219)),
        ])
        XCTAssertEqual(harness.state.window(101)?.lastFocusOrder, 0, "the second pick was heard")
        XCTAssertEqual(harness.state.window(100)?.lastFocusOrder, 1)
    }

    /// An app that HIDES its window instead of closing it (WeChat to the tray) keeps the CGWindow, so
    /// reopening re-shows the SAME wid — no create event, no 808, just an order-in of a wid we had removed.
    /// Discovery then takes ~80ms, and a user switching inside that gap must not strand the window at the
    /// very back of the MRU, as the last tile. It must land
    /// where its order-in earns: behind the window focused during the gap, ahead of everything older.
    func testReshownWindowLandsBehindWhatWasFocusedDuringItsDiscoveryGap() {
        let focusedInGap = trackedWindow(100, 500, order: 0, spaceIds: [3])
        let older = trackedWindow(101, 500, order: 1, spaceIds: [3])
        var s = state( [focusedInGap, older], frontmostPid: 600)
        s.apps[600] = ApplicationState(pid: 600, bundleIdentifier: "com.tencent.xinWeChat",
            localizedName: "WeChat", isHidden: false)
        let harness = TestReducerRunner(initial: s)
        harness.run([
            // WeChat is frontmost and re-shows its hidden window: untracked wid, so only a discovery is armed
            .input(.windowOrderedIn(wid: 150, now: 10.0, inSpaceTransition: false)),
            // the user switches to another app's window before that discovery lands
            .input(.appActivated(pid: 500, now: 10.05)),
            .input(.attentionCommitted(wid: 100, at: 10.1)),
            .track(trackedWindow(150, 600, order: 0, spaceIds: [3])),
            .input(.discoveryLanded(wid: 150, accepted: true, newlyTracked: true, spaceMembership: .known([3]), isOrderedIn: true)),
        ])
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
        let front = trackedWindow(100, 500, order: 0, spaceIds: [3])
        var s = state( [front], frontmostPid: 500)
        s.apps[600] = ApplicationState(pid: 600, bundleIdentifier: "com.tencent.xinWeChat",
            localizedName: "WeChat", isHidden: false)
        let harness = TestReducerRunner(initial: s)
        harness.run([
            .input(.windowOrderedIn(wid: 150, now: 10.0, inSpaceTransition: false)),
            .track(trackedWindow(150, 600, order: 0, spaceIds: [3])),
            .input(.discoveryLanded(wid: 150, accepted: true, newlyTracked: true, spaceMembership: .known([3]), isOrderedIn: true)),
        ])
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
        let wentFullscreen = trackedWindow(37901, 500, order: 0, spaceIds: [4])
        let otherApp = trackedWindow(44617, 700, order: 1, spaceIds: [4])
        let sibling = trackedWindow(51081, 500, order: 2, spaceIds: [4])
        var s = state( [wentFullscreen, otherApp, sibling])
        s.apps[700] = ApplicationState(pid: 700, bundleIdentifier: "com.anthropic.claudefordesktop",
            localizedName: "Claude", isHidden: false)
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
        XCTAssertEqual(harness.state.window(37901)?.lastFocusOrder, 0, "the window we fullscreened keeps the front")
        XCTAssertEqual(harness.state.window(44617)?.lastFocusOrder, 1, "the other app's window was not overtaken")
        XCTAssertEqual(harness.state.window(51081)?.lastFocusOrder, 2, "the untouched sibling stayed where it was")
    }
}
