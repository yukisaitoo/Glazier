import Cocoa

/// Pure decision kernel for the searches by element id. `_AXUIElementGetWindow` returns the CONTAINING window's id for
/// a window's descendants too, and those often sit at a LOWER AXUIElementID than the window itself, so a scan that
/// stops at the first wid match hands admission a button or an outline, and the window vanishes from the switcher.
///
/// Gate on ROLE, not subrole: a real window's subrole is judged downstream by `WindowAdmissionResolver`, and filtering
/// by it here would drop apps with nonstandard trees. The caller reads the wid first, which is cheap, so the role read
/// costs IPC only on the elements of a requested window.
enum BruteForceWindowMatch {
    /// True iff `candidate` is the target's root window element: it owns the target wid AND its role is `AXWindow`.
    /// Both production callers have already matched the wid and pass it twice, so for them the role half is the whole
    /// check.
    static func isTargetWindowRoot(candidateWid: CGWindowID?, candidateRole: String?, targetWid: CGWindowID) -> Bool {
        candidateWid == targetWid && candidateRole == kAXWindowRole
    }

    /// WHOSE tab is this? The inactive-tab scan is run for ONE window's missing tabs and matches candidates on TITLE
    /// alone, which cannot tell two Finder windows browsing the same folders apart. The separating fact is where the
    /// candidate SITS: one parked exactly on another of this app's windows is that window's tab. Position only, not
    /// size, as in `TabGroupResolver.framePartitions`. See docs/window-tracking/tabs.md "Finding background tabs".
    ///
    /// Deliberately one-sided rather than "it must match the requester": after Merge All Windows the tabs keep their
    /// own cascade positions, which sit on top of nothing, so this rule waves them through.
    ///
    /// **A candidate is never its own blocker**, which is why the frames carry wids. The inventory's rows go stale in
    /// exactly the situation this gate runs in: a merge orders the absorbed windows out, and their rows keep the
    /// last-known `visible` bit until a full sweep. The candidate would be deferred to a window that no longer exists,
    /// never adopted, and its row never refreshed (measured live 2026-09-17: a 6-tab merge lost two tabs for good).
    static func isPlausibleInactiveTab(candidateWid: CGWindowID, candidate: CGRect, requester: CGRect?,
                                       otherWindowsOfApp: [(wid: CGWindowID, frame: CGRect)]) -> Bool {
        guard let requester else { return true }
        if samePosition(candidate, requester) { return true }
        return !otherWindowsOfApp.contains { $0.wid != candidateWid && samePosition(candidate, $0.frame) }
    }

    /// The tab bar's count when the inactive-tab scan has to match by window id, nil when titles work. Titles fail
    /// when the active window's own title is missing from its own tab bar: the app composes window titles from parts
    /// its tab titles lack (stock Terminal). An empty title is no evidence either way: a window's title is briefly
    /// empty while it is created. A title that differs for another reason (Finder set to show the full path) also
    /// lands here, which `inactiveTabsByWindowId`'s exact count keeps safe.
    static func windowIdTabCount(activeTitle: String, axTitles: [String]) -> Int? {
        axTitles.count > 1 && !activeTitle.isEmpty && !axTitles.contains(activeTitle) ? axTitles.count : nil
    }

    /// The untracked windows to adopt as `requester`'s inactive tabs, matched by window id from WindowServer rows of
    /// the requester's app (`appWindows`, tracked ones included). A background tab, measured on macOS 27 in Finder,
    /// TextEdit and Terminal, is ordered out, has Space-type mask 0, is not minimized, is a top-level window at the
    /// requester's level, and sits at its visible tab's position with its size. The mask rules out minimized windows,
    /// a hidden app's windows and windows on another Space. The size rule is for the screen-wide strips these apps
    /// keep at (0, 0).
    ///
    /// Look-alikes still exist, so the windows of that shape must be EXACTLY the tab bar's other `tabCount - 1` tabs,
    /// and no same-frame window may hold a Space. Otherwise none is adopted. Who they are, and why not "at most":
    /// docs/window-tracking/tabs.md "Finding background tabs".
    ///
    /// The requester must be on screen, windowed and not minimized. A hidden app's windows are all ordered out, and a
    /// fullscreen window's background tabs keep their old windowed frame.
    static func inactiveTabsByWindowId(requester: WsRawWindow, appWindows: [WsRawWindow], tracked: Set<CGWindowID>,
                                       tabCount: Int) -> [CGWindowID] {
        guard WsWindowState.isVisible(requester), !WsWindowState.isMinimized(requester),
              !WsWindowState.isFullscreen(requester) else { return [] }
        let sameFrame = appWindows.filter {
            $0.wid != requester.wid && $0.pid == requester.pid && $0.level == requester.level && $0.parentWid == 0
                && samePosition($0.bounds, requester.bounds) && sizeFits($0.bounds, requester.bounds)
        }
        let tabShaped = sameFrame.filter(isInTheStateOfAnInactiveTab)
        guard tabShaped.count == tabCount - 1, !sameFrame.contains(where: { $0.spaceTypeMask != 0 }) else { return [] }
        return tabShaped.map { $0.wid }.filter { !tracked.contains($0) }
    }

    /// Ordered out, not minimized and on no Space: what the WindowServer says of a background tab
    /// (docs/window-tracking/tabs.md), and not of a window on another Space or in the Dock.
    static func isInTheStateOfAnInactiveTab(_ row: WsRawWindow) -> Bool {
        !WsWindowState.isVisible(row) && !WsWindowState.isMinimized(row) && row.spaceTypeMask == 0
    }

    /// Rounded exact equality, the same test `TabGroupResolver.samePosition` applies — tabs of one window are
    /// at their parent's origin, so any offset means a different window.
    private static func samePosition(_ a: CGRect, _ b: CGRect) -> Bool {
        Int(a.origin.x.rounded()) == Int(b.origin.x.rounded()) && Int(a.origin.y.rounded()) == Int(b.origin.y.rounded())
    }

    /// How far a tab's height may differ from its visible tab's. Members drift by the tab bar's height when it
    /// resizes them (1049 vs 1021 in `testAdoptsATabWhoseHeightDriftedByTheTabBar`); their width does not.
    private static let tabBarHeightSlack: CGFloat = 40

    private static func sizeFits(_ a: CGRect, _ b: CGRect) -> Bool {
        Int(a.width.rounded()) == Int(b.width.rounded()) && abs(a.height - b.height) <= tabBarHeightSlack
    }
}
