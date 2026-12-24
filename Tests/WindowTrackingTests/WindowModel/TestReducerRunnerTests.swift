import XCTest
@testable import WindowTracking

/// The harness's own checks: a clean replay of a new tab gives no violation, and each hand-broken state trips the
/// invariant built to catch it. What the reducer does is pinned in the `WindowEventReducer...Tests`, and scenarios built
/// from user actions in `TestScenarioSimulatorTests`.
final class TestReducerRunnerTests: XCTestCase {

    /// The creation race, replayed clean: the old active's 1326 lands before the new tab's discovery; the
    /// hold keeps its tile through the gap; the new tab's AX titles claim it atomically; the hold releases
    /// once the claim lands. Every step must satisfy every invariant.
    func testNewTabCreationRaceReplaysWithoutViolations() {
        let old = terminalTab(100, spaceIds: [3], lastFocusOrder: 0)
        let harness = TestReducerRunner(initial: terminalState(windows: [old]))
        harness.run([
            .input(.windowCreated(wid: 101, now: 10.0, inSpaceTransition: false)),
            .input(.spaceMembershipChanged(wid: 100, spaceId: 3, added: false, now: 10.1, inSpaceTransition: false)),
            .track(terminalTab(101, spaceIds: [3])),
            .input(.discoveryLanded(wid: 101, accepted: true, newlyTracked: true, adoptedAsInactiveTab: false,
                                    queriedSpaceIds: [3], isOrderedIn: true, tabTitles: ["~", "~"], tabGroupToken: nil)),
            .input(.holdReleaseCheck(wid: 100, attempt: 0)),
        ])
        XCTAssertEqual(harness.violations, [])
        XCTAssertEqual(harness.state.groups.siblingWids(of: 101)?.sorted(), [100, 101])
        XCTAssertFalse(harness.state.groups.isTabbed(101))
        XCTAssertTrue(harness.state.groups.isTabbed(100))
        // the hold released the moment the claim landed (isTabbed), not at the safety cap
        XCTAssertTrue(harness.state.held.isEmpty)
        XCTAssertEqual(harness.state.window(101)?.lastFocusOrder, 0)
    }

    /// A tabbed member holding a GENUINE Space (not borrowed, not held, no creation in flight) is the
    /// claimed-real-window bug class (a theft); the invariant must flag it.
    func testHarnessFlagsAClaimedOnSpaceWindow() {
        var s = terminalState(windows: [terminalTab(1, spaceIds: [3], lastFocusOrder: 0),
                                terminalTab(2, spaceIds: [3], lastFocusOrder: 1)])
        s.formGroup([1, 2], representative: 1, reason: "test")
        let harness = TestReducerRunner(initial: s)
        XCTAssertTrue(harness.violations.contains { $0.contains("GENUINE Space") && $0.contains("wid-2") },
                      "violations were: \(harness.violations)")
    }

    /// A non-fullscreen group spanning two frames is the cross-frame theft; the invariant
    /// must flag it. (The borrowed marker keeps the on-Space check quiet, isolating the frame check.)
    func testHarnessFlagsAGroupSpanningDistinctFrames() {
        var s = terminalState(windows: [terminalTab(1, spaceIds: [3], lastFocusOrder: 0),
                                terminalTab(2, position: CGPoint(x: 712, y: 130), spaceIds: [3],
                                       spaceIsBorrowed: true, lastFocusOrder: 1)])
        s.formGroup([1, 2], representative: 1, reason: "test")
        let harness = TestReducerRunner(initial: s)
        XCTAssertTrue(harness.violations.contains { $0.contains("distinct frames") },
                      "violations were: \(harness.violations)")
    }

    /// The focused window claimed as a background tab (an ejection) must be flagged.
    func testHarnessFlagsAHiddenFocusedWindow() {
        var s = terminalState(windows: [terminalTab(1, spaceIds: [], lastFocusOrder: 0),
                                terminalTab(2, spaceIds: [3], spaceIsBorrowed: false, lastFocusOrder: 1)])
        s.formGroup([1, 2], representative: 2, reason: "test")
        let harness = TestReducerRunner(initial: s)
        XCTAssertTrue(harness.violations.contains { $0.contains("focused window wid-1 is hidden") },
                      "violations were: \(harness.violations)")
    }

    /// A group whose representative is not the most recently focused presentable member (the tab-switch
    /// churn shape) must be flagged.
    func testHarnessFlagsARepresentativeThatIgnoresFocus() {
        var s = terminalState(windows: [terminalTab(1, spaceIds: [3], lastFocusOrder: 0),
                                terminalTab(2, spaceIds: [], lastFocusOrder: 1)])
        s.formGroup([1, 2], representative: 2, reason: "test")
        let harness = TestReducerRunner(initial: s)
        XCTAssertTrue(harness.violations.contains { $0.contains("focus says #1") },
                      "violations were: \(harness.violations)")
    }

