import XCTest
@testable import WindowTracking

/// Model-based tests: each test is a named `TestScenario` (a sequence of `TestUserAction`s) that the
/// `TestScenarioSimulator` drives through the reducer — and FUZZES over event orderings, so one written
/// scenario exercises many async-read interleavings (the races where the churn lives). Asserts the
/// correctness property no raw-state test can: **N real windows ⇒ N tiles**. A test IS its action sequence;
/// the variation is the interleaving. The exceptions are the generator section (the seeded sweep plus checks on
/// the generator's own output and reachability rules) and the simulator-mechanics checks at the end.
final class TestScenarioSimulatorTests: XCTestCase {

    /// Run `scenario` under every combination of the fuzz axes (`TestScenarioSimulator.fuzzFailure`) and
    /// fail with the first combination + diagnosis that breaks.
    private func assertCorrect(_ scenario: TestScenario, _ os: TestOsBehaviour = TestOsBehaviour(),
                               requireCompleteGroups: Bool = false, file: StaticString = #filePath, line: UInt = #line) {
        if let (ordering, handover, late, failures) = TestScenarioSimulator.fuzzFailure(
                scenario, os, requireCompleteGroups: requireCompleteGroups) {
            XCTFail("scenario [\(scenario.map { "\($0)" }.joined(separator: ", "))]\n"
                + "  broke under ordering .\(ordering), handover .\(handover), lateRead .\(late):\n  "
                + failures.joined(separator: "\n  "), file: file, line: line)
        }
    }

    // MARK: - core detection (steady states)

    func testStandaloneWindowsEachShowOneTile() {
        assertCorrect([.newWindow(pid: 1), .newWindow(pid: 1), .newWindow(pid: 2), .show])
    }

    func testWindowedTabbedWindowShowsOneTile() {
        assertCorrect([.newWindow(pid: 1), .openTab(window: 0), .openTab(window: 0), .show])
    }

    func testFullscreenTabbedWindowShowsOneTile() {
        assertCorrect([.newWindow(pid: 1), .openTab(window: 0), .openTab(window: 0),
                       .enterFullscreen(window: 0), .show])
    }

    // MARK: - the churn class (many switches)

    func testManyWindowedTabSwitchesStayOneTile() {
        var s: TestScenario = [.newWindow(pid: 1), .openTab(window: 0), .openTab(window: 0), .show]
        for i in 0..<8 { s += [.switchTab(window: 0, tab: i % 3), .show] }
        assertCorrect(s)
    }

    func testManyFullscreenTabSwitchesStayOneTile() {
        var s: TestScenario = [.newWindow(pid: 1), .openTab(window: 0), .openTab(window: 0),
                               .enterFullscreen(window: 0), .show]
        for i in 0..<8 { s += [.switchTab(window: 0, tab: i % 3), .show] }
        assertCorrect(s)
    }

    func testFullscreenTabbedWindowCoexistsWithWindowedWindows() {
        assertCorrect([.newWindow(pid: 1), .openTab(window: 0),
                       .newWindow(pid: 1), .openTab(window: 1),
                       .enterFullscreen(window: 0), .show,
                       .switchTab(window: 0, tab: 0), .show])
    }

    // MARK: - pinned races (each fuzzed over all orderings)

    /// A superseded incoming tab never becomes the representative: switching TO a tab arms its focus
    /// promotion (untracked visible-Space join), and opening another tab supersedes it before discovery.
    /// The switch has to mint a window: a reused one is tracked by then. Two rules keep it back, and either is enough
    /// here: a promotion counts from when it was earned, and `pendingFocusPromotion` is drained when an untracked wid
    /// backgrounds. The drain is pinned by `testASecondTabBackgroundedBeforeDiscoveryIsNotHeldBesideTheFirst`.
    func testSupersededIncomingTabDoesNotBecomeRepresentative() {
        assertCorrect([.newWindow(pid: 1), .openTab(window: 0), .switchTab(window: 0, tab: 0),
                       .openTab(window: 0), .show], .init(reusesTabWindows: false))
    }

    /// A fullscreen tab handover is valid in either notification order. When the outgoing representative
    /// leaves first, its held group waits for the exact untracked wid that joins the same Space.
    func testFullscreenNewTabInheritsItsGroupWhenLeaveArrivesFirst() {
        assertCorrect([.newWindow(pid: 1), .openTab(window: 0), .openTab(window: 0),
                       .enterFullscreen(window: 0), .switchTab(window: 0, tab: 1),
                       .openTab(window: 0), .show], .init(duplicateTitles: true))
    }

