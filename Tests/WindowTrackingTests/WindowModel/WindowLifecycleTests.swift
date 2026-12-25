import XCTest
@testable import WindowTracking

/// Pins the window lifecycle: the AX element end policy and the reducer's lifecycle transitions. See
/// docs/window-tracking/discovery.md.
final class WindowLifecycleTests: XCTestCase {
    private static let reaperPid: pid_t = 15690
    private static let finderPid: pid_t = 681
    private static let reaperMainWid: CGWindowID = 4274   // "Country Dance - REAPER v7.78"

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

    // MARK: AX element end policy

    func testAxNodeReplacementAlwaysKeepsTheWindow() {
        XCTAssertEqual(AxElementEndPolicy.decide(ax: .foundReplacement, surfacePresent: false,
            axQueryCoversWindow: true, appHidden: false), .replacementFound)
    }

    func testAxDestroyAndWindowServerAbsenceConfirmClose() {
        XCTAssertEqual(AxElementEndPolicy.decide(ax: .noAnswer, surfacePresent: false,
            axQueryCoversWindow: false, appHidden: false), .confirmedClosed)
    }

    func testRetainedSurfaceDoesNotShieldSemanticClose() {
        XCTAssertEqual(AxElementEndPolicy.decide(ax: .absent, surfacePresent: true,
            axQueryCoversWindow: true, appHidden: false), .confirmedClosed)
    }

    func testAnAbsenceTheListDoesNotCoverRemainsPending() {
        XCTAssertEqual(AxElementEndPolicy.decide(ax: .absent, surfacePresent: true,
            axQueryCoversWindow: false, appHidden: false), .inconclusive)
    }

    func testHiddenAppAbsenceRemainsPending() {
        XCTAssertEqual(AxElementEndPolicy.decide(ax: .absent, surfacePresent: true,
            axQueryCoversWindow: true, appHidden: true), .inconclusive)
        XCTAssertEqual(AxElementEndPolicy.decide(ax: .absent, surfacePresent: false,
            axQueryCoversWindow: true, appHidden: true), .confirmedClosed)
    }

    /// The app was busy when asked once whether the window still exists, and its surface is one the app keeps.
    func testAnUnansweredEndIsAskedAgain() {
        XCTAssertTrue(asksAgain(.inconclusive, .noAnswer))
        XCTAssertTrue(asksAgain(.inconclusive, nil))
        XCTAssertFalse(asksAgain(.inconclusive, .absent))
        XCTAssertFalse(asksAgain(.confirmedClosed, .noAnswer))
        XCTAssertFalse(asksAgain(.replacementFound, nil))
    }

    func testAWindowAlreadyAskedAboutIsNotAskedAgain() {
        XCTAssertFalse(asksAgain(.inconclusive, .noAnswer, isAskedAgainAlready: true))
    }

    private func asksAgain(_ verdict: AxElementEndVerdict, _ ax: AxElementEndAvailability?,
                           isAskedAgainAlready: Bool = false) -> Bool {
        AxElementEndPolicy.asksAgain(verdict, ax: ax, isAskedAgainAlready: isAskedAgainAlready)
    }

    // MARK: lifecycle transitions in the reducer

    func testWindowServerDestroyRetiresTheSurfaceBeforeRemovingIt() throws {
        var s = state([trackedWindow(Self.reaperMainWid, Self.reaperPid, "Main", order: 0)],
            frontmost: Self.reaperPid)
        let effects = WindowEventReducer.reduce(&s, .windowDestroyed(wid: Self.reaperMainWid))
        let retirement = try XCTUnwrap(effects.firstIndex(of: .retireSurface(Self.reaperMainWid)))
        let removal = try XCTUnwrap(effects.firstIndex(of: .removeWindow(Self.reaperMainWid)))
        XCTAssertLessThan(retirement, removal)
    }

