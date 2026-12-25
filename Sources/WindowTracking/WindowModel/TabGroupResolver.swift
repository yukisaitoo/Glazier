import CoreGraphics

/// The window facts tab-grouping decisions need, lifted off the `Window` class into a flat,
/// test-constructible record — the tab-grouping analogue of `WindowState` (which omits `pid` / `wid` /
/// `size` / `position` / `tabbedSiblingWids`, all of which live on `Window` and all of which grouping
/// reads). Primitive types only (`CGWindowID` / `CGSize` / `CGPoint` / `UInt64`), so a test can build one
/// without a live `Window`. `TrackedWindowState.tabWindow` is the one projection into it, and `TrackedWindow`
/// says who writes and clears each fact; `WindowEventReducer` calls the kernel and applies the decisions.
struct TabWindow: Equatable {
    var pid: pid_t
    var wid: CGWindowID
    var size: CGSize?
    var position: CGPoint?
    var spaceIds: [UInt64]                  // CGSSpaceID === UInt64
    var title: String
    var isTabbed: Bool
    var isFullscreen: Bool
    var isMinimized: Bool
    /// The group this window belongs to, or nil if it's in none. INVARIANT: non-nil ⇒ ≥ 2 members. A group of
    /// one is not a group — it merely says an AXTabGroup was read whose other tabs aren't tracked yet.
    /// `TabGroupsTable` keeps this on write; the kernel re-checks rather than assume. Non-nil confirms a
    /// geometry cluster (see `geometryGroups`) unless `groupFormedByTabCountOnly`.
    var tabbedSiblingWids: [CGWindowID]?
    /// Held visible through the new-tab discovery gap (`windowsHeldVisibleForTab`). The claim rules must see it: the
    /// adapter borrows a Space back onto a held tab so its tile can't vanish, and without this fact the on-screen
    /// protection would reject the incoming tab's claim (`testHeldWindowIsClaimableDespiteHoldingASpace`).
    var isHeld: Bool = false
    /// `spaceIds` was COPIED from a tab sibling: OUR annotation, not CGS evidence. Every rule that reads "holds a
    /// Space" as "genuinely on-screen" must see it, or a brand-new active's claim would reject its group's
    /// ex-representative because of the Space WE lent it (`testBorrowedSpaceWindowIsClaimable`).
    var spaceIsBorrowed: Bool = false
    /// The WindowServer says this window is ON SCREEN right now (its ordered-in bit). Genuine OS evidence,
    /// forwarded rather than masked. It is the one fact that separates a background TAB from a window that
    /// merely lost its Space membership (docs/window-tracking/tabs.md "An on-screen window is
    /// nobody's background tab"). Defaults to false, "not known to be on screen". That is not neutral: false lets a window be
    /// claimed as a background tab, so a fixture of an on-screen window must set it.
    var isOrderedIn = false
    /// MRU position (0 = most recently focused). The AUTHORITATIVE signal for which member of a group is its
    /// active tab: focusing a tab makes it active, by definition. `isTabbed` can't answer that — it's the
    /// thing tab detection derives, so trusting it to pick the visible is circular.
    var lastFocusOrder: Int = 0
    /// The Space this window most recently LEFT (a 1326 names it), nil once it joins one again. The only
    /// fact separating a tab that just backgrounded inside ANOTHER window from a brand-new tab of this one —
    /// see `settledOnAnotherWindowsSpace`.
    var lastLeftSpaceId: UInt64?
    /// **The handover edge**: the wid that took this window's place on the Space it just left (its 1326 paired with
    /// that wid's 1325 on the same Space). Where `lastLeftSpaceId` names the SPACE, this names the WINDOW, which is
    /// what separates two windows SHARING a Space. See `belongsToTheWindowThatReplacedIt`.
    var replacedByWid: CGWindowID?
    /// The other end of that edge: the wid THIS window replaced on the Space it just joined. A join that
    /// replaced the previous representative or a group member is a tab SWITCH; one that replaced an unrelated
    /// window, or nobody, is a drag-out candidate. The full rule is `dragOutVerdict`.
    var replacedWid: CGWindowID?
    /// The tab that took this window's place is not tracked or not drawable yet (`TrackedWindowState.awaitsSuccessor`),
    /// so a window that is here is some other one, however alike the two look: docs/window-tracking/tabs.md "Telling windows
    /// apart that look the same".
    var awaitsSuccessor = false
    /// How many tabs the window's own AXTabGroup last reported (0 = none read, or not tabbed). Exact, where the TITLES
    /// are not: it confirms a geometry cluster when titles can't, and BOUNDS it (`geometryGroups`).
    var tabCount = 0
    /// The `AXTabGroup` element this window named on its last read as the selected tab (see `TabGroupToken`).
    /// The only membership fact here the OS states outright: titles and frames are inferences ABOUT a group,
    /// this IS the group. nil for a window we have never read as a selected tab, which is most of them.
    var tabGroupToken: TabGroupToken?
    /// This window's group was formed by geometry on the tab count alone (`TabGroupsTable.countOnlyGroups`),
    /// so its links are that count's guess, not a confirmation: a later pass that took them as one would skip
    /// the count bound and fold a separate same-frame window in.
    var groupFormedByTabCountOnly = false
}

/// A tab group inferred from geometry (no title or token match; the AX tab count may confirm it): the visible
/// tab (the group's active tab: usually the member genuinely holding a Space, but a just-discovered tab may
/// still be Space-less) plus its background tabs, which share its app and size, split by position as
/// `framePartitions` decides. See `resolveGroup` for how each is picked.
struct GeometryGroup: Equatable {
    var visibleWid: CGWindowID
    var backgroundWids: [CGWindowID]
    /// Only the visible's AXTabGroup count confirmed this fold; the caller records it on the group it forms.
    var confirmedByTabCountOnly = false
}

/// The outcome of matching an active tab's AXTabGroup titles to tracked windows.
struct SiblingMatch: Equatable {
    /// the group's wids: active first, then title matches in AX title order, then second-pass, token,
    /// token-group and kept siblings in model order. Not index-aligned with the titles.
    var siblingWids: [CGWindowID]
    /// the windows we matched as inactive tabs (subset of `siblingWids`, active excluded)
    var matchedWids: [CGWindowID]
    /// AXTabGroup titles with no tracked window — inactive tabs to brute-force-discover
    var untrackedTitles: [String]
    /// same-app windows no longer in this group whose stale tab state must be cleared
    var toUntabWids: [CGWindowID]
    /// the matched windows only the stability rule kept (no title or token named them)
    var keptWids: [CGWindowID] = []
    /// whether a title or a token named any sibling; a read whose matches were all kept confirms nothing new
    var namedBySomething: Bool { matchedWids.contains { !keptWids.contains($0) } }
}

/// Pure decisions behind OS-tab detection. `WindowEventReducer` owns the model reads/writes; this kernel only decides.
/// How it all fits together: docs/window-tracking/tabs.md.
///
/// **Two claim paths, one rule set.** A group can be claimed by TITLES (`matchSiblings`) or by GEOMETRY
/// (`resolveGroup`). They are separate code paths over the same facts, so a rule fixed on one is still broken on the
/// other. Every guard below that exists on both says so; when you add one, add it twice.
enum TabGroupResolver {
    /// **The fullscreen Space invariant**, which every Space-based decision below rests on: *a fullscreen Space holds
    /// exactly ONE window and its tabs* (the one exception: `isSplitViewPartner`). Within a same-app, same-size
    /// cluster, spanning ≤ 1 Space means one window, and spanning ≥ 2 means separate fullscreen windows.
    ///
    /// **Precondition: a window's Space membership is evidence ONLY when it names exactly ONE Space.** A tab is on
    /// none while backgrounded or brand-new, and mid Space-transition every window names BOTH (captured: `sp[4310,
    /// 4305]`). Silence must never be read as a verdict. Above all an unsettled *visible* makes every "compare to the
    /// visible's Space" test degenerate, and it is unsettled exactly when we know least. Each rule below says which
    /// side of this it needs.
    private static func settledSpace(_ window: TabWindow) -> UInt64? {
        window.spaceIds.count == 1 ? window.spaceIds.first : nil
    }