    /// Two SEPARATE fullscreen windows of one app never merge while the second enters fullscreen (transiently
    /// two-Spaced, which feeds the single-Space fullscreen fold): the fold only folds Space-less members or
    /// members settled on the cluster's single settled Space (`TabGroupResolver.resolveGroup`).
    func testTwoSeparateFullscreenWindowsDoNotMergeDuringTransition() {
        assertCorrect([.newWindow(pid: 1), .newWindow(pid: 2), .enterFullscreen(window: 0),
                       .newWindow(pid: 1), .enterFullscreen(window: 2), .show])
    }

    /// A window with tabs never takes a fullscreen window for one of them. Going to the fullscreen window's Space leaves
    /// it on no Space for a moment, which is how a background tab looks, and Finder's equal titles fit it to a title
    /// whose tab is not found yet. The end of a Space change lands after the next action's reads, so the read of the tab
    /// bar falls into the gap.
    func testWindowedGroupNeverAnnexesAFullscreenWindowDuringASpaceSwitch() {
        assertCorrect([.show, .switchToSpace(window: 0), .show, .show],
                      .init(duplicateTitles: true, preexisting: [.init(pid: 1, isFullscreen: true), .init(pid: 1, tabs: 3)]))
    }

    /// A minted-wid tab switch never drops the tile. When the tab's window no longer exists, Finder mints a
    /// fresh wid with no create event — the incoming tab announces itself only by joining the visible Space
    /// UNTRACKED — and in the gap before its discovery the group is invisible to the show's authoritative
    /// Space re-query: its minted active isn't tracked, its background tabs are on no Space, its ex-rep just
    /// genuinely left. The re-query would wipe every borrowed Space and the group would lose its screen claim
    /// (live, the tile disappeared for ~800ms). So the untracked visible-Space join is the replacement signal,
    /// and the outgoing rep is HELD through the gap (`shouldHoldVisibleThroughDiscovery`'s
    /// `hadRecentUntrackedSpaceJoin`).
    ///
    /// Two details are load-bearing, both learned from a live capture. The second app's window keeps the
    /// re-query's map non-empty, so the read is authoritative rather than a no-op. And the MRU sort puts the
    /// outgoing representative AHEAD of its background tabs: `applyWindowSpaces` backfills a Space-less window
    /// from its active sibling, so a member walked before the rep would still find a live Space and rescue the
    /// group — only a rep wiped FIRST makes every member inherit its emptiness.
    func testMintedTabSwitchDoesNotDropTheTileWhileDiscoveryIsInFlight() {
        assertCorrect([.newWindow(pid: 1), .openTab(window: 0), .openTab(window: 0),
                       .newWindow(pid: 2), .show,
                       .switchTab(window: 0, tab: 0), .show],
                      .init(reusesTabWindows: false))
    }

    /// No fullscreen MEGA-MERGE. Fullscreening a tabbed window resizes only its active tab; the background
    /// tabs stay frozen at the old windowed frame, and reconcile stamps the active's fullscreen flag onto them
    /// so they aren't mistaken for stray windows. A second window's AXTabGroup read can claim those frozen
    /// tabs by title (Finder's duplicate titles), and if they wore the fullscreen flag, `positionsCompatible`'s
    /// fullscreen waiver would drop the frame check and form a group ACROSS three frames, hiding real windows
    /// behind one tile. The mirrored flag is MASKED at the kernel boundary (`TrackedWindowState.tabWindow`),
    /// so grouping sees a frozen tab for what it is — a non-fullscreen window at its own frame — and both
    /// frame protections still apply.
    func testFullscreenMirroredTabsAreNeverClaimedAcrossFrames() {
        assertCorrect([.newWindow(pid: 1), .openTab(window: 0),
                       .newWindow(pid: 1), .openTab(window: 1), .show,
                       .enterFullscreen(window: 0), .show],
                      .init(duplicateTitles: true))
    }

    /// No tab-switch CHURN. When the tab's own window is reused, the switch arrives as a Space-join from an
    /// ALREADY-GROUPED wid — and it is nothing more than a representative move: membership doesn't change.
    /// Treating the join as "this window left its group" would dissolve the group and re-form it ~800ms later
    /// when a queued AX titles read lands, so the open switcher would oscillate through several layouts per
    /// switch. It is one atomic `setGroupRepresentative` (`WindowEventReducer`), with the drag-out verdict
    /// deciding asynchronously whether the tab really left. Two same-app groups at different frames, as in
    /// the live capture, so a churning group can also bleed into its neighbour.
    func testReusedTabSwitchIsOneAtomicRepresentativeSwap() {
        assertCorrect([.newWindow(pid: 1), .openTab(window: 0), .openTab(window: 0),
                       .newWindow(pid: 1), .openTab(window: 1), .show,
                       .switchTab(window: 0, tab: 0), .show,
                       .switchTab(window: 0, tab: 1), .show,
                       .switchTab(window: 1, tab: 0), .show],
                      .init(duplicateTitles: true))
    }

