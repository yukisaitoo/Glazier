import XCTest
@testable import WindowTracking

final class BruteForceWindowMatchTests: XCTestCase {

    private static let targetWid: CGWindowID = 42637 // a captured Finder window
    private static let otherWid: CGWindowID = 99999

    // MARK: - isTargetWindowRoot

    func testOnlyTheWindowElementOfTheWantedWidIsTheRoot() {
        func isRoot(_ wid: CGWindowID?, _ role: String?) -> Bool {
            BruteForceWindowMatch.isTargetWindowRoot(candidateWid: wid, candidateRole: role, targetWid: Self.targetWid)
        }
        XCTAssertTrue(isRoot(Self.targetWid, kAXWindowRole))
        // Read in Finder, Telegram and Slack, in that order.
        for role in [kAXOutlineRole, kAXMenuButtonRole, kAXGroupRole, nil] {
            XCTAssertFalse(isRoot(Self.targetWid, role), role ?? "no role")
        }
        XCTAssertFalse(isRoot(Self.otherWid, kAXWindowRole))
        XCTAssertFalse(isRoot(nil, kAXWindowRole))
    }

    // MARK: - isPlausibleInactiveTab

    /// Two Finder windows captured on 2026-08-01, 520 pt apart, every tab titled "lwouis".
    private static let requester = CGRect(x: 80, y: 80, width: 1000, height: 440)
    private static let otherWindow = CGRect(x: 80, y: 600, width: 1000, height: 440)

    /// The candidate's own wid, distinct from `otherWid` — the gate must never reject it against itself.
    private static let candidateWid: CGWindowID = 12345

    /// Apps stack their windows at one origin, so another window can sit where the requester does. The size of a tab
    /// may differ from its parent's: the tab bar resizes them apart.
    func testATabAtTheRequestersOriginIsItsOwnWhateverElseSitsThere() {
        for height: CGFloat in [440, 412] {
            let candidate = CGRect(origin: Self.requester.origin, size: CGSize(width: 1000, height: height))
            XCTAssertTrue(BruteForceWindowMatch.isPlausibleInactiveTab(
                candidateWid: Self.candidateWid, candidate: candidate, requester: Self.requester,
                otherWindowsOfApp: [(Self.otherWid, Self.requester)]), "height \(height)")
        }
    }

    /// A candidate exactly on another window of the app is that window's tab. Adopted here, it would hide this
    /// window's real tabs once the user switches to it.
    func testRejectsATabParkedOnAnotherWindowOfTheSameApp() {
        XCTAssertFalse(BruteForceWindowMatch.isPlausibleInactiveTab(
            candidateWid: Self.candidateWid, candidate: Self.otherWindow, requester: Self.requester,
            otherWindowsOfApp: [(Self.otherWid, Self.otherWindow)]))
    }

    /// A candidate's own stale surface row never counts as another window (see `isPlausibleInactiveTab`).
    func testAdoptsATabWhoseOwnStaleSurfaceRowIsStillListed() {
        let absorbed = CGRect(x: 913, y: 248, width: 757, height: 543)
        XCTAssertTrue(BruteForceWindowMatch.isPlausibleInactiveTab(
            candidateWid: Self.candidateWid, candidate: absorbed, requester: Self.requester,
            otherWindowsOfApp: [(Self.candidateWid, absorbed), (Self.otherWid, Self.otherWindow)]))
    }

    /// Nothing known about the requester's frame (no surface row yet): the gate adopts, even a candidate parked
    /// on another window. This is a known gap, not a goal: see docs/window-tracking/tabs.md "Finding background tabs".
    func testAdoptsWhenTheRequestersFrameIsUnknown() {
        XCTAssertTrue(BruteForceWindowMatch.isPlausibleInactiveTab(
            candidateWid: Self.candidateWid, candidate: Self.otherWindow, requester: nil,
            otherWindowsOfApp: [(Self.otherWid, Self.otherWindow)]))
    }