    /// The distinct Spaces a set of windows is SETTLED on; unsettled members contribute nothing (see above).
    private static func spacesSpanned(_ windows: [TabWindow]) -> Set<UInt64> {
        Set(windows.compactMap { settledSpace($0) })
    }

    /// **The annotated-Space rule, stated ONCE for both claim paths.** A window's Space is our own annotation, not CGS
    /// evidence, when it was LENT (`spaceIsBorrowed`) or FORCED (`isHeld`). Neither claim path reads those two inline;
    /// both go through these three functions, so the rule cannot be fixed on one path and left broken on the other.
    private static func spaceIsOurAnnotation(_ window: TabWindow) -> Bool {
        window.isHeld || window.spaceIsBorrowed
    }

    /// Does this window hold a Space that is GENUINE on-screen evidence (has one, and it isn't our annotation)?
    private static func hasGenuineSpace(_ window: TabWindow) -> Bool {
        !window.spaceIds.isEmpty && !spaceIsOurAnnotation(window)
    }

    /// The single Space this window is genuinely, settledly on — `settledSpace` gated by the annotation rule,
    /// so a held/borrowed Space never passes as a settled home. nil when Space-less, unsettled, or annotated.
    private static func genuineSettledSpace(_ window: TabWindow) -> UInt64? {
        spaceIsOurAnnotation(window) ? nil : settledSpace(window)
    }

    /// Within one app, windows sharing a frame are tabs of a single window; the visible tab keeps its Space while
    /// background tabs are Space-less. Clusters by app + size, then splits by position where `framePartitions` says
    /// to. Minimized / size-less windows are out. Result is sorted by `visibleWid`.
    /// `newlyDiscovered` is the wid of a window discovered in THIS pass, if any: the only reliable way to know which
    /// same-frame member is the new active, since a brand-new tab can be momentarily Space-less AND un-linked, like
    /// any ungrouped background tab (captured live: `fullscreenFinderAddTabNewTab`, where the visible-pick chose the
    /// held OLD tab).
    static func geometryGroups(_ windows: [TabWindow], newlyDiscovered: CGWindowID? = nil) -> [GeometryGroup] {
        let candidates = windows.filter { !$0.isMinimized && $0.size != nil }
        guard candidates.count > 1 else { return [] }
        var groups = [GeometryGroup]()
        let clusters = Dictionary(grouping: candidates, by: { sizeKey($0) }).values.flatMap { framePartitions($0) }
        for cluster in clusters where cluster.count > 1 {
            let spaces = spacesSpanned(cluster)
            // With no Space settled nothing is attributable (mid Space-transition), so the plain Space-less rule
            // applies and existing links are left alone, rather than folding separate windows together.
            guard cluster.contains(where: { $0.isFullscreen }), !spaces.isEmpty else {
                if let g = resolveGroup(cluster, newlyDiscovered: newlyDiscovered, foldEveryMember: false) { groups.append(g) }
                continue
            }
            // EVERY fullscreen window is screen-sized, so one size-cluster can hold SEVERAL fullscreen windows (plus
            // all their tabs), and a desktop's windows too when they fill a screen of that size. So resolve each Space
            // on its own.
            // A Space-less member goes to the Space it just LEFT. Dropped from every partition instead, it costs the
            // handover: the incoming tab forms no group, inherits no thumbnail, and the tile flashes the app ICON
            // (`testNewFullscreenTabInheritsTheTileFromTheTabItReplaced`).
            for space in spaces.sorted() {
                let onSpace = spaces.count == 1 ? cluster : cluster.filter {
                    settledSpace($0) == space || ($0.spaceIds.isEmpty && $0.lastLeftSpaceId == space)
                }
                // "One Space, one window" is a fact about a FULLSCREEN Space. A desktop beside it is resolved as if
                // the fullscreen window were not in the cluster
                // (`testAFullscreenWindowElsewhereDoesNotMergeTheDesktopsWindows`).
                let isFullscreenSpace = holdsAFullscreenWindow(onSpace, on: space)
                let parts = isFullscreenSpace ? [onSpace] : framePartitions(onSpace.filter { !$0.isFullscreen })
                groups += parts.compactMap {
                    resolveGroup($0, newlyDiscovered: newlyDiscovered, foldEveryMember: isFullscreenSpace)
                }
            }
        }
        return groups.sorted { $0.visibleWid < $1.visibleWid }
    }

    /// Is one of these windows fullscreen on `space`? One on no Space counts where it last was, or anywhere when
    /// nothing says where. One between two Spaces does not: it is entering or leaving fullscreen, and the desktop
    /// is one of the two.
    private static func holdsAFullscreenWindow(_ members: [TabWindow], on space: UInt64) -> Bool {
        members.contains {
            $0.isFullscreen && (settledSpace($0) == space || ($0.spaceIds.isEmpty && ($0.lastLeftSpaceId ?? space) == space))
        }
    }

    /// Split a same-app, same-SIZE cluster by POSITION, so two windows that merely share a size stay apart
    /// (`testGeometryDoesNotClusterCascadedWindowsOfTheSameApp`).
    ///
    /// A cluster with ANY fullscreen member is left WHOLE: a fullscreen window's tabs can't share its frame, and a new
    /// tab's own `isFullscreen` flag LAGS discovery, so it is only trustworthy across the cluster, never per window.
    /// Two fullscreen windows are separated by the per-Space partition instead.
    ///
    /// A cluster the AX TAB COUNT fully accounts for is ALSO left whole: `tabCountAccountsForEveryMember`.
    private static func framePartitions(_ cluster: [TabWindow]) -> [[TabWindow]] {
        guard !cluster.contains(where: { $0.isFullscreen }) else { return [cluster] }
        guard !tabCountAccountsForEveryMember(cluster) else { return [cluster] }
        return Array(Dictionary(grouping: cluster) { (w: TabWindow) -> String in
            guard let p = w.position else { return "-" }
            return "\(Int(p.x.rounded())),\(Int(p.y.rounded()))"
        }.values)
    }

    /// **After Merge All Windows the tabs of one window do NOT share its frame**: they keep their frozen cascade
    /// positions, 29px apart. When the visible's AXTabGroup COUNT equals the cluster size, AX has accounted for every
    /// member, and position need not. Why each guard is there: docs/window-tracking/tabs.md "Merge All Windows".
    /// - EXACT equality, never a bound (`testAnUnaccountedForMemberRestoresThePositionSplit`);
    /// - the count is the one genuinely on-screen member's (`testADraggedOutWindowIsNotFoldedBackByAStaleTabCount`);
    /// - every member unlinked or in ONE group the cluster wholly contains
    ///   (`testAMemberOfAnotherGroupRestoresThePositionSplit`);
    /// - no unlinked member declaring its own AXTabGroup from another position
    ///   (`testASecondWindowsActiveTabIsNotSweptInByACountItAlsoDeclares`).
    ///
    /// The last two stay true of the group the waiver formed, so it does not re-split it on the next pass.
    private static func tabCountAccountsForEveryMember(_ cluster: [TabWindow]) -> Bool {
        let onScreen = cluster.filter { hasGenuineSpace($0) }
        guard onScreen.count == 1, onScreen[0].tabCount == cluster.count else { return false }
        guard !cluster.contains(where: { isAnotherWindowsActiveTab($0, onScreen[0]) }) else { return false }
        let wids = Set(cluster.map { $0.wid })
        var groups = Set<Set<CGWindowID>>()
        for member in cluster {
            guard let links = member.tabbedSiblingWids else { continue }
            guard Set(links).isSubset(of: wids) else { return false }
            groups.insert(Set(links))
        }
        return groups.count <= 1
    }

    /// Reports its own AXTabGroup, sits somewhere else, and belongs to no group here: a second tabbed
    /// window's active tab, whatever the count says. Unlinked is what keeps this from re-splitting a group
    /// the waiver already formed, and the position test is what keeps it off an ordinary swap's held tab.
    private static func isAnotherWindowsActiveTab(_ member: TabWindow, _ onScreen: TabWindow) -> Bool {
        guard member.wid != onScreen.wid, member.tabCount > 0, member.tabbedSiblingWids == nil,
              let mine = member.position, let theirs = onScreen.position else { return false }
        return !samePosition(mine, theirs)
    }