    /// A second fullscreen window never swallows the first's whole group (live capture: 14 members across two
    /// real windows). Every fullscreen window is screen-sized, so they all land in ONE size cluster; the
    /// newcomer's wid is transiently on both its old and new Space (UNSETTLED, so it contributes no Space
    /// evidence), and geometry could read the first window's Space-less background tabs as ITS tabs. The
    /// membership union would drag in the rest of that group — including its genuine on-Space active —
    /// leaving one tile standing for two real windows. Accumulated stale wids from earlier tab switches make
    /// the cluster large, which is why the live group had fourteen members.
    ///
    /// Two rules, both restating "silence is not a verdict" (`TabGroupResolver`): an UNSETTLED visible folds
    /// nothing (folding is a claim about the visible's Space, and it hasn't got one yet), and a candidate
    /// whose group holds a member genuinely SETTLED on a Space the visible is not on is never claimed —
    /// two fullscreen Spaces mean two windows.
    func testSecondFullscreenWindowNeverSwallowsTheFirstsGroup() {
        var s: TestScenario = [.newWindow(pid: 1), .openTab(window: 0), .openTab(window: 0),
                               .enterFullscreen(window: 0), .show]
        for i in 0..<4 { s += [.switchTab(window: 0, tab: i % 3), .show] }   // accumulate stale wids
        s += [.newWindow(pid: 1), .enterFullscreen(window: 1), .show]
        assertCorrect(s, .init(duplicateTitles: true, reusesTabWindows: false))
    }

    /// Pressing ⌘T inside one fullscreen window backgrounds its active tab, which goes Space-less for a beat.
    /// Every fullscreen window is screen-sized, so a SECOND fullscreen window sits in the same size cluster
    /// and — holding its own Space — is picked as the cluster's visible, adopting the first window's outgoing
    /// tab. `inferTabGroupsByGeometry`'s membership union can then bridge in the rest, which is the shape of
    /// the 14-member group seen live.
    ///
    /// Separated by `lastLeftSpaceId` (docs/window-tracking/tabs.md "Telling windows apart that look the same").
    /// Disabling the `settledOnAnotherWindowsSpace` clause also fails
    /// `testNewFullscreenTabInheritsTheTileFromTheTabItReplaced`.
    func testFullscreenTabBackgroundingIsNotStolenByAnotherFullscreenWindow() {
        assertCorrect([.newWindow(pid: 1), .newWindow(pid: 1), .enterFullscreen(window: 0),
                       .enterFullscreen(window: 1), .openTab(window: 1), .show],
                      .init(duplicateTitles: true, reusesTabWindows: false))
    }

    /// Opening a tab inside one of TWO fullscreen windows of an app never flashes the app ICON on the tile
    /// ("screenshot → app icon → screenshot"). It leaves the outgoing tab Space-less; `geometryGroups`
    /// partitions a multi-Space fullscreen cluster by Space, and without knowing which window a Space-less
    /// member backgrounded from it would drop it: the incoming tab would form no group, inherit no thumbnail
    /// from the tab it replaced, and draw the app icon until its own capture lands. `lastLeftSpaceId` supplies
    /// the attribution the partition needs.
    func testNewFullscreenTabInheritsTheTileFromTheTabItReplaced() {
        assertCorrect([.newWindow(pid: 1), .enterFullscreen(window: 0),
                       .newWindow(pid: 2), .newWindow(pid: 1), .show,
                       .enterFullscreen(window: 2), .openTab(window: 2), .show],
                      .init(duplicateTitles: true, reusesTabWindows: false))
    }

    /// A MINTED tab switch keeps the window's group. When Finder mints a fresh wid for the
    /// incoming tab instead of reusing its window, nothing links it to the tabs it joins: fullscreen exposes
    /// no AXTabGroup, and its frozen siblings sit at the PRE-fullscreen size, so they aren't even in the same
    /// geometry cluster. Without a link the window would show two tiles — the new active, and the orphaned old
    /// group.
    ///
    /// The link is causal, not geometric: an untracked wid joins the visible Space and the representative
    /// leaves it a beat later. That pair is what arms the hold, and the minted wid also INHERITS the group,
    /// exactly as a reused wid does via `setGroupRepresentative`. The drag-out verdict remains the escape
    /// hatch if the frames later say the tab was torn out.
    func testMintedTabSwitchInheritsTheGroupItTookOver() {
        assertCorrect([.newWindow(pid: 1), .openTab(window: 0), .switchTab(window: 0, tab: 0),
                       .enterFullscreen(window: 0), .show],
                      .init(reusesTabWindows: false))
    }