    func testAxElementEndWaitsForCrossSourceReconciliation() {
        var s = state([trackedWindow(Self.reaperMainWid, Self.reaperPid, "Main", order: 0)],
            frontmost: Self.reaperPid)
        let effects = WindowEventReducer.reduce(&s, .axElementEnded(wid: Self.reaperMainWid))
        XCTAssertEqual(s.window(Self.reaperMainWid)?.isAxElementEnded, true)
        XCTAssertTrue(effects.contains(.reconcileAxElementEnd(Self.reaperMainWid)))
        XCTAssertFalse(effects.contains(.removeWindow(Self.reaperMainWid)))
        _ = WindowEventReducer.reduce(&s, .axElementReconciled(
            wid: Self.reaperMainWid, verdict: .inconclusive))
        XCTAssertEqual(s.window(Self.reaperMainWid)?.isAxElementEnded, false)
    }

    func testAxElementEndHidesTheWindowOnlyOnceItLeftTheScreen() {
        var s = state([trackedWindow(Self.reaperMainWid, Self.reaperPid, "Main", order: 0)],
            frontmost: Self.reaperPid)
        s.windows[0].isOrderedIn = true
        _ = WindowEventReducer.reduce(&s, .axElementEnded(wid: Self.reaperMainWid))
        XCTAssertEqual(s.window(Self.reaperMainWid)?.isClosingOffScreen(appHidden: false), false)
        _ = WindowEventReducer.reduce(&s, .windowOrderedOut(wid: Self.reaperMainWid, inSpaceTransition: false))
        XCTAssertEqual(s.window(Self.reaperMainWid)?.isClosingOffScreen(appHidden: false), true)
        _ = WindowEventReducer.reduce(&s, .axElementReconciled(
            wid: Self.reaperMainWid, verdict: .replacementFound))
        XCTAssertEqual(s.window(Self.reaperMainWid)?.isClosingOffScreen(appHidden: false), false)
    }

    func testHiddenAppElementEndKeepsItsOffScreenWindow() {
        var s = state([trackedWindow(Self.reaperMainWid, Self.reaperPid, "Main", order: 0)],
            frontmost: Self.reaperPid)
        _ = WindowEventReducer.reduce(&s, .windowOrderedOut(wid: Self.reaperMainWid, inSpaceTransition: false))
        _ = WindowEventReducer.reduce(&s, .axElementEnded(wid: Self.reaperMainWid))
        XCTAssertEqual(s.window(Self.reaperMainWid)?.isClosingOffScreen(appHidden: true), false)
        XCTAssertEqual(s.window(Self.reaperMainWid)?.isClosingOffScreen(appHidden: false), true)
        _ = WindowEventReducer.reduce(&s, .axElementReconciled(
            wid: Self.reaperMainWid, verdict: .inconclusive))
        XCTAssertEqual(s.window(Self.reaperMainWid)?.isClosingOffScreen(appHidden: false), false)
    }

    func testAxReplacementHealsWhileConfirmedCloseRemoves() {
        var s = state([trackedWindow(Self.reaperMainWid, Self.reaperPid, "Main", order: 0)],
            frontmost: Self.reaperPid)
        _ = WindowEventReducer.reduce(&s, .axElementEnded(wid: Self.reaperMainWid))
        let healed = WindowEventReducer.reduce(&s, .axElementReconciled(
            wid: Self.reaperMainWid, verdict: .replacementFound))
        XCTAssertEqual(s.window(Self.reaperMainWid)?.isAxElementEnded, false)
        XCTAssertFalse(healed.contains(.removeWindow(Self.reaperMainWid)))
        _ = WindowEventReducer.reduce(&s, .axElementEnded(wid: Self.reaperMainWid))
        let closed = WindowEventReducer.reduce(&s, .axElementReconciled(
            wid: Self.reaperMainWid, verdict: .confirmedClosed))
        XCTAssertTrue(closed.contains(.removeWindow(Self.reaperMainWid)))
    }
}