    /// "Same position" (rounded, exact), shared by the title path, the geometry claim guards and the
    /// hold-release test; `framePartitions` keys on the same rounded position and must change with it. Tabs of
    /// one window are their parent's frame, so any offset means a different window — see `positionsCompatible`
    /// for the asymmetry that makes exact the safe side. The claim paths must agree on this, or a theft fixed
    /// on one path survives on the other.
    private static func samePosition(_ a: CGPoint, _ b: CGPoint) -> Bool {
        Int(a.x.rounded()) == Int(b.x.rounded()) && Int(a.y.rounded()) == Int(b.y.rounded())
    }

    /// Resolve ONE window's members into a group: pick the visible tab, treat the rest as its background tabs.
    /// `foldEveryMember` is the fullscreen invariant's "one Space ⇒ one window" side — every other member is a
    /// tab of it, even one still holding the Space because its 1326 hasn't landed. Off (a normal Space is
    /// shared by many windows), only Space-less members are background, so a same-size standalone isn't swept in.
    private static func resolveGroup(_ members: [TabWindow], newlyDiscovered: CGWindowID?,
                                     foldEveryMember: Bool) -> GeometryGroup? {
        guard members.count > 1 else { return nil }
        guard let visible = visibleMember(members, newlyDiscovered: newlyDiscovered) else { return nil }
        // A HELD or BORROWED-Space member counts as background despite the Space it shows. A member the WindowServer
        // still shows ON SCREEN is not anybody's background tab, whatever its Space membership says:
        // docs/window-tracking/tabs.md "An on-screen window is nobody's background tab".
        var background = members.filter { !hasGenuineSpace($0) && !$0.isOrderedIn && $0.wid != visible.wid }
        // An UNSETTLED visible (2+ Spaces, mid-transition) does not extend the fold to Space-holding members: that
        // extension is a claim ABOUT THE VISIBLE'S SPACE, and an unsettled window has none that is evidence. A
        // Space-LESS visible still folds: that is the brand-new tab case. Without this, entering fullscreen on a
        // SECOND window folded the FIRST fullscreen window's whole group into the newcomer
        // (`testSecondFullscreenWindowNeverSwallowsTheFirstsGroup`). It is the MIRROR of the guard in
        // `foldFullscreenSpaceTabs`, which stops an unsettled MEMBER being folded in.
        if foldEveryMember && visible.spaceIds.count <= 1 {
            foldFullscreenSpaceTabs(members, visible: visible, into: &background)
        }
        // Never claim a tab whose own window is demonstrably on ANOTHER Space. The confirmation gate's
        // `isOrphanedTab` clause tests the candidate's GROUP (no other member holds a Space), not where its own
        // window is, and the gate is skipped when any member is fullscreen
        // (`testSecondFullscreenWindowNeverSwallowsTheFirstsGroup`).
        background = background.filter { !settledOnAnotherWindowsSpace($0, among: members, visible: visible) }
        // ...nor a tab whose SUCCESSOR is standing right here. This is the same "it belongs to another
        // window" rule as the line above, but keyed on the handover rather than the Space — and it reaches
        // the case that one cannot, where the two windows SHARE a Space (see `belongsToTheWindowThatReplacedIt`).
        background = background.filter { !belongsToTheWindowThatReplacedIt($0, among: members, visible: visible) }
        // ...nor a held tab that nothing has replaced yet, unless it is linked to the visible. A new tab is being made,
        // and macOS may tell of the leave before the join. Only a window found in this very pass can be that tab
        // (`testANewTabBesideAWindowAtTheSameFrameHidesNeither`).
        if visible.wid != newlyDiscovered {
            background = background.filter {
                $0.tabbedSiblingWids?.contains(visible.wid) == true
                    || !($0.isHeld && $0.replacedByWid == nil)
            }
        }
        // ...nor a tab nobody has linked yet while another window genuinely shares this frame on another
        // Space: it is Space-less, so it could be either window's (maximized windows on two Spaces).
        // Its own window's tab bar names it right after this pass, by title or once it is selected.
        if hasTwinOnAnotherSpace(visible, among: members) {
            background = background.filter { $0.tabbedSiblingWids != nil }
        }
        // Never absorb a member of ANOTHER established group: geometry is a guess and must not overrule the
        // link that built it. The exception is the takeover by the cluster's most recently FOCUSED member.
        // See docs/window-tracking/tabs.md "A standing group is not to be broken by looks".
        let visibleJustFocused = !members.contains { $0.lastFocusOrder < visible.lastFocusOrder }
        if !visibleJustFocused {
            background = background.filter { mayBeAbsorbed($0, by: visible) }
        }
        guard !background.isEmpty else { return nil }
        // Only geometry-group a CONFIRMED tab cluster (docs/window-tracking/tabs.md "Looks alone never make a group").
        // Confirmed when any of:
        // - the visible is already in a group that something other than the tab count formed: re-link a tab switch;
        // - any member is fullscreen (its tabs expose no readable AXTabGroup, and a new active's own fullscreen flag
        //   lags discovery, so check the members, not just the visible);
        // - a background candidate is ALREADY grouped AND its group has lost its visible (`isOrphanedTab`): a NEW tab
        //   taking over an existing group;
        // - the visible's own AXTabGroup says it HAS tabs (`tabCount > 1`), for the app whose titles never match.
        //   Where titles DO match, the first clause already opened the gate.
        //
        // A clause confirms the CLUSTER, not each candidate: a separate same-frame window that reads Space-less and
        // ordered out passes with the rest. The filters above and the count bound below are what keep such a window
        // out.
        //
        // Don't narrow the fullscreen clause with `newlyDiscovered`: a fullscreen visible must be able to group
        // WITHOUT AX confirmation or a fresh discovery (`testFullscreenVisibleGroupsWithoutAxConfirmation`,
        // `testTwoFullscreenWindowsEachResolveToOneTile`). A tab that backgrounded inside ANOTHER fullscreen window is
        // filtered out earlier, by `settledOnAnotherWindowsSpace`
        // (`testFullscreenTabBackgroundingIsNotStolenByAnotherFullscreenWindow`).
        let confirmedBeyondTabCount = (visible.tabbedSiblingWids != nil && !visible.groupFormedByTabCountOnly)
                || background.contains(where: { isOrphanedTab($0, among: members, visible: visible) })
                || members.contains(where: { $0.isFullscreen })
        guard confirmedBeyondTabCount || visible.tabCount > 1 else { return nil }
        // BOUND a fold that ONLY the tab count confirmed. A window with N tabs has at most N-1 background ones, so
        // with more candidates one of them is NOT our tab. Which one is undecidable here, and guessing would HIDE a
        // real window, so refuse the whole fold.
        //
        // Scoped to the tab-count clause deliberately: the model legitimately holds more candidates than the window
        // has tabs while a tab switch that MINTS new wids is in flight, because the retired ones aren't swept yet, and
        // refusing that fold costs the incoming tile its inherited thumbnail. Links a count-only fold wrote do not
        // lift the bound on later passes (`testLinksACountOnlyFoldWroteDoNotLiftTheCountBound`).
        if !confirmedBeyondTabCount, background.count > visible.tabCount - 1 { return nil }
        return GeometryGroup(visibleWid: visible.wid, backgroundWids: background.map { $0.wid },
                             confirmedByTabCountOnly: !confirmedBeyondTabCount)
    }

    /// The visible is the tab that just took over if this pass discovered one, even if still Space-less. Else the
    /// established visible: hysteresis, so we don't flip to a background tab that merely also holds a backfilled Space
    /// (which flickered the group's thumbnail). If no member is the visible tab, skip: the AX paths re-establish it.
    /// A HELD or BORROWED-Space member never wins the pick while a genuine candidate exists. It stays eligible as the
    /// LAST fallback, so a mid-gap group whose only Space-holder is its held rep keeps its established visible.
    private static func visibleMember(_ members: [TabWindow], newlyDiscovered: CGWindowID?) -> TabWindow? {
        let spaceHolders = members.filter { !$0.isTabbed && !$0.spaceIds.isEmpty }
        return members.first(where: { $0.wid == newlyDiscovered && !$0.isTabbed })
            ?? spaceHolders.first(where: { $0.tabbedSiblingWids == nil && hasGenuineSpace($0) })
            ?? spaceHolders.first(where: { hasGenuineSpace($0) })
            ?? spaceHolders.first
    }