    /// A REUSED tab switch never flashes the app ICON on the tile (a live report of a flicker when focusing a
    /// fullscreen window and summoning the switcher). A reused wid becomes the group's representative
    /// immediately via the atomic swap on its Space-join, which does not always reach `reconcile`, so the swap
    /// itself hands it the outgoing tab's pixels: until its own capture lands, the switcher would draw the app
    /// icon in place of the picture.
    func testReusedTabSwitchInheritsTheOutgoingTabsPixels() {
        assertCorrect([.newWindow(pid: 1), .openTab(window: 0), .enterFullscreen(window: 0),
                       .newWindow(pid: 2), .show, .switchToSpace(window: 0),
                       .switchTab(window: 0, tab: 0), .show])
    }

    /// A minted tab switch whose incoming wid is SUPERSEDED before its discovery lands.
    /// The superseded wid carried the group's membership (`pendingGroupInheritance`, armed when it displaced
    /// the outgoing tab), and draining it on supersede would orphan the whole pre-fullscreen generation as its
    /// own group: one real window, two groups, so the orphan's representative would stand as a permanent
    /// SECOND TILE. It is HELD, which exempts it from the phantom rule, so only the 20s safety cap would end it.
    func testSupersededMintedTabHandsItsGroupToTheWidThatSupersededIt() {
        assertCorrect([.newWindow(pid: 1), .openTab(window: 0), .switchTab(window: 0, tab: 0),
                       .enterFullscreen(window: 0), .switchTab(window: 0, tab: 1), .show],
                      .init(reusesTabWindows: false))
    }

    /// The same supersede, reached by OPENING a tab rather than switching (duplicate titles). Here the
    /// orphaned generation still holds a LIVE background tab, so the second tile is a real tab of the window
    /// shown twice rather than a corpse.
    func testSupersededMintedTabDoesNotStrandALiveBackgroundTabInAnOrphanGroup() {
        assertCorrect([.newWindow(pid: 1), .openTab(window: 0), .switchTab(window: 0, tab: 0),
                       .enterFullscreen(window: 0), .openTab(window: 0), .show],
                      .init(duplicateTitles: true, reusesTabWindows: false))
    }

    /// The SAME membership drain, reached without any supersede at all. Leaving a fullscreen window and
    /// coming back makes its still-undiscovered active tab drop its Space for the length of the animation, and
    /// draining its pending membership there would strand the rest of the window as an orphan group — one
    /// window, two tiles. Nothing replaced the tab, so its membership must simply stay with it until it is
    /// discovered.
    func testActiveTabKeepsItsPendingGroupAcrossASpaceTransition() {
        assertCorrect([.newWindow(pid: 1), .openTab(window: 0), .switchTab(window: 0, tab: 0),
                       .enterFullscreen(window: 0), .newWindow(pid: 1), .switchToSpace(window: 0), .show],
                      .init(reusesTabWindows: false))
    }

    /// A minted tab superseded by a NEW TAB before its discovery, then adopted as a background tab, joins its
    /// window's group. It cannot be claimed by title: its predecessor's retired wid carries the same title and
    /// is already a member, so the AX read finds every title accounted for. Only `requireCompleteGroups` sees
    /// the miss, because an ungrouped background tab is hidden like any window on no Space.
    func testSupersededMintJoinsItsGroupWhenAdoptedAfterANewTab() {
        assertCorrect([.newWindow(pid: 1), .openTab(window: 0), .switchTab(window: 0, tab: 0), .openTab(window: 0),
                       .minimize(window: 0), .show],
                      .init(reusesTabWindows: false, tabBarResizesWindow: true), requireCompleteGroups: true)
    }

    /// The same, superseded by a second minted SWITCH, with composed titles so no title names any tab.
    func testSupersededMintJoinsItsGroupWhenAdoptedAfterAnotherMintedSwitch() {
        assertCorrect([.newWindow(pid: 1), .openTab(window: 0), .openTab(window: 0), .switchTab(window: 0, tab: 1),
                       .switchTab(window: 0, tab: 0), .minimize(window: 0), .show, .show],
                      .init(reusesTabWindows: false, tabBarResizesWindow: true, composedWindowTitles: true),
                      requireCompleteGroups: true)
    }

    // MARK: - cold start (Glazier launched into a desktop that already existed)