    /// A group whose representative was never tracked shows no tile while a member still holds the screen.
    func testHarnessFlagsAClaimedGroupWithNoTile() {
        var s = terminalState(windows: [terminalTab(2, spaceIds: [3], spaceIsBorrowed: true, lastFocusOrder: 0)], frontmostPid: nil)
        s.formGroup([1, 2], representative: 1, reason: "test")
        let violations = TestReducerRunner(initial: s).violations
        XCTAssertTrue(violations.contains { $0.contains("ZERO tiles") }, "violations were: \(violations)")
    }

    /// A group whose every member is Space-less and unheld is dead remains (Finder keeps destroyed tab
    /// windows): its representative falls to its own phantom verdict and hides.
    func testADeadGroupShowsNoTile() {
        var s = terminalState(windows: [terminalTab(1, spaceIds: [], lastFocusOrder: 0), terminalTab(2, spaceIds: [], lastFocusOrder: 1)],
                      frontmostPid: nil)
        s.formGroup([1, 2], representative: 1, reason: "test")
        XCTAssertTrue(s.isPhantom(s.window(1)!))
    }

    /// A Space-less, ungrouped, unheld window still on screen stands as a stray tile.
    func testHarnessFlagsAShownSpacelessStray() {
        var s = terminalState(windows: [terminalTab(1, spaceIds: [], lastFocusOrder: 0)], frontmostPid: nil)
        s.windows[0].isOrderedIn = true
        let violations = TestReducerRunner(initial: s).violations
        XCTAssertTrue(violations.contains { $0.contains("Space-less ungrouped window wid-1 is not hidden") },
                      "violations were: \(violations)")
    }

    /// A member grouped but left Space-less is not a reconcile fixed point: the next pass lends it the
    /// representative's Space.
    func testHarnessFlagsAStateReconcileWouldStillChange() {
        var s = terminalState(windows: [terminalTab(1, spaceIds: [3], lastFocusOrder: 0), terminalTab(2, spaceIds: [], lastFocusOrder: 1)])
        s.formGroup([1, 2], representative: 1, reason: "test")
        let violations = TestReducerRunner(initial: s).violations
        XCTAssertTrue(violations.contains { $0.contains("NOT at a fixed point") }, "violations were: \(violations)")
    }

    /// A group the OS confirmed (`tabCount > 1`) may differ in height, as a tab bar grows the window, not in width.
    func testHarnessFlagsAConfirmedGroupSpanningDistinctWidths() {
        var s = terminalState(windows: [terminalTab(1, spaceIds: [3], lastFocusOrder: 0),
                                terminalTab(2, size: CGSize(width: 757, height: 543), spaceIds: [3], spaceIsBorrowed: true,
                                       lastFocusOrder: 1)])
        s.windows[0].tabCount = 2
        s.formGroup([1, 2], representative: 1, reason: "test")
        XCTAssertFalse(TestReducerRunner(initial: s).violations.contains { $0.contains("spans distinct") })
        s.windows[1].size = CGSize(width: 800, height: 543)
        let violations = TestReducerRunner(initial: s).violations
        XCTAssertTrue(violations.contains { $0.contains("spans distinct widths") }, "violations were: \(violations)")
    }

    /// The shell stamps an attention commit with the dispatch's own clock, so a replayed commit sets the
    /// runner's clock like every other input that carries its time.
    func testAnAttentionCommitAdvancesTheClockToItsTime() {
        let harness = TestReducerRunner(initial: terminalState(windows: [terminalTab(100, spaceIds: [3])]))
        harness.run([.input(.attentionCommitted(wid: 100, observed: 100, at: 10.0))])
        XCTAssertEqual(harness.state.now, 10.0)
    }

    /// A Space-less, ungrouped, unheld window shown as a tile (an orphaned ex-representative: once its
    /// borrow is cleared it must hide) — the phantom rule must hide it; a held one is exempt.
    func testHarnessSpacelessStrayIsHiddenAndHeldIsExempt() {
        let stray = terminalTab(1, spaceIds: [], lastFocusOrder: 0)
        var s = terminalState(windows: [stray, terminalTab(2, spaceIds: [3], lastFocusOrder: 1)], frontmostPid: nil)
        // Space-less + ungrouped ⇒ phantom ⇒ hidden: no violation
        XCTAssertTrue(s.isPhantom(s.window(1)!))
        XCTAssertEqual(TestReducerRunner(initial: s).violations, [])
        // held ⇒ exempt from phantom ⇒ shown, still no violation (the hold is the sanctioned exemption)
        s.held = [1]
        XCTAssertFalse(s.isPhantom(s.window(1)!))
        XCTAssertEqual(TestReducerRunner(initial: s).violations, [])
    }
}