    /// Fold the remaining members as tabs of the one window on this fullscreen Space: those Space-less or settled on
    /// THIS Space, and nothing else. A member settled on a DIFFERENT Space is a SEPARATE fullscreen window, and so is
    /// one UNSETTLED, transitioning to its own Space: it contributes nothing to `spacesSpanned`, so without this guard
    /// it would be folded into the first.
    /// `foldSpace` is the cluster's single settled Space, taken from the members, since the visible itself may be a
    /// brand-new Space-less tab.
    private static func foldFullscreenSpaceTabs(_ members: [TabWindow], visible: TabWindow,
                                                into background: inout [TabWindow]) {
        let foldSpace = members.compactMap { settledSpace($0) }.first
        for m in members where m.wid != visible.wid && !background.contains(where: { $0.wid == m.wid })
            && (m.spaceIds.isEmpty || settledSpace(m) == foldSpace)
            && !m.isOrderedIn  // the same rule as in `resolveGroup`: an on-screen window is nobody's background tab
            && !isSplitViewPartner(m, visible: visible) {
            background.append(m)
        }
    }

    /// An UNGROUPED member is not covered by the link test below, and waving it through would hand a real window to an
    /// unrelated neighbour: a tab switch in the front Finder window leaves it Space-less and held, the OTHER window's
    /// stale-by-luck tab count waives the position split, and geometry folds the switching window in
    /// (`testASwitchingWindowIsNotFoldedIntoTheNeighbourItOutranksInMru`).
    ///
    /// MRU is what separates it: a member focused MORE recently than the visible cannot be a background tab of it.
    /// Gated on a DIFFERENT position so the ordinary new-tab swap still folds: there the outgoing tab shares its
    /// successor's frame, and legitimately outranks a successor that has not been focused yet.
    private static func mayBeAbsorbed(_ m: TabWindow, by visible: TabWindow) -> Bool {
        if m.lastFocusOrder < visible.lastFocusOrder, let mp = m.position, let vp = visible.position,
           !samePosition(mp, vp) { return false }
        guard let links = m.tabbedSiblingWids, links.count > 1 else { return true }
        return links.contains(visible.wid)
    }

    /// A member genuinely holding the fold Space at a different origin than the visible is the other half of
    /// a Split View, a separate window: a lagging outgoing tab wears the visible's own frame. Unknown positions
    /// decide nothing. See docs/window-tracking/tabs.md "Full screen".
    private static func isSplitViewPartner(_ m: TabWindow, visible: TabWindow) -> Bool {
        guard hasGenuineSpace(m), let pm = m.position, let pv = visible.position else { return false }
        return !samePosition(pm, pv)
    }

    /// Is this candidate a tab of a window on a DIFFERENT Space than the active reading its own tab group?
    /// Only asks of an already-TABBED candidate, since an untabbed one is governed by the plausibility rules;
    /// and only when both sides actually name a Space — the active must be settled, and the candidate must
    /// either be settled itself or remember the Space it left. Silence decides nothing, as everywhere else.
    private static func belongsToAWindowOnAnotherSpace(_ candidate: TabWindow, activeOn active: TabWindow) -> Bool {
        guard candidate.isTabbed, let activeSpace = settledSpace(active) else { return false }
        if let own = genuineSettledSpace(candidate) {
            return own != activeSpace
        }
        guard let left = candidate.lastLeftSpaceId else { return false }
        return left != activeSpace
    }

    /// Does `candidate` already belong to a window that is DEMONSTRABLY ELSEWHERE: its group holding a member
    /// genuinely SETTLED on a Space the visible is not on?
    ///
    /// Every clause is doing work. The group-mate's Space must be GENUINE and SETTLED. And the visible must hold at
    /// least one Space of its own: a brand-new tab is Space-less for a beat, and must still claim the old active it is
    /// taking over from (`testFullscreenNewTabRaceBothInterleavingsGroupTheOldActive`).
    private static func settledOnAnotherWindowsSpace(_ candidate: TabWindow, among members: [TabWindow],
                                                     visible: TabWindow) -> Bool {
        guard !visible.spaceIds.isEmpty else { return false }
        // It just LEFT a Space the visible isn't on ⇒ it backgrounded inside a different window. This is the
        // history clause: by current facts alone the candidate is merely Space-less, exactly like a brand-new
        // tab of the visible's window, so without this geometry would hand one window's backgrounded tab to
        // another fullscreen window.
        if let left = candidate.lastLeftSpaceId, !visible.spaceIds.contains(left) { return true }
        guard let links = candidate.tabbedSiblingWids, links.count > 1 else { return false }
        return members.contains { m in
            m.wid != visible.wid && m.wid != candidate.wid && links.contains(m.wid)
                && (genuineSettledSpace(m).map { !visible.spaceIds.contains($0) } ?? false)
        }
    }

    /// Does `candidate` belong to a DIFFERENT window in this cluster, because that window's tab is the one that took
    /// its place? This is the guard `settledOnAnotherWindowsSpace` cannot be: two windowed windows of one app SHARE a
    /// Space, and then every Space-based test is true of both. The handover names a wid
    /// (`testBackgroundedTabIsNotStolenByAStackedWindowOfTheSameApp`).
    ///
    /// Requires the successor to be PRESENT in the cluster, deliberately. A successor we can't see says nothing about
    /// whether the visible is the candidate's window (the wid may have been retired by a later switch), and refusing
    /// the fold on absent evidence would strand real tabs.
    private static func belongsToTheWindowThatReplacedIt(_ candidate: TabWindow, among members: [TabWindow],
                                                         visible: TabWindow) -> Bool {
        guard let successor = candidate.replacedByWid, successor != visible.wid else { return false }
        return members.contains { $0.wid == successor }
    }

    /// The same handover on the title path, for windows stacked at one frame with the same titles. The successor counts
    /// only while it is the tab its window shows: `replacedByWid` stays until the tab joins a Space again, so after
    /// a further switch it can name another background tab of the active's own window. A link to the active outranks it.
    private static func wasReplacedInAnotherWindow(_ candidate: TabWindow, _ active: TabWindow, _ windows: [TabWindow]) -> Bool {
        guard let successor = candidate.replacedByWid, successor != active.wid,
              candidate.tabbedSiblingWids?.contains(active.wid) != true else { return false }
        return windows.contains { $0.wid == successor && !$0.isTabbed && hasGenuineSpace($0) }
    }

    /// Another un-tabbed member genuinely settled on a different Space than the visible: a second window at
    /// the same frame, which a cluster cannot tell apart from the visible's by geometry.
    private static func hasTwinOnAnotherSpace(_ visible: TabWindow, among members: [TabWindow]) -> Bool {
        guard let home = genuineSettledSpace(visible) else { return false }
        return members.contains { m in
            m.wid != visible.wid && !m.isTabbed && genuineSettledSpace(m).map { $0 != home } ?? false
        }
    }

    /// Is `candidate` a grouped tab whose group has LOST its visible, i.e. up for adoption by a new active tab? True
    /// when no OTHER tracked member of its group still holds a Space. A tab merely backgrounding INSIDE window B is
    /// Space-less for a beat, and without that clause an unrelated same-size window annexes it
    /// (`testDoesNotAdoptATabWhoseGroupStillHasItsVisible`).
    ///
    /// Note the test is Space-holding, NOT `newlyDiscovered`: that flag is newly TRACKED, and at launch EVERYTHING is.
    /// Any Space counts here, a held or borrowed one included, unlike `hasGenuineSpace`: so a new tab with no links
    /// and no tab count yet does not adopt a windowed group whose members all carry our annotation. It folds once an
    /// AX read links it or reports its count.
    private static func isOrphanedTab(_ candidate: TabWindow, among members: [TabWindow],
                                      visible: TabWindow) -> Bool {
        guard let links = candidate.tabbedSiblingWids, links.count > 1 else { return false }
        return !members.contains { $0.wid != visible.wid && links.contains($0.wid) && !$0.spaceIds.isEmpty }
    }