    /// Every other scenario in this file starts from nothing and watches every window from birth. That is the
    /// one condition under which a history-based detector cannot fail, because history covers everything —
    /// and it is not the condition Glazier actually launches in. These seed a world with `preexisting` and
    /// emit no event for it: the first `show` is the launch discovery, and the only facts available are the
    /// ones readable NOW (the AXTabGroup, the frames).
    ///
    /// All but the accepted-gap test below assert `requireCompleteGroups`, because the tile count is blind
    /// here (`TestScenarioSimulator.groundTruthFailures`). The standalone-windows test has no tabs, so there
    /// the flag checks nothing.
    func testPreexistingStandaloneWindowsEachShowOneTile() {
        assertCorrect([.show, .show], .init(preexisting: [.init(pid: 1), .init(pid: 1), .init(pid: 2)]),
                      requireCompleteGroups: true)
    }

    func testPreexistingTabbedWindowIsGroupedAtLaunch() {
        assertCorrect([.show, .show], .init(preexisting: [.init(pid: 1, tabs: 3)]), requireCompleteGroups: true)
    }

    /// Finder names every tab after its folder, so a pre-existing group's titles collide — the claim the
    /// launch-time AXTabGroup read has to make with nothing else to go on.
    func testPreexistingTabbedWindowWithDuplicateTitlesIsGroupedAtLaunch() {
        assertCorrect([.show, .show], .init(duplicateTitles: true, preexisting: [.init(pid: 1, tabs: 4)]),
                      requireCompleteGroups: true)
    }

    /// Two tabbed windows of ONE app, all tabs sharing a title: the pair that has to stay apart with no
    /// history to separate them. They differ only by frame (macOS cascades windows), which is exactly the
    /// fact a cold start still has.
    func testPreexistingSameAppTabbedWindowsStayApartAtLaunch() {
        assertCorrect([.show, .show], .init(duplicateTitles: true, preexisting: [.init(pid: 1, tabs: 3), .init(pid: 1, tabs: 2)]),
                      requireCompleteGroups: true)
    }

    /// A window already fullscreen at launch exposes no tab titles, by design (`AXUIElement.tabGroupObservation`),
    /// and the scan for background tabs starts from titles, so nothing finds its background tabs. **ACCEPTED**: the
    /// window still shows its one tile. Why the gap stays, and what closing it would take:
    /// docs/window-tracking/simulator.md "What it does not cover".
    func testTabsOfAWindowFullscreenAtLaunchStayUnknownAndItShowsOneTile() {
        for frozen in [false, true] {
            let windows: [TestOsBehaviour.PreexistingWindow] = [
                .init(pid: 1, tabs: 3, isFullscreen: true, tabsFrozenAtWindowedFrame: frozen), .init(pid: 2)]
            assertCorrect([.show, .show], .init(preexisting: windows))
            let sim = TestScenarioSimulator(.init(preexisting: windows))
            sim.run([.show, .show])
            XCTAssertEqual(sim.runner.state.windows.compactMap(\.wid).sorted(), [1002, 1003])
        }
    }

    /// A visit makes such a tab known, and it joins its window's group.
    func testATabOfAWindowFullscreenAtLaunchJoinsItsGroupWhenVisited() {
        for frozen in [false, true] {
            assertCorrect([.show, .switchToSpace(window: 0), .show, .switchTab(window: 0, tab: 0), .show,
                           .switchTab(window: 0, tab: 1), .show],
                          .init(preexisting: [.init(pid: 1, tabs: 3, isFullscreen: true, tabsFrozenAtWindowedFrame: frozen), .init(pid: 2)]),
                          requireCompleteGroups: true)
        }
    }

    /// Opening the FIRST tab in a standalone window must leave one Terminal tile. The tab bar grows the
    /// window, so the incoming tab reads 1017x610 while the outgoing keeps 1017x565 — same app, same position,
    /// same width, different height — and every clustering rule keys on size, so the pair never meets in one
    /// cluster and geometry cannot group them; the stale tab gets no resize event until the user switches
    /// back to it. See `TestInteractionModel.tabBarResizesWindow`.
    func testFirstTabInAStandaloneWindowIsOneTileDespiteTheTabBarResize() {
        assertCorrect([.newWindow(pid: 1), .openTab(window: 0), .show],
                      .init(tabBarResizesWindow: true, composedWindowTitles: true))
    }

    /// The same shape with titles that DO match: the title path names the sibling and the group forms
    /// despite the frames disagreeing. Isolates which of the two facts the fix has to handle, and pins that
    /// the tab-bar resize alone is survivable.
    func testFirstTabIsOneTileWhenTitlesStillMatch() {
        assertCorrect([.newWindow(pid: 1), .openTab(window: 0), .show], .init(tabBarResizesWindow: true))
    }

    // MARK: - two windows of one app at one frame

    /// How the titles of tabs and windows relate decides which rule finds a tab, so each shape runs under all three.
    private static let titleKinds = [TestOsBehaviour(stacksWindows: true), TestOsBehaviour(duplicateTitles: true, stacksWindows: true),
                                     TestOsBehaviour(composedWindowTitles: true, stacksWindows: true)]