    // MARK: - windowIdTabCount and inactiveTabsByWindowId

    // A 3-tab stock Terminal window measured on macOS 27: the visible tab, its two background tabs, Terminal's
    // 1680×30 strips and a small stray window, all ordered out and Space-less like the tabs.
    private static let terminalPid: pid_t = 29071
    private static let visibleTab = row(51055, visible: true, mask: 1)
    private static let backgroundTabs = [row(51620), row(49594)]
    private static let strips = [row(48338, size: CGSize(width: 1680, height: 30)), row(48330, size: CGSize(width: 1680, height: 30))]
    private static let stray = row(7743, at: CGPoint(x: 708, y: 407), size: CGSize(width: 260, height: 234))

    private static func row(_ wid: CGWindowID, pid: pid_t = terminalPid, visible: Bool = false, mask: UInt64 = 0,
                            tags: UInt64 = 0, parent: CGWindowID = 0, at origin: CGPoint = .zero,
                            size: CGSize = CGSize(width: 1676, height: 1049)) -> WsRawWindow {
        WsRawWindow(wid: wid, pid: pid, attributes: visible ? WsWindowState.visibleAttribute : 0, level: 0,
                    spaceTypeMask: mask, title: "", parentWid: parent, bounds: CGRect(origin: origin, size: size), tags: tags)
    }

    private func tabs(_ rows: [WsRawWindow], requester: WsRawWindow = visibleTab, tracked: Set<CGWindowID> = [51055],
                      tabCount: Int = 3) -> [CGWindowID] {
        BruteForceWindowMatch.inactiveTabsByWindowId(requester: requester, appWindows: [requester] + rows,
                                                     tracked: tracked, tabCount: tabCount)
    }

    func testTitlesFailWhenTheActivesOwnTitleIsMissingFromItsTabBar() {
        let terminalTabTitles = ["alt-tab-macos — ✳ Disabling default Claude Code commands — claude",
                                 "alt-tab-macos — ◐ Exceptions hide windows options — caffeinate ◂ claude", "alt-tab-macos — -zsh"]
        XCTAssertEqual(BruteForceWindowMatch.windowIdTabCount(
            activeTitle: "alt-tab-macos — ◐ Exceptions hide windows options", axTitles: terminalTabTitles), 3)
    }

    func testTitlesWorkWhenTheActivesOwnTitleIsInItsTabBar() {
        XCTAssertNil(BruteForceWindowMatch.windowIdTabCount(activeTitle: "japanese", axTitles: ["japanese", "code", "Documents"]))
    }

    func testOneTitleIsNoTabGroup() {
        XCTAssertNil(BruteForceWindowMatch.windowIdTabCount(activeTitle: "x", axTitles: ["y"]))
    }

    /// A window's title is briefly empty while it is created, which says nothing about how the app titles tabs.
    func testAnEmptyActiveTitleIsNoSignTitlesFail() {
        XCTAssertNil(BruteForceWindowMatch.windowIdTabCount(activeTitle: "", axTitles: ["a", "b"]))
    }

    func testAdoptsTheBackgroundTabsAndNothingElseOfTheMeasuredTerminal() {
        XCTAssertEqual(tabs(Self.backgroundTabs + Self.strips + [Self.stray]), [51620, 49594])
    }

    /// On a screen-wide maximized window the strips share its width too; their height still sets them apart.
    func testAScreenWideStripIsNoTabOfAScreenWideWindow() {
        let wide = CGSize(width: 1680, height: 1049)
        XCTAssertEqual(tabs([Self.row(51620, size: wide), Self.row(48338, size: CGSize(width: 1680, height: 30))],
                            requester: Self.row(51055, visible: true, mask: 1, size: wide), tabCount: 2), [51620])
    }

    func testAdoptsATabWhoseHeightDriftedByTheTabBar() {
        XCTAssertEqual(tabs([Self.row(51620, size: CGSize(width: 1676, height: 1021))], tabCount: 2), [51620])
    }