    /// A rounded app + size key — the coarse cluster, refined by `framePartitions`. Position is not here
    /// because the fullscreen exemption is only decidable across a whole cluster (a new tab's `isFullscreen`
    /// lags), which a per-window key can't express.
    private static func sizeKey(_ window: TabWindow) -> String {
        let s = window.size ?? .zero
        return "\(window.pid)-\(Int(s.width.rounded()))x\(Int(s.height.rounded()))"
    }

    /// True iff both windows have the same rounded size. Tabs of one window share their parent's frame, so a
    /// same-size same-app window is a tab candidate; a nil size (unknown) never matches.
    private static func sizesMatch(_ a: TabWindow, _ b: TabWindow) -> Bool {
        guard let sa = a.size, let sb = b.size else { return false }
        return Int(sa.width.rounded()) == Int(sb.width.rounded()) && Int(sa.height.rounded()) == Int(sb.height.rounded())
    }

    /// Match an active tab's AXTabGroup to tracked same-app windows. `sameAppWindows` may include the active tab
    /// itself (filtered out by wid). Each pass below states its own rule; what holds for the whole:
    /// - titles are matched first, with the active tab's own title removed from the list once (there may be
    ///   duplicate titles);
    /// - windows sharing the active's group token, and the groups those windows are in, are claimed next;
    /// - members already in this group are kept even when nothing names them;
    /// - outside a creation, no pass newly claims an on-screen, un-tabbed window. With `activeIsNewlyDiscovered`
    ///   the outgoing tab is claimed while it still looks on screen
    ///   (`testNewlyDiscoveredActiveClaimsOnScreenSameSizeSibling`).
    ///
    /// Titles with no tracked window are returned as `untrackedTitles` (inactive tabs to discover); windows
    /// that still link the active but that this read neither matched nor kept (one that became standalone, or
    /// a still-tabbed tab of another window linked by mistake) are returned as `toUntabWids`.
    static func matchSiblings(active: TabWindow, axTitles: [String], sameAppWindows: [TabWindow],
                              activeIsNewlyDiscovered: Bool = false) -> SiblingMatch {
        var remainingTitles = axTitles
        if let i = remainingTitles.firstIndex(of: active.title) { remainingTitles.remove(at: i) }
        var matchedWids = [CGWindowID]()
        var matchedTitles = [String]()
        matchByTitle(active, remainingTitles, sameAppWindows, &matchedWids, &matchedTitles)
        if activeIsNewlyDiscovered {
            matchOutgoingTab(active, remainingTitles, sameAppWindows, &matchedWids, &matchedTitles)
        }
        let tokenWids = tokenClaims(active, sameAppWindows, excluding: matchedWids, activeIsNewlyDiscovered: activeIsNewlyDiscovered)
        matchedWids.append(contentsOf: tokenWids)
        let tokenGroupWids = tokenGroupClaims(active, sameAppWindows, excluding: matchedWids, tokenWids: tokenWids,
            activeIsNewlyDiscovered: activeIsNewlyDiscovered)
        matchedWids.append(contentsOf: tokenGroupWids)
        let keptWids = keptMembers(active, sameAppWindows, excluding: matchedWids, activeIsNewlyDiscovered: activeIsNewlyDiscovered)
        matchedWids.append(contentsOf: keptWids)
        let untrackedTitles = remainingUntrackedTitles(remainingTitles, matchedTitles: matchedTitles, sameAppWindows,
            heldWithoutTitleMatch: Set(keptWids + tokenWids + tokenGroupWids))
        // Un-tab every window that still links the active but that this read neither matched nor kept: one that
        // became standalone, or a still-tabbed tab of another window linked by mistake (`wasReadInAnotherTabGroup`).
        // The caller removes them all from the group.
        let toUntabWids = sameAppWindows.filter { s in
            s.wid != active.wid && !matchedWids.contains(s.wid) && s.tabbedSiblingWids?.contains(active.wid) == true
        }.map { $0.wid }
        return SiblingMatch(siblingWids: [active.wid] + matchedWids, matchedWids: matchedWids,
            untrackedTitles: untrackedTitles, toUntabWids: toUntabWids, keptWids: keptWids)
    }

    /// The title pass: each AX title claims the first compatible, not-yet-matched window that is plausibly an
    /// inactive tab.
    private static func matchByTitle(_ active: TabWindow, _ remainingTitles: [String], _ sameAppWindows: [TabWindow],
                                     _ matchedWids: inout [CGWindowID], _ matchedTitles: inout [String]) {
        let zeroSizedMergeWids = zeroSizedMergeClaim(active, remainingTitles, sameAppWindows)
        // The geometry rule's twin, on this path: with a same-frame window on another Space, unlinked
        // Space-less tabs could be either window's. A title shared by more of them than this window lists
        // names none of them; they stay unlinked until each is selected and reads its own window's group.
        let twinElsewhere = hasTwinOnAnotherSpace(active, among: sameAppWindows.filter { sameFrame($0, active) })
        let ambiguousTitles = Set(remainingTitles.filter { title in
            sameAppWindows.filter { $0.wid != active.wid && $0.title == title && $0.spaceIds.isEmpty
                && $0.tabbedSiblingWids == nil }.count > remainingTitles.filter { $0 == title }.count
        })
        for title in remainingTitles {
            let candidates = sameAppWindows.filter { s in
                s.wid != active.wid && s.title == title
                    && !matchedWids.contains(s.wid)
                    // Only a window that is PLAUSIBLY an inactive tab can be claimed: already tabbed, Space-less, or
                    // holding a Space that is our annotation (`spaceIsOurAnnotation`). The annotated leg is
                    // size-gated, so a held/borrowed tab of a DIFFERENT same-position window (Terminal stacks its
                    // windows) isn't claimable across groups. Without the protection of a genuinely on-screen window,
                    // a NEW same-title window (Finder cmd-N) is claimed to fill a title whose real tab has no window,
                    // and vanishes.
                    // The size gate is waived for a member the zero-sized merge claim already proved: there the active
                    // is 0×0 and NO real tab can ever match its size, so the absorbed tab normalize promoted to
                    // representative would be ejected from its own group (measured live). The exact AX count stands in
                    // for the geometry here, as it does for the position test below.
                    && (s.isTabbed || s.spaceIds.isEmpty
                        || (spaceIsOurAnnotation(s)
                            && (sizesMatch(active, s) || zeroSizedMergeWids.contains(s.wid))))
                    // ...and the same rule the geometry path applies: a candidate the WindowServer still shows ON
                    // SCREEN is a real window. An already-TABBED candidate is exempt: it is drawn as its own group's
                    // representative, and re-linking it is this path's job.
                    && (s.isTabbed || !s.isOrderedIn)
                    // A GENUINELY-FULLSCREEN candidate is never claimable: it is its own window on its own Space.
                    // Switching Spaces TO a fullscreen window makes it transiently Space-less, and
                    // `positionsCompatible`'s fullscreen waiver, which exists to claim a fullscreen window's frozen
                    // (non-fullscreen) TABS, would let a windowed group annex the fullscreen WINDOW itself
                    // (`testFullscreenWindowIsNeverClaimedAsAWindowedGroupsTab`). `matchOutgoingTab` needs the same
                    // gate, for its own reason; don't drop either on the grounds that the size test already separates
                    // them.
                    && !s.isFullscreen
                    // ...and not a tab that BELONGS to a window elsewhere. An already-tabbed candidate passes the
                    // plausibility test above whatever its Space says, so with duplicate titles a FULLSCREEN active
                    // would claim a windowed window's tab and merge the two windows. Reads the same `lastLeftSpaceId`
                    // history the geometry path reads in `settledOnAnotherWindowsSpace`.
                    && !belongsToAWindowOnAnotherSpace(s, activeOn: active)
                    && !belongsToAnotherVisibleGroup(s, active, sameAppWindows)
                    && !wasReplacedInAnotherWindow(s, active, sameAppWindows)
                    // A hold alone does not count here, as it does on the geometry path: the active may be the very tab
                    // the held one waits for, and this read does not say.
                    && (!s.awaitsSuccessor || s.tabbedSiblingWids?.contains(active.wid) == true)
                    && (positionsCompatible(active, s) || zeroSizedMergeWids.contains(s.wid))
                    && !(twinElsewhere && s.tabbedSiblingWids == nil && ambiguousTitles.contains(title))
            }
            if let sibling = preferredExistingMember(candidates, active) {
                matchedWids.append(sibling.wid)
                matchedTitles.append(sibling.title)
            }
        }
    }