    func testAWindowAtTheSameFrameStaysOutOfTheGroup() {
        for os in Self.titleKinds {
            assertCorrect([.newWindow(pid: 1), .newWindow(pid: 1), .openTab(window: 0), .show,
                           .switchTab(window: 0, tab: 0), .show, .switchTab(window: 0, tab: 1), .show], os, requireCompleteGroups: true)
        }
    }

    /// Two windows filling the screen, one on each desktop: nothing in a frame says whose tab a tab is.
    func testSameFrameWindowsOnTwoDesktopsKeepTheirOwnTabs() {
        for os in Self.titleKinds {
            assertCorrect([.newWindow(pid: 1), .openTab(window: 0), .show, .switchDesktop, .newWindow(pid: 1), .openTab(window: 1), .show,
                           .switchTab(window: 1, tab: 0), .show, .switchToSpace(window: 0), .switchTab(window: 0, tab: 0), .show],
                          os, requireCompleteGroups: true)
        }
    }

    /// The same two at launch. With equal titles as well, the tabs belong to nobody until each is selected, so only the
    /// tiles can be asked about.
    func testPreexistingSameFrameWindowsOnTwoDesktopsKeepTheirOwnTabs() {
        for var os in Self.titleKinds {
            os.preexisting = [.init(pid: 1, tabs: 3), .init(pid: 1, tabs: 3, desktop: 1)]
            assertCorrect([.show, .show], os, requireCompleteGroups: !os.duplicateTitles)
            guard !os.duplicateTitles else { continue }
            assertCorrect([.show, .show, .switchTab(window: 0, tab: 0), .show, .switchDesktop, .switchTab(window: 1, tab: 0), .show],
                          os, requireCompleteGroups: true)
        }
    }

    /// The old tab leaves its Space before anyone knows which tab took its place, and looks just like a tab of the
    /// window beside it.
    func testANewTabBesideAWindowAtTheSameFrameHidesNeither() {
        for os in Self.titleKinds {
            assertCorrect([.newWindow(pid: 1), .openTab(window: 0), .newWindow(pid: 1), .openTab(window: 1), .show], os)
            assertCorrect([.newWindow(pid: 1), .openTab(window: 0), .newWindow(pid: 1), .openTab(window: 1), .openTab(window: 0), .show], os)
        }
    }

    /// The tab bar of the other window is read late, and its titles name the tab that is just being replaced.
    func testALateTabReadLeavesTheTabBeingReplacedToItsOwnWindow() {
        assertCorrect([.show, .switchTab(window: 1, tab: 0), .show],
                      .init(duplicateTitles: true, reusesTabWindows: false, stacksWindows: true,
                            preexisting: [.init(pid: 2, tabs: 2, desktop: 1), .init(pid: 2, tabs: 2)]))
    }

    // MARK: - known faults (docs/window-tracking/simulator.md "Known faults")

    /// States the right behaviour of a rule that is wrong today. It fails once the rule is right: then drop the wrapping.
    private func assertKnownFault(_ whatGoesWrong: String, _ scenario: TestScenario, _ os: TestOsBehaviour,
                                  requireCompleteGroups: Bool = false, file: StaticString = #filePath, line: UInt = #line) {
        let options = XCTExpectedFailure.Options()
        options.issueMatcher = { $0.compactDescription.contains(whatGoesWrong) }
        XCTExpectFailure(whatGoesWrong, options: options) {
            assertCorrect(scenario, os, requireCompleteGroups: requireCompleteGroups, file: file, line: line)
        }
    }

    func testKnownFaultATabFoundAtLaunchIsFiledUnderTheOtherWindowAtItsFrame() {
        assertKnownFault("spans 2 real windows", [.show, .show],
                         .init(stacksWindows: true, preexisting: [.init(pid: 1, tabs: 3), .init(pid: 1, tabs: 3)]))
    }

    func testKnownFaultALateTabReadTakesTheTabsOfASameTitledWindowOnAnotherDesktop() {
        assertKnownFault("spans 2 real windows", [.show, .show, .openTab(window: 0), .show],
                         .init(duplicateTitles: true, stacksWindows: true,
                               preexisting: [.init(pid: 1, tabs: 3), .init(pid: 1, tabs: 3, desktop: 1)]))
    }

    func testKnownFaultABackgroundTabKeepsItsOldSpaceAfterAFullscreenSwitch() {
        assertKnownFault("NOT at a fixed point", [.show, .show, .enterFullscreen(window: 0), .switchTab(window: 0, tab: 0), .show],
                         .init(preexisting: [.init(pid: 1, tabs: 3)]))
    }

