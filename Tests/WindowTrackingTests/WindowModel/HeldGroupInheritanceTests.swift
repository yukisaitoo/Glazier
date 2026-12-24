import XCTest
@testable import WindowTracking

/// A native-tab app's held tab and the group it hands over. A click on another of the app's windows while a tab is
/// held must not fold that window into the held group: a separate window sits at its own frame, a tab wears the held
/// window's frame or none yet. And the joiner a leaving tab hands its group to is the same in every process.
final class HeldGroupInheritanceTests: XCTestCase {
    private let pid: pid_t = 42
    private static let names: [CGWindowID: String] = [9: "Desktop", 10: "Documents", 11: "Recents", 20: "Applications"]

    private func finder(_ wid: CGWindowID, order: Int, spaceIds: [UInt64] = [1], pos: CGPoint = CGPoint(x: 10, y: 10),
                        orderedIn: Bool = true) -> TrackedWindow {
        var w = trackedWindow(wid, pid, Self.names[wid] ?? "x\(wid)", order: order, spaceIds: spaceIds,
            position: pos, isOrderedIn: orderedIn)
        w.spaceMembershipObservation = spaceIds.isEmpty ? .unavailable : .known(spaceIds)
        return w
    }

    private func finderState(_ windows: [TrackedWindow]) -> TrackedWindowState {
        var s = TrackedWindowState()
        s.windows = windows
        s.apps[pid] = TrackedApp(state: ApplicationState(pid: pid, bundleIdentifier: "com.apple.finder",
            localizedName: "Finder", isHidden: false), isActive: true)
        s.frontmostPid = pid
        s.visibleSpaces = [1]
        return s
    }

    private func isShown(_ s: TrackedWindowState, _ wid: CGWindowID) -> Bool {
        s.windows.contains { $0.wid == wid && !s.isTabbed($0) && !s.isPhantom($0) }
    }

    /// Several untracked joiners can name the leaving tab (a stale edge survives beside a fresh one). The pick
    /// must not depend on Dictionary order, which is seeded per process, or a replay disagrees with the live run.
    func testTheSuccessorAmongSeveralJoinersIsTheSameInEveryProcess() {
        var s = finderState([finder(10, order: 0)])
        s.carried.lastWindowCreatedAt = 0.9
        for wid: CGWindowID in 501...508 {
            s.carried.pendingHandoverEdge[wid] = .init(partnerWid: 10, pendingSideJoined: true)
        }
        _ = WindowEventReducer.reduce(&s, .spaceMembershipChanged(wid: 10, spaceId: 1, added: false, now: 1, inSpaceTransition: false))
        XCTAssertEqual(s.carried.pendingGroupInheritance[508], [10])
        XCTAssertEqual(Set(s.carried.pendingGroupInheritance.keys), [508])
    }

    /// Cmd+T on a one-tab Finder window, attention admits the new tab, then the user clicks another Finder window.
    func testClickingAnotherWindowWhileATabIsHeldKeepsItSeparate() {
        let r = TestReducerRunner(initial: finderState([finder(10, order: 0), finder(20, order: 1, pos: CGPoint(x: 500, y: 300))]))
        r.run([.input(.windowCreated(wid: 11, now: 1, inSpaceTransition: false)),
               .input(.spaceMembershipChanged(wid: 11, spaceId: 1, added: true, now: 1.01, inSpaceTransition: false)),
               .input(.spaceMembershipChanged(wid: 10, spaceId: 1, added: false, now: 1.02, inSpaceTransition: false)),
               .track(finder(11, order: 0)),
               .input(.attentionCommitted(wid: 11, observed: 11, at: 1.05)),
               .input(.attentionCommitted(wid: 20, observed: 20, at: 1.3))])
        XCTAssertNil(r.state.groups.groupId(of: 20))
        XCTAssertTrue(isShown(r.state, 20))
        XCTAssertEqual(r.violations, [])
    }

    /// A background Finder window with tabs goes fullscreen and Finder answers by activating its other window.
    /// Nothing repairs a wrong merge here, so the window would vanish for the session.
    func testATabbedWindowGoingFullscreenDoesNotSwallowTheWindowTheAppActivates() {
        var s = finderState([finder(10, order: 1), finder(9, order: 2, spaceIds: [], orderedIn: false),
                             finder(20, order: 0, pos: CGPoint(x: 500, y: 300))])
        _ = s.formGroup([10, 9], representative: 10, reason: "fixture")
        s.windows[1].spaceIds = [1]
        s.windows[1].spaceIsBorrowed = true
        let r = TestReducerRunner(initial: s)
        r.run([.input(.windowCreated(wid: 30, now: 1, inSpaceTransition: false)),
               .input(.spaceMembershipChanged(wid: 10, spaceId: 1, added: false, now: 1.02, inSpaceTransition: true)),
               .input(.attentionCommitted(wid: 20, observed: 20, at: 1.5))])
        XCTAssertNil(r.state.groups.groupId(of: 20))
        r.run([.setSpaces(visible: [2]),
               .input(.spaceMembershipChanged(wid: 10, spaceId: 2, added: true, now: 1.8, inSpaceTransition: true)),
               .input(.windowServerStateRead([WsWindowSnapshot(wid: 10, position: .zero, size: CGSize(width: 1440, height: 900),
                   isFullscreen: true, isVisible: true)])),
               .input(.spaceChangeSettled),
               .input(.holdReleaseCheck(wid: 10, attempt: 0)),
               .input(.titleAndTabsRead(wid: 20, tabGroup: .standalone, reconcileTabs: true, changedSoFar: false)),
               .input(.titleAndTabsRead(wid: 10, tabGroup: .group(titles: ["Documents", "Desktop"], token: nil),
                   reconcileTabs: true, changedSoFar: false))])
        XCTAssertNil(r.state.groups.groupId(of: 20))
        XCTAssertFalse(r.state.windows.first { $0.wid == 20 }.map { r.state.isTabbed($0) } ?? true)
    }
}