    /// Second pass, ONLY when THIS active is the freshly-created window (a new tab that just took over its group): the
    /// previous active tab has just backgrounded, but its "removed from Space" event may not have arrived yet, so
    /// `matchByTitle` skipped it and it would flash as a 2nd tile. A genuinely separate new window reports its OWN tab
    /// group as the active element and never reaches this path (`testOnScreenWindowNeverClaimedAsTab`). Still
    /// title-gated, so two coexisting same-app groups don't bleed into each other.
    ///
    /// **One claim at most**: a new tab replaces one tab, and the AX list can name more tabs than there are windows.
    /// The handover edge names the replaced tab when it was seen. Otherwise it is the most recently focused candidate,
    /// unless the title pass has already taken a tab focused later than that.
    private static func matchOutgoingTab(_ active: TabWindow, _ remainingTitles: [String], _ sameAppWindows: [TabWindow],
                                         _ matchedWids: inout [CGWindowID], _ matchedTitles: inout [String]) {
        var unfilledTitles = remainingTitles
        for t in matchedTitles { if let i = unfilledTitles.firstIndex(of: t) { unfilledTitles.remove(at: i) } }
        let activeSpace = settledSpace(active)
        let candidates = sameAppWindows.filter { s in
            s.wid != active.wid && unfilledTitles.contains(s.title) && !matchedWids.contains(s.wid)
                && (active.replacedWid == nil || active.replacedWid == s.wid)
                // Same fullscreen Space invariant as `matchByTitle`. The size gate is NOT a
                // substitute for it: that argument assumes the ACTIVE is windowed, and it isn't when
                // the new tab belongs to a FULLSCREEN window — then active and candidate are both
                // screen-sized, the size gate passes, and this pass would claim a whole separate
                // fullscreen window as a tab.
                && !s.isFullscreen
                // The outgoing tab is on the new tab's Space by construction, so a candidate
                // genuinely settled on ANOTHER Space is a separate window: two maximized same-title
                // windows on two Spaces pass size, position and title alike
                // (`testNewlyDiscoveredActiveDoesNotClaimASameFrameWindowOnAnotherSpace`). Same
                // Space rules as `matchByTitle`; silence on either side decides nothing.
                && (activeSpace == nil || genuineSettledSpace(s).map { $0 == activeSpace } ?? true)
                && !belongsToAWindowOnAnotherSpace(s, activeOn: active)
                && !belongsToAnotherVisibleGroup(s, active, sameAppWindows)
                && sizesMatch(active, s) && positionsCompatible(active, s)
        }
        guard let outgoing = candidates.min(by: { $0.lastFocusOrder < $1.lastFocusOrder }),
              !sameAppWindows.contains(where: { matchedWids.contains($0.wid) && $0.lastFocusOrder < outgoing.lastFocusOrder })
        else { return }
        matchedWids.append(outgoing.wid)
        matchedTitles.append(outgoing.title)
    }

    /// Windows the OS itself puts in this group: they named the SAME `AXTabGroup` element as the active
    /// (`TabGroupToken`). So this needs no title and no geometry to agree.
    ///
    /// It is NOT allowed to skip the two gates that stop a claim HIDING a real window, because those are about
    /// staleness rather than about evidence: a token outlives the read that recorded it. Outside a creation, then, a
    /// candidate must still look like an inactive tab (Space-less, held/borrowed, or already tabbed) and must still
    /// not be on screen. During a creation the claim takes the same exemption as `matchOutgoingTab`, for the same
    /// reason: the outgoing tab's 1326 has not landed yet. Fullscreen is excluded throughout: entering fullscreen
    /// REPLACES the element, so a fullscreen window never shares a windowed group's token.
    private static func tokenClaims(_ active: TabWindow, _ sameAppWindows: [TabWindow], excluding matchedWids: [CGWindowID],
                                    activeIsNewlyDiscovered: Bool) -> [CGWindowID] {
        sameAppWindows.filter { s in
            s.wid != active.wid && !matchedWids.contains(s.wid)
                && active.tabGroupToken != nil && s.tabGroupToken == active.tabGroupToken
                && !s.isFullscreen
                && (activeIsNewlyDiscovered
                    || ((s.isTabbed || !hasGenuineSpace(s)) && (s.isTabbed || !s.isOrderedIn)))
        }.map { $0.wid }
    }

    /// ...and the REST of the group each of them is already in. `form` is exact-set, so naming only the one sibling
    /// the token happened to reach would EJECT its other members.
    /// An on-screen representative is protected on this indirect claim too: it may be a detached window whose old
    /// background tabs still carry the group's token. A new-tab creation keeps the outgoing representative through the
    /// handover, as on the direct token claim.
    /// And not a group whose shown tab was read in ANOTHER tab group: it is another window's, with a tab of this one
    /// misfiled in it. Asked of the shown tab because its token is the group's latest; an unselected tab keeps the
    /// element from before a merge or a fullscreen transition.
    private static func tokenGroupClaims(_ active: TabWindow, _ sameAppWindows: [TabWindow], excluding matchedWids: [CGWindowID],
                                         tokenWids: [CGWindowID], activeIsNewlyDiscovered: Bool) -> [CGWindowID] {
        sameAppWindows.filter { s in
            s.wid != active.wid && !matchedWids.contains(s.wid)
                && s.tabbedSiblingWids?.contains(where: { tokenWids.contains($0) }) == true
                && (activeIsNewlyDiscovered || s.isTabbed || !s.isOrderedIn)
                && !isInAnotherWindowsGroup(s, active, sameAppWindows)
        }.map { $0.wid }
    }

    private static func isInAnotherWindowsGroup(_ member: TabWindow, _ active: TabWindow, _ windows: [TabWindow]) -> Bool {
        windows.contains { shown in
            shown.wid != active.wid && !shown.isTabbed && member.tabbedSiblingWids?.contains(shown.wid) == true
                && wasReadInAnotherTabGroup(shown, active)
        }
    }

    /// Stability: a window already in THIS group and still tabbed stays in it even when the AX titles don't name it,
    /// or a renamed tab would flash out as a separate window and re-trigger discovery. A tab that truly left
    /// (drag-out) has its membership removed by its own Space-join event, so it is not kept and falls through to
    /// `toUntabWids`.
    ///
    /// Also kept: an on-screen, un-tabbed member that is MORE RECENTLY FOCUSED than the reading active. AX reads are
    /// queued, so a read can land right after the user switched to another member, and would eject the REAL active
    /// from its own group (`testStaleReadNeitherEjectsNorDisplacesTheFocusedMember`). The strict `<` means a
    /// genuinely-departed window (equal or older focus) still falls through.
    ///
    /// Also kept, while the reading active has NO FRAME OF ITS OWN: every member. During a rapid Cmd+T burst the
    /// incoming window is 0×0, so normalize leaves the prior active as the presentable representative, which neither
    /// the title pass nor the token pass can claim (`testFramelessActiveKeepsThePromotedRepresentative`). Keyed on the
    /// active's own size, not on `activeIsNewlyDiscovered` alone: the discovery read and a plain `axMainWindow` read
    /// can land in the same millisecond and only the first carries the flag.
    private static func keptMembers(_ active: TabWindow, _ sameAppWindows: [TabWindow], excluding matchedWids: [CGWindowID],
                                    activeIsNewlyDiscovered: Bool) -> [CGWindowID] {
        sameAppWindows.filter { s in
            s.wid != active.wid && !matchedWids.contains(s.wid)
                && s.tabbedSiblingWids?.contains(active.wid) == true
                && !wasReadInAnotherTabGroup(s, active)
                && (s.isTabbed || activeIsNewlyDiscovered || !isPresentable(active)
                    || (!s.spaceIds.isEmpty && s.lastFocusOrder < active.lastFocusOrder))
        }.map { $0.wid }
    }