    func testKnownFaultATabLeftBeforeItWasFoundBecomesTheTile() {
        assertKnownFault("must be exactly", [.show, .switchTab(window: 0, tab: 0), .switchTab(window: 0, tab: 1), .show],
                         .init(preexisting: [.init(pid: 1, tabs: 2)]))
    }

    // MARK: - the generator (random scenarios, shrunk to a minimal repro)

    /// The seeds the sweep and the two guards of its scenarios share.
    private static let sweptSeeds: Range<UInt64> = 0..<120

    /// A FIXED range of seeds, so this is an ordinary deterministic regression test rather than a flaky
    /// explorer: seed N always yields the same scenario. It exists because the scenarios above only cover
    /// races we thought of — this one covers the rest. A failure prints the scenario already SHRUNK by
    /// delta-debug, usually to four or five actions you can paste straight into a new pinned test.
    ///
    /// When it does fail: rule out a model faithfulness gap FIRST — a generated failure is as often the
    /// model emitting something the OS never would (e.g. a transition for a `switchToSpace` onto the Space
    /// you are already on) as it is the app.
    func testGeneratedScenariosStayCorrect() {
        if let report = TestScenarioGenerator.sweepFailure(seeds: Self.sweptSeeds) { XCTFail(report) }
    }

    /// A switch to the tab that is already active is a model no-op: a wasted slot that tests nothing.
    func testGeneratedTabSwitchesNameAnotherTab() {
        for seed in Self.sweptSeeds {
            let (scenario, os) = TestScenarioGenerator.scenario(seed: seed)
            var model = TestInteractionModel(os)
            for action in scenario {
                if case .switchTab(let w, let tab) = action {
                    XCTAssertNotEqual(tab, model.world[w].activeTab, "seed \(seed): \(scenario)")
                }
                _ = model.apply(action)
            }
        }
    }

    /// `shrink` keeps only reachable candidates, so a seed whose own scenario is unreachable cannot shrink.
    func testGeneratedScenariosAreReachable() {
        for seed in Self.sweptSeeds {
            let (scenario, os) = TestScenarioGenerator.scenario(seed: seed)
            XCTAssertTrue(TestScenarioGenerator.isReachable(scenario, os.preexisting), "seed \(seed): \(scenario)")
        }
    }

    /// The model's Dock restore never changes Space, so the generator restores only from the windowed Space.
    /// Dropping the hop back there would leave the restore and the actions after it on a fullscreen Space.
    func testADockRestoreFromAFullscreenSpaceIsUnreachable() {
        let hop: TestScenario = [.newWindow(pid: 1), .newWindow(pid: 1), .newWindow(pid: 1), .minimize(window: 0),
            .enterFullscreen(window: 1), .switchToSpace(window: 2), .restoreFromDock(window: 0), .openTab(window: 2),
            .show]
        XCTAssertTrue(TestScenarioGenerator.isReachable(hop))
        var withoutHop = hop
        withoutHop.remove(at: 5)
        XCTAssertFalse(TestScenarioGenerator.isReachable(withoutHop))
    }

    /// A fullscreen window has no minimize button; dropping a `newWindow` can renumber a minimize onto one.
    func testMinimizingAFullscreenWindowIsUnreachable() {
        XCTAssertFalse(TestScenarioGenerator.isReachable([.newWindow(pid: 1), .enterFullscreen(window: 0),
            .minimize(window: 0), .show]))
    }

    // MARK: - simulator mechanics

    /// Each minted switch's outgoing tab is released by its OWN window's discovery. A check landing before
    /// its window's replacement re-schedules, and the model never fires the re-scheduled one.
    func testEachMintedSwitchReleasesItsOwnHold() {
        let sim = TestScenarioSimulator(.init(reusesTabWindows: false))
        sim.run([.newWindow(pid: 1), .openTab(window: 0), .newWindow(pid: 2), .openTab(window: 1), .show,
                 .switchTab(window: 0, tab: 0), .switchTab(window: 1, tab: 0), .show])
        XCTAssertEqual(sim.runner.state.held, [])
    }

    /// A new tab that supersedes a minted one before its discovery ends the hold the minted one left.
    func testANewTabReleasesTheHoldOfTheMintItSuperseded() {
        let sim = TestScenarioSimulator(.init(reusesTabWindows: false))
        sim.run([.newWindow(pid: 1), .openTab(window: 0), .switchTab(window: 0, tab: 0), .openTab(window: 0), .show])
        XCTAssertEqual(sim.runner.state.held, [])
    }