    /// A tab selected earlier is tracked: it still fills a slot of the tab bar, and only the other is adopted.
    func testATrackedBackgroundTabCountsAgainstTheTabBarButIsNotReturned() {
        XCTAssertEqual(tabs(Self.backgroundTabs, tracked: [51055, 51620]), [49594])
    }

    /// More tab-shaped windows than the tab bar's other tabs: one is not this window's, and which is undecidable.
    func testRefusesEveryCandidateWhenMoreLookLikeTabsThanTheTabBarHolds() {
        XCTAssertEqual(tabs(Self.backgroundTabs + [Self.row(60001)]), [])
    }

    /// Fewer: one of this window's tabs sits elsewhere (a merged window's tabs stay on their cascade), so the one
    /// at its frame may be another window's tab with that frozen frame.
    func testRefusesEveryCandidateWhenFewerLookLikeTabsThanTheTabBarHolds() {
        XCTAssertEqual(tabs([Self.row(60001)]), [])
    }

    /// A same-frame window on another Space, ordered out but holding that Space: the Space-less windows at the
    /// frame may be its tabs, even when their count fits.
    func testRefusesWhenAnotherWindowAtTheFrameHoldsASpace() {
        XCTAssertEqual(tabs(Self.backgroundTabs + [Self.row(60002, mask: 1)]), [])
    }

    /// A Terminal window on another Space, measured at another position, says nothing about this frame.
    func testAWindowWithASpaceElsewhereChangesNothing() {
        let otherSpace = Self.row(16750, mask: 1, at: CGPoint(x: 931, y: 173), size: CGSize(width: 667, height: 628))
        XCTAssertEqual(tabs(Self.backgroundTabs + [otherSpace]), [51620, 49594])
    }

    func testAMinimizedWindowIsNoTabEvenWithoutASpace() {
        XCTAssertEqual(tabs(Self.backgroundTabs + [Self.row(70001, tags: WsWindowState.minimizedTag)]), [51620, 49594])
    }

    func testASheetIsNoTab() {
        XCTAssertEqual(tabs(Self.backgroundTabs + [Self.row(70002, parent: 51055)]), [51620, 49594])
    }

    func testAnotherAppsWindowIsNoTab() {
        XCTAssertEqual(tabs(Self.backgroundTabs + [Self.row(70003, pid: 1275)]), [51620, 49594])
    }

    /// Hiding the app orders the visible tab out too, so nothing it sits on can be told apart.
    func testNothingIsAdoptedForARequesterThatIsNotOnScreen() {
        XCTAssertEqual(tabs(Self.backgroundTabs, requester: Self.row(51055, mask: 1)), [])
    }

    /// A fullscreen window's background tabs keep their old windowed frame, so position says nothing there.
    func testNothingIsAdoptedForAFullscreenRequester() {
        XCTAssertEqual(tabs(Self.backgroundTabs, requester: Self.row(51055, visible: true, mask: WsWindowState.fullscreenSpaceMask)), [])
    }

    /// The title search judges one candidate at a time, so its state is all that tells a tab from a window that shares
    /// its title and is off screen for another reason.
    func testAWindowInTheDockOrOnAnotherSpaceIsNotInTheStateOfATab() {
        XCTAssertTrue(BruteForceWindowMatch.isInTheStateOfAnInactiveTab(Self.row(1)))
        XCTAssertFalse(BruteForceWindowMatch.isInTheStateOfAnInactiveTab(Self.row(1, mask: 1)))
        XCTAssertFalse(BruteForceWindowMatch.isInTheStateOfAnInactiveTab(Self.row(1, visible: true, mask: 1)))
        XCTAssertFalse(BruteForceWindowMatch.isInTheStateOfAnInactiveTab(Self.row(1, tags: WsWindowState.minimizedTag)))
    }
}