    /// The AX titles no tracked window accounts for: inactive tabs still to discover.
    private static func remainingUntrackedTitles(_ remainingTitles: [String], matchedTitles: [String],
                                                 _ sameAppWindows: [TabWindow],
                                                 heldWithoutTitleMatch: Set<CGWindowID>) -> [String] {
        var untrackedTitles = remainingTitles
        for title in matchedTitles {
            if let i = untrackedTitles.firstIndex(of: title) { untrackedTitles.remove(at: i) }
        }
        // each kept or token-matched sibling accounts for one AX title we couldn't name — don't re-discover a
        // tab we already hold, and don't let the same title be filled twice. Its own title when the list has
        // it, so discovery still looks for the tab we hold no window for; else any (a renamed or composed
        // title names nothing to remove).
        var unaccounted = 0
        for s in sameAppWindows where heldWithoutTitleMatch.contains(s.wid) {
            if let i = untrackedTitles.firstIndex(of: s.title) { untrackedTitles.remove(at: i) } else { unaccounted += 1 }
        }
        untrackedTitles.removeFirst(min(unaccounted, untrackedTitles.count))
        return untrackedTitles
    }

    /// The stability rule's limit: a link is our inference, a token is the OS's statement. A member last read as the
    /// selected tab of ANOTHER `AXTabGroup` than the one this active reads now is a tab of another window, and keeping
    /// it fuses two windows. Launch geometry can file a Space-less tab under the wrong one of two same-frame windows
    /// on two Spaces.
    private static func wasReadInAnotherTabGroup(_ member: TabWindow, _ active: TabWindow) -> Bool {
        guard let theirs = member.tabGroupToken, let mine = active.tabGroupToken else { return false }
        return theirs != mine
    }

    /// Duplicate titles make the AX list a count rather than an identity. Spend those slots on members this
    /// active already owns before unattached candidates, or a partial read can eject the group's presentable
    /// representative and expose it as a second tile until the next geometry pass
    /// (`testDuplicateTitlePrefersTheExistingGroupRepresentative`).
    private static func preferredExistingMember(_ candidates: [TabWindow], _ active: TabWindow) -> TabWindow? {
        candidates.first { $0.tabbedSiblingWids?.contains(active.wid) == true } ?? candidates.first
    }

    /// Merge All Windows can publish its new selected window at 0×0 while every absorbed tab keeps the frame
    /// of its former cascaded window. At that instant geometry cannot put the active in their size cluster.
    /// An exact AX count covering every title candidate that is ordered out or holds an annotated Space
    /// (held/borrowed) proves the fold until its frame arrives. "0×0" here means any zero dimension.
    private static func zeroSizedMergeClaim(_ active: TabWindow, _ titles: [String],
                                            _ windows: [TabWindow]) -> Set<CGWindowID> {
        guard let size = active.size, size.width == 0 || size.height == 0,
              active.tabCount == titles.count + 1, active.tabCount > 1 else { return [] }
        var candidates = windows.filter {
            $0.wid != active.wid && !$0.isFullscreen && (!$0.isOrderedIn || spaceIsOurAnnotation($0))
                && titles.contains($0.title) && !belongsToAnotherVisibleGroup($0, active, windows)
        }
        guard candidates.count == titles.count else { return [] }
        var result = Set<CGWindowID>()
        for title in titles {
            guard let i = candidates.firstIndex(where: { $0.title == title }) else { return [] }
            result.insert(candidates.remove(at: i).wid)
        }
        return result
    }

    private static func belongsToAnotherVisibleGroup(_ candidate: TabWindow, _ active: TabWindow,
                                                      _ windows: [TabWindow]) -> Bool {
        guard let members = candidate.tabbedSiblingWids, members.count > 1,
              !members.contains(active.wid) else { return false }
        return windows.contains {
            members.contains($0.wid) && !$0.isTabbed && ($0.isOrderedIn || hasGenuineSpace($0))
        }
    }

    /// Tabs of one window ARE the parent's frame, so a tab candidate must sit at the active tab's position EXACTLY.
    /// **No position tolerance here, ever** (`testNearbyButNotIdenticalPositionsIncompatible`,
    /// docs/window-tracking/tabs.md "Positions must match exactly"). When either position is unknown, or either is
    /// fullscreen, fall back to a title-only match. An existing tab link is respected so a stale position can't split
    /// an already-grouped pair: that bypass is what lets this test be exact.
    ///
    /// The link test looks one way only (does `b` list `a`?), which is sufficient, not sloppy: `tabbedSiblingWids` is
    /// projected from the group REGISTRY, so `b` lists `a` exactly when `a` lists `b`. If links ever stop coming from
    /// one registry entry, the test must become symmetric.
    static func positionsCompatible(_ a: TabWindow, _ b: TabWindow) -> Bool {
        if b.tabbedSiblingWids?.contains(a.wid) == true { return true }
        guard let pa = a.position, let pb = b.position, !a.isFullscreen, !b.isFullscreen else { return true }
        return samePosition(pa, pb)
    }

    /// The member a group shows: **the most recently FOCUSED member** that can be DRAWN. The derived `isTabbed` and
    /// the backfilled Spaces are circular, and read-order-sensitive exactly when several members look on-screen
    /// mid-switch (`testRepresentativePrefersTheMostRecentlyFocusedOnScreenMember`). A wrongly-tabbed focused window
    /// recovers this way (`testCoherentGroupThatLostItsVisibleRecoversViaTheFocusedMember`).
    ///
    /// The OS creates a new tab at 0×0 and sizes it ~640ms later, and until then it would be a tile of EMPTY PIXELS
    /// (`testGroupIsNotRepresentedByAnUnrenderableIncomingTab`). Falls back to the full set if NOTHING is presentable
    /// (a stale tile beats none).
    ///
    /// nil ONLY for an INCOHERENT group: members disagreeing on `tabbedSiblingWids` (a wid re-homed into a new group
    /// while the old group's members still list it). Forcing one of those visible would un-hide a background tab as a
    /// 2nd tile.
    static func groupRepresentative(_ members: [TabWindow]) -> CGWindowID? {
        let links = Set(members.map { Set($0.tabbedSiblingWids ?? []) })
        guard links.count == 1 else { return nil }
        let presentable = members.filter { isPresentable($0) }
        let candidates = presentable.isEmpty ? members : presentable
        return candidates.min { $0.lastFocusOrder < $1.lastFocusOrder }?.wid
    }