    /// The grouping and phantom rules read these facts, so a switch that left them stale would test the rules
    /// against a desktop the app never sees.
    func testAReusedSwitchLeavesTheActiveTabOnScreenAtItsWindowsFrame() throws {
        let sim = TestScenarioSimulator()
        sim.run([.newWindow(pid: 1), .openTab(window: 0), .enterFullscreen(window: 0), .switchTab(window: 0, tab: 0)])
        let active = try XCTUnwrap(sim.runner.state.window(1000))
        XCTAssertTrue(active.isOrderedIn)
        XCTAssertEqual(active.size, CGSize(width: 1440, height: 900))
        XCTAssertEqual(active.position, .zero)
        XCTAssertTrue(active.isFullscreen)
        XCTAssertFalse(active.isFullscreenMirrored)
    }

    private func unitKind(_ unit: [TestReducerRunner.Step]) -> String {
        for step in unit {
            if case .thumbnailCaptured = step { return "thumbnails" }
            guard case .input(let i) = step else { continue }
            switch i {
            case .discoveryLanded: return "discovery"
            case .titleAndTabsRead: return "titles"
            case .spacesSynced: return "spaces"
            case .cgsWindowListsRead: return "cgs"
            default: continue
            }
        }
        return "other"
    }

    /// `.settleFirst` picks the Space re-query and the phantom pass by content, so the thumbnail unit `show`
    /// appends after them stays last instead of taking the re-query's place.
    func testSettleFirstLandsTheSpaceReQueryAndPhantomPassFirst() {
        var model = TestInteractionModel(.init(reusesTabWindows: false))
        for action: TestUserAction in [.newWindow(pid: 1), .openTab(window: 0), .newWindow(pid: 2), .show,
                                       .switchTab(window: 0, tab: 0)] { _ = model.apply(action) }
        let units = model.apply(.show).readUnits
        XCTAssertEqual(units.map(unitKind), ["discovery", "titles", "spaces", "cgs", "thumbnails"], "precondition")
        XCTAssertEqual(TestScenarioSimulator.Ordering.settleFirst.order(units).map(unitKind),
                       ["spaces", "cgs", "discovery", "titles", "thumbnails"])
    }

    private func handoverShape(_ steps: [TestReducerRunner.Step]) -> [String] {
        steps.compactMap { step in
            guard case .input(let i) = step else { return nil }
            switch i {
            case .spaceMembershipChanged(let wid, _, let added, _, _): return "\(added ? "join" : "leave") \(wid)"
            case .windowOrderedOut(let wid, _): return "816 \(wid)"
            case .windowCreated(let wid, _, _): return "create \(wid)"
            default: return nil
            }
        }
    }

    private func membershipStamps(_ steps: [TestReducerRunner.Step]) -> [TimeInterval] {
        steps.compactMap { step in
            guard case .input(.spaceMembershipChanged(_, _, _, let now, _)) = step else { return nil }
            return now
        }
    }

    /// A MINTED switch's handover stays join-first under `.swapped`: every capture is join-first, and the
    /// reducer cannot inherit the group leave-first (docs/window-tracking/simulator.md "What it does not cover").
    func testSwappedHandoverKeepsAMintedSwitchJoinFirst() {
        var model = TestInteractionModel(.init(reusesTabWindows: false))
        _ = model.apply(.newWindow(pid: 1))
        _ = model.apply(.openTab(window: 0))
        let events = model.apply(.switchTab(window: 0, tab: 0))
        XCTAssertEqual(handoverShape(TestScenarioSimulator.HandoverOrder.swapped.order(events)),
                       ["leave 1000", "join 1002", "816 1001", "leave 1001"])
    }

    /// A REUSED switch is replayed leave-first: the incoming tab is tracked, so nothing waits on a hold.
    func testSwappedHandoverMovesAReusedSwitchsJoinAfterTheOutgoingLeave() {
        var model = TestInteractionModel()
        _ = model.apply(.newWindow(pid: 1))
        _ = model.apply(.openTab(window: 0))
        let events = model.apply(.switchTab(window: 0, tab: 0))
        XCTAssertEqual(handoverShape(events.ordered), ["join 1000", "816 1001", "leave 1001"], "precondition")
        let swapped = TestScenarioSimulator.HandoverOrder.swapped.order(events)
        XCTAssertEqual(handoverShape(swapped), ["816 1001", "leave 1001", "join 1000"])
        XCTAssertEqual(membershipStamps(swapped), membershipStamps(events.ordered))
    }

    /// A new tab's create stays ahead of everything, and the outgoing tab's 816 ahead of its own 1326.
    func testSwappedHandoverKeepsEachWidsOwnOrderOnANewTab() {
        var model = TestInteractionModel()
        _ = model.apply(.newWindow(pid: 1))
        let events = model.apply(.openTab(window: 0))
        XCTAssertEqual(handoverShape(TestScenarioSimulator.HandoverOrder.swapped.order(events)),
                       ["create 1001", "816 1000", "leave 1000", "join 1001"])
    }
}