    /// Did the member that just joined a Space get DRAGGED OUT of its window (vs becoming its group's active tab)? The
    /// caller treats the join as a tab switch (`testReusedTabSwitchIsOneAtomicRepresentativeSwap`) and re-checks this
    /// verdict until it decides. Why in this order: docs/window-tracking/tabs.md "Dragging a tab out".
    /// - false: either side is fullscreen. Frames are unreliable there, and `membersThatLeftGroup` owns departures.
    /// - false: the joiner no longer genuinely holds a Space. It left again.
    /// - a recorded handover (`replacedWid`) decides: replacing the previous representative or a group member is a
    ///   switch (false), replacing anyone else is a drag-out (true).
    /// - true: the pairing window has elapsed and the joiner shares a Space with a previous representative that still
    ///   genuinely holds it. No leave came.
    /// - otherwise the frames decide, against the PREVIOUS representative, NOT the other members, whose stored frames
    ///   can be stale. nil: the joiner's frame isn't settled yet (0×0 for a beat), or it matches while the pairing
    ///   window is still open. false: same frame after that. true: it settled at a DIFFERENT frame.
    ///
    /// `groupMembers`: the joiner's group as it stands when the verdict is asked. The representative recorded at the
    /// join can be a background tab, because a group whose tabs all share one title ("Recents") is formed before the
    /// visible tab is matched. The joiner replaced that visible tab, so a replaced wid that is a member now is a
    /// switch too.
    static func dragOutVerdict(joiner: TabWindow, previousRepresentative: TabWindow,
                               groupMembers: Set<CGWindowID> = [], pairingWindowElapsed: Bool) -> Bool? {
        if joiner.isFullscreen || previousRepresentative.isFullscreen { return false }
        // A joiner no longer genuinely on a Space has left again: a quick switch back (A→B→A) makes it a
        // background tab, whose leave cleared its handover edge and whose borrowed Space would otherwise pass
        // for sharing the previous representative's (`testSwitchingAwayAndStraightBackIsNotADragOut`).
        if !hasGenuineSpace(joiner) { return false }
        // Both legs must stay ahead of the frame test below, which can only guess: a dragged-out tab starts at its
        // parent's frame, so dropping one back over its parent reads as a switch, and "same frame" also says stop
        // checking, with the window still in the group, hidden.
        if let replaced = joiner.replacedWid {
            return replaced != previousRepresentative.wid && !groupMembers.contains(replaced)
        }
        // The absence of a leave is only evidence once the pairing window has passed — before that the 1326
        // may simply be in flight (it is routinely the later of the two). The
        // caller owns that clock: `dragOutCheck` re-fires on a timer and knows how long it has been.
        // "Never left" needs a GENUINE Space: a switched-out tab is lent its group's Space by normalize, or
        // held, the moment its 1326 lands, and that annotation is not the tab still standing there.
        if pairingWindowElapsed, hasGenuineSpace(previousRepresentative),
           joiner.spaceIds.contains(where: { previousRepresentative.spaceIds.contains($0) }) {
            return true
        }
        guard isPresentable(joiner), joiner.position != nil,
              previousRepresentative.size != nil, previousRepresentative.position != nil else { return nil }
        let atTheSameFrame = sameFrame(joiner, previousRepresentative)
        // A dragged-out tab starts at its parent's frame, so "same frame" may only end the check once the
        // leg above has had its turn; until then it is undecided, and a real switch pairs its leave meanwhile
        // (`testASameFrameDragOutIsConfirmedOnceThePairingWindowElapses`).
        if atTheSameFrame && !pairingWindowElapsed { return nil }
        return !atTheSameFrame
    }

    /// Can this window be drawn as a tile? A window with no size, or a degenerate one, has no thumbnail to
    /// show, and the OS genuinely publishes a new tab at 0×0 before sizing it.
    static func isPresentable(_ window: TabWindow) -> Bool {
        isPresentable(window.size)
    }

    static func isPresentable(_ size: CGSize?) -> Bool {
        guard let size else { return false }
        return size.width > 0 && size.height > 0
    }

    /// Should a window that just left its LAST Space be held visible through the new-tab discovery gap? Gated on a
    /// REPLACEMENT SIGNAL, which distinguishes "something is coming to take over" from a plain background:
    /// - a recent `windowCreated`: a new tab being CREATED announces itself with an 811;
    /// - a recent UNTRACKED window joining the visible Space: Finder can mint a brand-new wid per tab SWITCH and emits
    ///   NO create for it (`testHoldsWhenAMintedTabSwitchAnnouncedItselfViaAnUntrackedSpaceJoin`).
    ///
    /// The timer lives in the adapter; this is the decision. See docs/window-tracking/tabs.md "Never without a tile:
    /// the hold".
    static func shouldHoldVisibleThroughDiscovery(isTabbed: Bool, becomesSpaceless: Bool,
                                                  hadRecentWindowCreate: Bool,
                                                  hadRecentUntrackedSpaceJoin: Bool) -> Bool {
        !isTabbed && becomesSpaceless && (hadRecentWindowCreate || hadRecentUntrackedSpaceJoin)
    }

    /// Should a held window be released? The moment something else can show: the incoming tab CLAIMED it (`isTabbed`,
    /// so the tab filter hides it regardless), or a replacement is ready to be drawn, or the safety cap is hit.
    ///
    /// **Every argument is observable state, deliberately.** Don't add a pending-discovery test
    /// (`!recentlyCreated.isEmpty`): that set is GLOBAL and it LEAKS, so every hold would run its 20s cap. See
    /// docs/window-tracking/tabs.md "Never without a tile: the hold".
    static func shouldReleaseHold(isTabbed: Bool, hasPresentableReplacement: Bool, attemptsExhausted: Bool) -> Bool {
        isTabbed || hasPresentableReplacement || attemptsExhausted
    }

    /// Is another window ready to take over the held tab's tile: same app, on-screen (holds a Space), un-tabbed,
    /// drawable, and at the held tab's own FRAME? Frame, not merely size: releasing because a DIFFERENT window has a
    /// tile would hide the held tab while its own group still had nothing to show.
    ///
    /// This also gives the timing for free: the OS publishes a new tab at 0×0 and sizes it to the parent's frame
    /// ~640ms later, so "at my frame and drawable" IS "ready to be shown". An incoming fullscreen tab whose
    /// `isFullscreen` still lags simply isn't ready yet.
    static func hasPresentableReplacement(for held: TabWindow, among windows: [TabWindow]) -> Bool {
        windows.contains { w in
            w.wid != held.wid && w.pid == held.pid && !w.isTabbed && !w.spaceIds.isEmpty
                && isPresentable(w) && sameFrame(w, held)
                // ...and NOT a window settled on a Space the held tab isn't on. In FULLSCREEN every window is
                // screen-sized at 0,0, so the frame proves nothing there, and an UNRELATED fullscreen window on
                // ANOTHER Space would release the hold early (`testAnotherFullscreenWindowIsNotAReplacement`).
                && !isSettledElsewhere(w, than: held)
        }
    }

    /// `w` is settled on a Space the held tab demonstrably does not belong to. The held tab's reference Space is its
    /// own if it still has one, ELSE THE SPACE IT JUST LEFT: a held tab is by definition one whose 1326 just landed,
    /// so its `spaceIds` is empty precisely when this question is asked
    /// (`testReplacementIsJudgedAgainstTheSpaceTheHeldTabJustLeft`).
    private static func isSettledElsewhere(_ w: TabWindow, than held: TabWindow) -> Bool {
        guard let space = settledSpace(w) else { return false }        // silence is not a verdict
        if !held.spaceIds.isEmpty { return !held.spaceIds.contains(space) }
        guard let left = held.lastLeftSpaceId else { return false }
        return space != left
    }

    /// Same rounded size AND position — the frame two tabs of one window necessarily share.
    private static func sameFrame(_ a: TabWindow, _ b: TabWindow) -> Bool {
        guard sizesMatch(a, b), let pa = a.position, let pb = b.position else { return false }
        return samePosition(pa, pb)
    }

    /// Is `member` a separate window the WindowServer is showing at another frame than `visible`? A tabbed
    /// window draws one tab at a time, at one frame, so such a member is not `visible`'s tab whatever the
    /// group links say. Links can be wrong: a background tab keeps the origin its window had when the tab was
    /// created, and that can be another window's origin now, so adoption can file it under that window
    /// (`testALinkToAWindowShownElsewhereIsNotFollowedIntoTheGroup`). Fullscreen frames are unreliable and
    /// stay undecided, as does a member with no known frame.
    static func isShownElsewhere(_ member: TabWindow, than visible: TabWindow) -> Bool {
        guard !member.isFullscreen, !visible.isFullscreen, member.isOrderedIn, hasGenuineSpace(member),
              member.position != nil, visible.position != nil else { return false }
        return !sameFrame(member, visible)
    }

    /// Which members have LEFT this group and must be unlinked: a member on a fullscreen Space the visible isn't on is
    /// its own fullscreen window (a dragged-out tab gets a new Space). AX exposes no tab titles for a fullscreen
    /// window, so nothing else can retire that stale link.
    ///
    /// FULLSCREEN-only, and never generalized to plain windows: a real background tab's `spaceIds` can be non-empty
    /// AND disjoint from its visible's (captured: `terminalVisibleWithForeignSpaceTabs`), and un-grouping on that
    /// explodes a live Terminal group into one tile per tab.
    static func membersThatLeftGroup(visible: TabWindow, members: [TabWindow]) -> [CGWindowID] {
        // Needs a visible that SETTLES on one Space — see the precondition on the invariant above. A member
        // that isn't settled is likewise no evidence that it left.
        guard visible.isFullscreen, let home = settledSpace(visible) else { return [] }
        return members.filter { m in
            m.wid != visible.wid && m.isFullscreen && settledSpace(m).map { $0 != home } ?? false
        }.map { $0.wid }
    }
}
