import CoreGraphics
@testable import WindowTracking
import Foundation

/// One thing a user does. A `TestScenario` is a sequence of these; a test IS that sequence. Named to avoid
/// colliding with the app's trackpad "gestures".
enum TestUserAction: Equatable {
    case newWindow(pid: pid_t)
    case openTab(window: Int)                 // window: index into created order
    case switchTab(window: Int, tab: Int)
    case enterFullscreen(window: Int)
    case switchToSpace(window: Int)           // move to the Space `window` lives on (its own, if fullscreen)
    case switchDesktop                        // to the other desktop, which starts empty unless seeded
    case minimize(window: Int)
    case restoreFromDock(window: Int)         // click its tile in the Dock
    case show                                 // summon the switcher (the app's pre-show reconcile)
    var window: Int? {
        switch self {
        case .openTab(let w), .switchTab(let w, _), .enterFullscreen(let w), .switchToSpace(let w),
             .minimize(let w), .restoreFromDock(let w): return w
        case .newWindow, .switchDesktop, .show: return nil
        }
    }
}

/// What the apps and the OS do in a scenario, beside what the user does. The defaults are the normal case.
struct TestOsBehaviour {
    /// Every window and tab of every app shares ONE title. Finder names each window after the folder it shows, so equal
    /// titles are the norm, and a title is what `matchSiblings` claims a tab by.
    var duplicateTitles = false
    /// Switching to a tab REUSES its window. A live capture of eight windowed and fullscreen switches had each one
    /// announce itself as `added tracked#<wid> isTabbed=true`, the tab's own window joining the Space again. False is
    /// the rarer minted switch (`added untracked#<wid>`): the tab's window no longer exists, so a new wid comes with no
    /// create event and has to be discovered.
    var reusesTabWindows = true
    /// The FIRST tab opened in a window makes it grow by the tab bar. The outgoing tab keeps the frame it had, because a
    /// background tab gets no geometry event, so the two tabs of one window report DIFFERENT sizes for as long as the
    /// pair lives, and every clustering rule keys on size. Measured on macOS 26 with `SLSWindowQueryWindows`, one
    /// Terminal window and then New Tab: 757x547 alone, then 757x583 in front and 757x543 behind.
    var tabBarResizesWindow = false
    /// The WINDOW title holds more than the TAB title, so the two never match and `matchSiblings` names nobody. Stock
    /// Terminal does this (dumped on macOS 26): `"~/Documents — -zsh ▸ -zsh — 80×23"` as a window, `"~/Documents"` as a
    /// tab. Unlike `duplicateTitles`, which match, only too often.
    var composedWindowTitles = false
    /// Every window opens at ONE frame, as Terminal's do and as windows that fill the screen do. Otherwise each opens a
    /// step further, as macOS cascades them.
    var stacksWindows = false
    var preexisting = [PreexistingWindow]()

    /// A window that was there when Glazier started. The app sees no create, no Space join and no focus for it: only
    /// what can be read now, the tab bar and the frames, says anything about it.
    struct PreexistingWindow {
        var pid: pid_t
        var tabs = 1
        var isFullscreen = false
        /// Fullscreen only: do the background tabs wear the windowed frame from before? A tab keeps the frame it had
        /// when it was last active. The user switched tabs since the window went fullscreen (false), or did not (true),
        /// and then those tabs are in another size cluster than their own active tab.
        var tabsFrozenAtWindowedFrame = false
        /// Which of the two desktops it is on. The first is the one in front.
        var desktop = 0
    }
}

/// THE model of OS behavior: `[TestUserAction ⇒ OS events]`. It holds GROUND TRUTH — which windows are real,
/// which are tabs of one window, which tab is active, each window's frame/Space/fullscreen — and for each
/// action emits the WindowServer/AX event sequence Glazier would observe, as `TestReducerRunner.Step`s. It
/// performs NOTHING itself: `TestScenarioSimulator` drives the steps through the reducer, which lets the
/// same action be replayed under different event ORDERINGS (the interleaving fuzz).
///
/// Faithfulness is grounded in live captures (see docs/window-tracking/simulator.md): a tabbed window shows
/// ONE tile; its active tab holds the window's Space, background tabs are Space-less; switching tabs normally
/// reuses the incoming tab's own wid (a pure representative move), and with `TestOsBehaviour.reusesTabWindows` off, or for an
/// untracked tab, it MINTS a fresh wid and the prior wid LINGERS alive + AX-reachable (they accumulate); a
/// fullscreen window's tabs share ONE fullscreen Space; a `show` runs the app's pre-show reconcile (discover
/// untracked actives, adopt inactive tabs, AX-title read for windowed groups, authoritative Space re-query,
/// phantom pass).
struct TestInteractionModel {
    /// One real top-level window. Stable `identity` across tab churn (its wids change; the window doesn't).
    struct RealWindow {
        var identity: Int
        var pid: pid_t
        var size: CGSize
        var position: CGPoint
        var isFullscreen: Bool
        var isMinimized: Bool = false
        var space: UInt64
        var tabs: [Tab]
        var activeTab: Int
        var activeWid: CGWindowID { tabs[activeTab].wid }
        /// PRIOR wids of tabs re-minted on activation, each keeping its tab's title and FROZEN frame — alive
        /// + AX-reachable, so they accumulate. See the spec.
        var staleWids: [Tab] = []
        var allWids: [CGWindowID] { tabs.map { $0.wid } + staleWids.map { $0.wid } }
        private func tab(_ wid: CGWindowID) -> Tab? {
            tabs.first { $0.wid == wid } ?? staleWids.first { $0.wid == wid }
        }
        func title(of wid: CGWindowID) -> String? { tab(wid)?.title }
        /// The frame a wid's window actually has. Only the ACTIVE tab wears the window's current frame; every
        /// other tab is FROZEN at the frame it had when it was last active — which is why fullscreening a
        /// tabbed window leaves its background tabs at the old windowed size (the premise of the fullscreen
        /// mirror). One shared frame would make a fullscreen group span two frames.
        func frame(of wid: CGWindowID) -> (size: CGSize, position: CGPoint) {
            wid == activeWid ? (size, position) : (tab(wid).map { ($0.size, $0.position) } ?? (size, position))
        }
    }
    struct Tab {
        var title: String
        var wid: CGWindowID
        var tracked: Bool
        var size: CGSize
        var position: CGPoint
    }

    /// What one action produces: `ordered` steps happen synchronously in sequence (WS events, app/Space
    /// state); `readUnits` are the async read RESULTS (AX/CGS reads) that land afterwards and whose ORDER is
    /// free — the interleaving fuzz permutes them. Each unit is internally ordered (e.g. track then its
    /// discoveryLanded stay paired).
    struct ActionEvents {
        var ordered: [TestReducerRunner.Step] = []
        var readUnits: [[TestReducerRunner.Step]] = []
        /// Reads asked for by what `readUnits` land, so they come after all of them in any order.
        var followUpReads: [[TestReducerRunner.Step]] = []
        /// A Space transition is still in flight for this window (by IDENTITY, not wid) and settles during
        /// the NEXT action — BOUNDED cross-action interleaving. Only for genuinely slow OS work: a transition
        /// takes ~500ms, so it straddles whatever the user does next (live, a fullscreen window rejoined its
        /// Space after the show's title read had already landed). Deliberately one action deep —
        /// deferring everything is unfaithful (a discovery lands in ~ms) and produces false failures.
        ///
        /// The settle STEPS are built when it fires, not here, because the window's visible wid can change in
        /// between: open a tab mid-transition and the Space settles onto the NEW tab. Pre-built steps would
        /// re-add the tab that has since backgrounded, leaving the group showing the previous tab.
        var settlingWindow: Int?
        /// A MINTED tab switch: its handover stays join-first under every `HandoverOrder` (see there).
        var isMintedHandover = false
    }

    /// The suffix a composed window title carries and its tab title does not.
    static let windowTitleSuffix = " — -zsh — 80×25"

    /// How much the window grows when its tab bar appears. The exact number is not load-bearing (the rules
    /// compare sizes for equality, never by how far apart they are), only that it is non-zero.
    static let tabBarHeight: CGFloat = 40

    let os: TestOsBehaviour

    /// Seeds the windows that were there before the app started (`PreexistingWindow`).
    init(_ os: TestOsBehaviour = TestOsBehaviour()) {
        self.os = os
        seed(os.preexisting)
    }

    /// Can this window's tabs be read? Windowed: yes. FULLSCREEN: no — `AXUIElement.tabGroupObservation` reads
    /// direct children only, deliberately, so fullscreen grouping is geometry's job. Not because a fullscreen
    /// tab group is unreadable: a live probe showed a fullscreen window exposes the same AXTabGroup with the
    /// same tab buttons and titles, nested one level deeper (`AXWindow/AXGroup/AXTabGroup`). It is not
    /// descended to because only SOME apps expose it that way, and modelling an app-dependent read would grade
    /// downstream changes against a world Glazier does not live in.
    private func tabsReadable(_ w: RealWindow) -> Bool { !w.isFullscreen }

    /// The `AXTabGroup` element the OS hands out for this window's group. Modelled as the window's own
    /// identity because that is exactly what it is: one element per logical window, the same one from every
    /// tab of it, for as long as the group lives. nil under the same conditions the shell reads nil (no tab
    /// bar, or a fullscreen bar `tabGroupObservation` does not reach), so the model never hands the reducer an
    /// identity the real read could not have supplied.
    private func tabGroupToken(_ w: RealWindow) -> TabGroupToken? {
        w.tabs.count > 1 && tabsReadable(w) ? TabGroupToken(w.identity) : nil
    }

    private(set) var world = [RealWindow]()
    private var createdIdentities = [Int]()
    private var nextWid: CGWindowID = 1000
    private var nextIdentity = 1
    private var nextSpace: UInt64 = 100
    private var now: TimeInterval = 1.0
    static let desktops: [UInt64] = [1, 2]
    /// The desktop in front, or the one last in front while a fullscreen Space is.
    private var currentDesktop = Self.desktops[0]
    private var currentVisibleSpace = Self.desktops[0]

    private let sharedTitle = "lwouis"
    /// The window (by identity) whose Space transition is in flight. CGS does NOT list a transitioning
    /// window on its Space — that is WHY it reads as Space-less — so the authoritative re-query and the
    /// phantom pass must both omit it, or the model heals the transient it is supposed to expose.
    private var transitioningIdentities = Set<Int>()

    /// EVERY wid of the transitioning window. It is the WINDOW that is moving, so none of its wids is
    /// drawable meanwhile — including a tab opened mid-transition, and the tab that just backgrounded to make
    /// room for it.
    var windowsInSpaceTransition: Set<CGWindowID> {
        Set(world.filter { transitioningIdentities.contains($0.identity) }.flatMap { $0.allWids })
    }

    /// Fire ONE pending transition's settle: the window rejoins its Space and is ordered in — as whichever tab is active NOW —
    /// and the transition ends. Called by the driver at the end of the straddled action, never earlier:
    /// ending it sooner would model a transition that finished before it finished, and the window would be
    /// expected to draw during the gap it is by definition absent from.
    mutating func spaceTransitionSettleSteps(for id: Int) -> [TestReducerRunner.Step] {
        transitioningIdentities.remove(id)
        guard let w = world.first(where: { $0.identity == id }) else { return [] }
        let join = TestReducerRunner.Step.input(.spaceMembershipChanged(wid: w.activeWid, spaceId: w.space, added: true,
                                                                        now: tick(), inSpaceTransition: false))
        guard w.space == currentVisibleSpace else { return [join] }
        return [join, .input(.windowOrderedIn(wid: w.activeWid, now: tick(), inSpaceTransition: false))]
    }

    /// Tabs that just backgrounded and so may be HELD visible through the incoming tab's discovery gap, by
    /// window identity. The app schedules a `holdReleaseCheck` to end each hold once the replacement lands;
    /// without modelling that follow-up every hold stays armed for the rest of the scenario, and a held tab
    /// keeps a borrowed Space, so the authoritative Space re-query can never wipe anything — which masks the
    /// tile-vanish races. Keyed by window because only the window's OWN replacement ends its hold: a check
    /// landing before it re-schedules, and the model never fires the re-scheduled one.
    private var pendingHoldReleaseWids = [Int: [CGWindowID]]()

    /// The cold start: windows the app never saw being built, seeded without one event.
    /// - Every tab is UNTRACKED. The first `show` discovers the active ones and the next adopts the inactive tabs of
    ///   windowed windows (see `show`), so a cold-start scenario needs two.
    /// - The LAST tab is active, since that is where opening tabs leaves you.
    /// - The user looks at the first desktop, as after a login. A test that wants to start inside a fullscreen Space
    ///   opens with `.switchToSpace(window:)`.
    private mutating func seed(_ windows: [TestOsBehaviour.PreexistingWindow]) {
        for w in windows {
            let identity = nextIdentity; nextIdentity += 1
            let windowedSize = Self.windowedSize
            let windowedPosition = nextWindowPosition
            let size = w.isFullscreen ? Self.fullscreenSize : windowedSize
            let position = w.isFullscreen ? .zero : windowedPosition
            let backgroundSize = w.tabsFrozenAtWindowedFrame ? windowedSize : size
            let backgroundPosition = w.tabsFrozenAtWindowedFrame ? windowedPosition : position
            var tabs = [Tab]()
            for t in 0..<max(1, w.tabs) {
                let wid = newWid()
                let title = os.duplicateTitles ? sharedTitle : (t == 0 ? "w\(identity)" : "t\(wid)")
                let active = t == max(1, w.tabs) - 1
                tabs.append(Tab(title: title, wid: wid, tracked: false,
                    size: active ? size : backgroundSize, position: active ? position : backgroundPosition))
            }
            var space = Self.desktops[w.desktop]
            if w.isFullscreen { space = nextSpace; nextSpace += 1 }
            world.append(RealWindow(identity: identity, pid: w.pid, size: size, position: position,
                isFullscreen: w.isFullscreen, space: space, tabs: tabs, activeTab: tabs.count - 1))
            createdIdentities.append(identity)
        }
    }

    private static let windowedSize = CGSize(width: 900, height: 600)
    private static let fullscreenSize = CGSize(width: 1440, height: 900)
    private var nextWindowPosition: CGPoint {
        os.stacksWindows ? .zero : CGPoint(x: 40 * createdIdentities.count, y: 30 * createdIdentities.count)
    }
    private mutating func tick() -> TimeInterval { now += 0.01; return now }
    private mutating func newWid() -> CGWindowID { defer { nextWid += 1 }; return nextWid }
    private func index(ofWindow i: Int) -> Int? {
        guard i >= 0, i < createdIdentities.count else { return nil }
        return world.firstIndex { $0.identity == createdIdentities[i] }
    }

    /// One window's WindowServer snapshot, as the batched query would report it.
    private func wsSnapshot(_ wi: Int, isMinimized: Bool) -> WsWindowSnapshot {
        let w = world[wi]
        return WsWindowSnapshot(wid: w.activeWid, position: w.position, size: w.size,
            isFullscreen: w.isFullscreen, isVisible: !isMinimized, isMinimized: isMinimized)
    }

    /// The user is in this window: its app is in front, and names the window as focused. A window the app does not know
    /// yet is named to nobody.
    private mutating func focusSteps(_ w: RealWindow) -> [TestReducerRunner.Step] {
        guard w.tabs[w.activeTab].tracked else { return [.setFrontmost(pid: w.pid)] }
        return [.setFrontmost(pid: w.pid), .input(.attentionCommitted(wid: w.activeWid, observed: w.activeWid, at: tick()))]
    }

    /// Another Space comes in front. The windows of the one that goes are ordered out and those of the one that comes
    /// are ordered in, ahead of the news that the Space changed and with no transition flag up yet: measured on entering
    /// and leaving fullscreen (`testLeavingFullscreenDoesNotRefrontTheAppsOtherWindows`). `moving` changes Space itself,
    /// so its own steps say when it is on screen.
    private mutating func bringSpaceInFront(_ space: UInt64, moving: CGWindowID? = nil) -> [TestReducerRunner.Step] {
        guard space != currentVisibleSpace else { return [] }
        func drawn(on space: UInt64) -> [CGWindowID] {
            world.filter { $0.space == space && !$0.isMinimized && $0.tabs[$0.activeTab].tracked && $0.activeWid != moving }.map(\.activeWid)
        }
        let leaving = drawn(on: currentVisibleSpace), arriving = drawn(on: space)
        currentVisibleSpace = space
        if Self.desktops.contains(space) { currentDesktop = space }
        return leaving.map { .input(.windowOrderedOut(wid: $0, inSpaceTransition: false)) }
            + arriving.map { .input(.windowOrderedIn(wid: $0, now: tick(), inSpaceTransition: false)) }
            + [.setSpaces(visible: [space])]
    }

    // MARK: - the one entry point

    mutating func apply(_ action: TestUserAction) -> ActionEvents {
        // A beat between user actions. Events WITHIN an action are milliseconds apart; separate actions are
        // seconds apart, and the reducer's recency windows (`hadRecentWindowCreate`, 0.5s) are keyed off that
        // difference. Without the gap every scenario runs inside one creation window, so holds stay armed
        // that real usage would have released — and a held window is exempted from claims, which silently
        // hides the very races these scenarios exist to catch.
        now += 1.0
        switch action {
        case .newWindow(let pid): return newWindow(pid: pid)
        case .openTab(let w): return openTab(window: w)
        case .switchTab(let w, let t): return switchTab(window: w, toIndex: t)
        case .enterFullscreen(let w): return enterFullscreen(window: w)
        case .switchToSpace(let w): return switchToSpace(window: w)
        case .switchDesktop: return switchDesktop()
        case .minimize(let w): return minimize(window: w)
        case .restoreFromDock(let w): return restoreFromDock(window: w)
        case .show: return show()
        }
    }

    // MARK: - per-action event emission

    /// Minimizing emits ONE WindowServer event — an order-out — because the OS has no minimize notification.
    /// The window keeps its Space (a minimized window is still listed on the Space it belongs to; the
    /// reporter's capture shows `sp[1]` throughout), so what makes it minimized in the model is the
    /// WindowServer state read the order-out queues, landing as its own unit.
    private mutating func minimize(window: Int) -> ActionEvents {
        guard let wi = index(ofWindow: window), !world[wi].isMinimized else { return ActionEvents() }
        world[wi].isMinimized = true
        let wid = world[wi].activeWid
        var e = ActionEvents()
        e.ordered = [.input(.windowOrderedOut(wid: wid, inSpaceTransition: false))]
        // A read UNIT: it lands asynchronously and the fuzz may deliver it late, but unlike an AX read, the
        // app cannot hold it up.
        e.readUnits = [[.input(.windowServerStateRead([wsSnapshot(wi, isMinimized: true)]))]]
        return e
    }

    /// Restoring from the Dock, with the ONE property that makes it different from every other way back on
    /// screen: **the state read that follows answers STALE**. Measured live (macOS 26, 8/8, Finder and
    /// Chrome): the Dock press emits the order-in within ~30ms, while the app keeps reporting
    /// `kAXMinimized = true` for ~530ms and the WindowServer's own minimized bit clears only when the Dock
    /// animation ends (~644ms). So the read unit below carries `true` — about a window the WindowServer has
    /// already put back on screen — and any handling that simply believes it re-strands the window. Emitting
    /// `false` here instead would model the AX-driven restore (`AXUIElementSetAttributeValue`, ~35ms of lag),
    /// a path that stays green while the Dock one is broken.
    ///
    /// The restore also ACTIVATES the app. That is ambient state (`focusSteps`), not an `appActivated` input:
    /// when the app was already frontmost — the reporter's case — macOS emits nothing else at all, and the
    /// order-in is the whole of what Glazier hears.
    private mutating func restoreFromDock(window: Int) -> ActionEvents {
        guard let wi = index(ofWindow: window), world[wi].isMinimized else { return ActionEvents() }
        world[wi].isMinimized = false
        let wid = world[wi].activeWid
        var e = ActionEvents()
        e.ordered = focusSteps(world[wi])
            + [.input(.windowOrderedIn(wid: wid, now: tick(), inSpaceTransition: false))]
        e.readUnits = [[.input(.windowServerStateRead([wsSnapshot(wi, isMinimized: true)]))]]
        return e
    }

    private mutating func newWindow(pid: pid_t) -> ActionEvents {
        let wid = newWid()
        let identity = nextIdentity; nextIdentity += 1
        let title = os.duplicateTitles ? sharedTitle : "w\(identity)"
        let size = Self.windowedSize
        let position = nextWindowPosition
        world.append(RealWindow(identity: identity, pid: pid, size: size, position: position,
            isFullscreen: false, space: currentDesktop,
            tabs: [Tab(title: title, wid: wid, tracked: true, size: size, position: position)], activeTab: 0))
        createdIdentities.append(identity)
        var e = ActionEvents()
        // A new window opens on a DESKTOP, and macOS takes you there. Otherwise every later action on that window would
        // happen on a Space the user wasn't viewing, and the untracked-join signals (focus promotion, hold, group
        // inheritance) only arm on a VISIBLE Space.
        e.ordered = bringSpaceInFront(currentDesktop, moving: wid) + [.setFrontmost(pid: pid)] + [.input(.windowCreated(wid: wid, now: tick(), inSpaceTransition: false))]
        e.readUnits = [[.track(trackedWindow(identity: identity, wid: wid, spaceIds: [currentDesktop])),
                        .input(.discoveryLanded(wid: wid, accepted: true, newlyTracked: true,
                            adoptedAsInactiveTab: false, queriedSpaceIds: [currentDesktop], isOrderedIn: true,
                            tabTitles: nil, tabGroupToken: nil))]]
        e.ordered.append(.input(.windowFocused(wid: wid, now: tick())))
        return e
    }

    private mutating func openTab(window: Int) -> ActionEvents {
        guard let wi = index(ofWindow: window) else { return ActionEvents() }
        let click = focusSteps(world[wi])
        let oldWid = world[wi].activeWid
        let space = world[wi].space
        let wid = newWid()
        let identity = world[wi].identity
        // The tabs that earlier minted switches left held are covered by this one's discovery too.
        let displaced = (pendingHoldReleaseWids.removeValue(forKey: identity) ?? []) + [oldWid]
        // The tab bar appears with the SECOND tab, growing the window. The existing tab keeps its own stored
        // frame (it is about to be background, and background tabs get no geometry event), so the pair now
        // disagrees on size — see `tabBarResizesWindow`.
        // NOT in fullscreen: that window is already screen-sized and cannot grow, so the tab bar takes its
        // room from the CONTENT instead. Growing it there is unfaithful: a fullscreen window and its own new
        // tab would land in different size clusters, and the window would show two tiles.
        if os.tabBarResizesWindow && world[wi].tabs.count == 1 && !world[wi].isFullscreen {
            world[wi].size.height += Self.tabBarHeight
        }
        world[wi].tabs.append(Tab(title: os.duplicateTitles ? sharedTitle : "t\(wid)", wid: wid, tracked: true,
            size: world[wi].size, position: world[wi].position))
        world[wi].activeTab = world[wi].tabs.count - 1
        var e = ActionEvents()
        // The real order, from a live capture: the new tab is CREATED, then JOINS the Space, and only
        // then does the tab it replaced LEAVE it. The join is the half of the handover that names the
        // successor; without it nothing can pair the incoming tab with the outgoing one.
        e.ordered = click
            + [.input(.windowCreated(wid: wid, now: tick(), inSpaceTransition: false)),
               .input(.spaceMembershipChanged(wid: wid, spaceId: space, added: true, now: tick(), inSpaceTransition: false)),
               // The outgoing tab goes OFF SCREEN before it leaves the Space. Measured on macOS 26 with a
               // per-window notification probe over a real tab group: `1325(incoming) → 816(outgoing) →
               // 1326(outgoing) → 815(incoming)` on a switch, and `811 → 816 → 816 → 1326 → 1326` on Merge
               // All Windows. Without the 816 a modelled background tab looks still drawn, and being off
               // screen is the one fact that separates a tab from a real window we lost the Space of.
               .input(.windowOrderedOut(wid: oldWid, inSpaceTransition: false)),
               .input(.spaceMembershipChanged(wid: oldWid, spaceId: space, added: false, now: tick(), inSpaceTransition: false))]
        e.readUnits = [[.track(trackedWindow(identity: identity, wid: wid, spaceIds: [space])),
                        .input(.discoveryLanded(wid: wid, accepted: true, newlyTracked: true,
                            adoptedAsInactiveTab: false, queriedSpaceIds: [space],
                            isOrderedIn: true, tabTitles: world[wi].tabs.map { $0.title },
                            tabGroupToken: tabGroupToken(world[wi])))]
                        // the replacement landed, so the hold on the tab it displaced ends
                        + displaced.map { .input(.holdReleaseCheck(wid: $0, attempt: 0)) }]
        return e
    }

    private mutating func switchTab(window: Int, toIndex: Int) -> ActionEvents {
        guard let wi = index(ofWindow: window),
              toIndex >= 0, toIndex < world[wi].tabs.count, toIndex != world[wi].activeTab else { return ActionEvents() }
        let click = focusSteps(world[wi])
        let space = world[wi].space
        let outgoingWid = world[wi].activeWid
        let incoming = world[wi].tabs[toIndex]
        let reuse = os.reusesTabWindows && incoming.tracked
        var staleLeavingSpace: CGWindowID?
        let incomingWid: CGWindowID
        if reuse {
            incomingWid = incoming.wid                  // the tab's own window rejoins the Space, still tracked
        } else {
            world[wi].staleWids.append(incoming)        // re-created; the old wid lingers alive, frame frozen
            // The replaced wid is no longer a visible window, so CGS stops listing it on the Space (live
            // probes of these accumulated wids all came back empty). Leaving it on the Space lets a pile of
            // stale wids keep a GENUINE membership forever, form their own group, and stand as a second tile
            // for a window that has one.
            staleLeavingSpace = incoming.wid
            incomingWid = newWid()
            world[wi].tabs[toIndex].wid = incomingWid
            world[wi].tabs[toIndex].tracked = false     // untracked until the next show discovers it
        }
        world[wi].tabs[toIndex].size = world[wi].size          // the incoming tab is drawn at the window's frame
        world[wi].tabs[toIndex].position = world[wi].position
        world[wi].activeTab = toIndex
        // A minted incoming leaves a discovery gap, and the hold that bridges it is released once the
        // discovery lands. A reused one is tracked already, so its join is not the untracked one that arms it.
        if !reuse { pendingHoldReleaseWids[world[wi].identity, default: []].append(outgoingWid) }
        var e = ActionEvents()
        // the incoming joins the visible Space, the outgoing leaves. A MINTED incoming is untracked and gets
        // discovered at the next show (fullscreen has no readable AXTabGroup; windowed is re-read there); a
        // REUSED one is already tracked, so the switch is nothing but a representative move.
        e.ordered = click
            + (staleLeavingSpace.map {
                [TestReducerRunner.Step.input(.spaceMembershipChanged(wid: $0, spaceId: space, added: false,
                    now: tick(), inSpaceTransition: false))] } ?? [])
            + [.input(.spaceMembershipChanged(wid: incomingWid, spaceId: space, added: true, now: tick(), inSpaceTransition: false)),
               .input(.windowOrderedOut(wid: outgoingWid, inSpaceTransition: false)),   // see `openTab`
               .input(.spaceMembershipChanged(wid: outgoingWid, spaceId: space, added: false, now: tick(), inSpaceTransition: false))]
        e.isMintedHandover = !reuse
        if reuse {
            // The incoming tab's 815 comes last (see `openTab`). A minted one is untracked, so its own 815 reaches no
            // window, and its discovery carries the bit instead.
            e.ordered.append(.input(.windowOrderedIn(wid: incomingWid, now: tick(), inSpaceTransition: false)))
            // The switch's frames are re-queried, and the drag-out verdict fires later (same frame ⇒ a tab switch).
            // The app asks about the outgoing tab too. Its answer is left out: what the WindowServer says of a tab
            // that has just backgrounded in a fullscreen window is not measured.
            e.readUnits = [[.input(.windowServerStateRead([wsSnapshot(wi, isMinimized: false)])),
                            .input(.dragOutCheck(wid: incomingWid, previousRepWid: outgoingWid, attempt: 0))]]
        }
        return e
    }

    private mutating func enterFullscreen(window: Int) -> ActionEvents {
        guard let wi = index(ofWindow: window) else { return ActionEvents() }
        let space = nextSpace; nextSpace += 1
        let desktop = world[wi].space
        var e = ActionEvents()
        e.ordered = bringSpaceInFront(space, moving: world[wi].activeWid)
        world[wi].isFullscreen = true
        world[wi].space = space
        world[wi].size = Self.fullscreenSize
        world[wi].position = .zero
        world[wi].tabs[world[wi].activeTab].size = world[wi].size
        world[wi].tabs[world[wi].activeTab].position = world[wi].position
        let activeWid = world[wi].activeWid
        e.ordered += focusSteps(world[wi])
            + [.input(.windowServerStateRead([wsSnapshot(wi, isMinimized: false)])),
               .input(.spaceMembershipChanged(wid: activeWid, spaceId: space, added: true, now: tick(), inSpaceTransition: false)),
               .input(.spaceMembershipChanged(wid: activeWid, spaceId: desktop, added: false, now: tick(), inSpaceTransition: false))]
        return e
    }

    /// Move to the Space `window` lives on. The transition is NOISY and SLOW: the target's active wid drops
    /// its Space membership as the animation starts and only rejoins once it settles — so mid-transition the
    /// window is transiently Space-less, which reads exactly like a backgrounded tab. The rejoin is the settle
    /// (`ActionEvents.settlingWindow`, fired by `spaceTransitionSettleSteps`) and lands during the NEXT action,
    /// because that straddle is the whole point: a windowed group's title
    /// read landing inside the gap can annex the Space-less FULLSCREEN window
    /// (`testWindowedGroupNeverAnnexesAFullscreenWindowDuringASpaceSwitch`).
    private mutating func switchToSpace(window: Int) -> ActionEvents {
        guard let wi = index(ofWindow: window) else { return ActionEvents() }
        let space = world[wi].space
        let activeWid = world[wi].activeWid
        var e = ActionEvents()
        // Already on that Space? Then there is no transition at all — the OS emits no Space membership
        // churn, it just focuses the window. Emitting a transition anyway would make the window look like it
        // briefly left the Space it was sitting on, which reads as a vanished tile.
        guard space != currentVisibleSpace else {
            e.ordered = focusSteps(world[wi]) + [.input(.windowFocused(wid: activeWid, now: tick()))]
            return e
        }
        // Only a FULLSCREEN target goes transiently Space-less. Its Space is a separate one being animated
        // forward. Switching to a DESKTOP moves nothing: its windows sit still and only the viewport changes.
        // Emitting the transient for them would claim a live window left its Space, and the app would rightly hide it.
        guard world[wi].isFullscreen else {
            e.ordered = bringSpaceInFront(space)
                + focusSteps(world[wi]) + [.input(.windowFocused(wid: activeWid, now: tick()))]
            return e
        }
        transitioningIdentities.insert(world[wi].identity)
        e.ordered = [.input(.spaceMembershipChanged(wid: activeWid, spaceId: space, added: false,
                now: tick(), inSpaceTransition: false))]
            + bringSpaceInFront(space, moving: activeWid)
            + focusSteps(world[wi])
        e.ordered.append(.input(.windowFocused(wid: activeWid, now: tick())))
        e.settlingWindow = world[wi].identity
        return e
    }

    /// To the other desktop. macOS focuses a window there, and with none the front app stays in front.
    private mutating func switchDesktop() -> ActionEvents {
        let desktop = Self.desktops.first { $0 != currentDesktop }!
        var e = ActionEvents()
        e.ordered = bringSpaceInFront(desktop)
        if let w = world.last(where: { $0.space == desktop && !$0.isMinimized }) {
            e.ordered += focusSteps(w) + [.input(.windowFocused(wid: w.activeWid, now: tick()))]
        }
        return e
    }

    private func tabRead(_ w: RealWindow) -> TestReducerRunner.Step {
        .input(.titleAndTabsRead(wid: w.activeWid, tabTitles: w.tabs.map(\.title), tabGroupToken: tabGroupToken(w),
                                 reconcileTabs: true, changedSoFar: false))
    }

    /// The tabs of a window whose titles name none of them are found by the windows at its frame
    /// (`BruteForceWindowMatch.inactiveTabsByWindowId`), and that scan takes none when another window of the app has that
    /// frame too.
    private func canFindTabs(_ w: RealWindow) -> Bool {
        guard os.composedWindowTitles else { return true }
        return !world.contains { other in
            other.identity != w.identity && other.pid == w.pid && other.allWids.contains { other.frame(of: $0).position == w.position }
        }
    }

    /// The app's pre-show reconcile — emitted entirely as read UNITS, whose landing order is what the fuzz
    /// varies (e.g. a Space re-query landing before vs after a title read).
    private mutating func show() -> ActionEvents {
        var e = ActionEvents()
        // Which actives Glazier knows about is snapshotted HERE, before any of this show's discoveries land:
        // every read below is ISSUED now and lands later, in whatever order. Reading tracked-ness as the
        // event list is built would let the Space re-query name a wid the show itself is still discovering,
        // so the group would never look lost and the minted-switch gap would go untested.
        let trackedActives = Set(world.filter { $0.tabs[$0.activeTab].tracked }.map { $0.activeWid })
        // The wids `syncSpacesState` captures for its per-window backfill: every window Glazier tracks AT THIS
        // MOMENT — background tabs and stale wids included, since the app asks about its whole list. Snapshot
        // it here with `trackedActives`, for the same reason: a window this show is still discovering was
        // never asked about, so the answer must say nothing about it (`.spacesSynced`'s `queried`).
        let queriedWids = Set(world.flatMap { w in (w.tabs + w.staleWids).filter { $0.tracked }.map { $0.wid } })
        // discover untracked ACTIVE tabs (the incoming active minted on a switch). A background tab or stale wid
        // that was tracked while active REMAINS tracked (Space-less, retained by Finder), and reconcile folds it.
        // A background tab that never was is adopted by the loop below.
        for i in world.indices {
            let active = world[i].tabs[world[i].activeTab]
            if !active.tracked {
                world[i].tabs[world[i].activeTab].tracked = true
                e.readUnits.append([.setFrontmost(pid: world[i].pid)]
                    + [.track(trackedWindow(identity: world[i].identity, wid: active.wid, spaceIds: [world[i].space])),
                       .input(.discoveryLanded(wid: active.wid, accepted: true, newlyTracked: true,
                           adoptedAsInactiveTab: false, queriedSpaceIds: [world[i].space],
                           isOrderedIn: world[i].space == currentVisibleSpace && !world[i].isMinimized,
                           tabTitles: tabsReadable(world[i]) ? world[i].tabs.map { $0.title } : nil,
                           tabGroupToken: tabGroupToken(world[i])))]
                    // the tabs this discovery replaced can stop being held
                    + (pendingHoldReleaseWids.removeValue(forKey: world[i].identity) ?? [])
                        .map { .input(.holdReleaseCheck(wid: $0, attempt: 0)) })
            }
        }
        // brute-force AX adoption of INACTIVE tabs Glazier never tracked (you switched away from a tab before
        // it was ever discovered). An inactive tab is in no per-Space CGS list, so it arrives Space-LESS.
        // `adoptedAsInactiveTab` is the contract that says "this is a known BACKGROUND tab, not the brand-new active".
        // ...but ONLY for a window whose ACTIVE tab was already tracked when this show began. The adoption is
        // not a free-standing scan: `InactiveTabDiscovery.scan` is driven by `untrackedTitles`, which
        // comes out of `matchSiblings`, which needs the active tracked and its AXTabGroup read. So a window
        // discovered by THIS show cannot also have its inactive tabs adopted by it — they arrive in a later
        // pass. Without this gate the read units can land an adoption BEFORE the discovery it depends on, and
        // at cold start (where every active is untracked) that unreachable interleaving makes a background
        // tab the group's representative and hides the genuine active.
        // The scan starts from tab titles, so a fullscreen window never has one (`tabsReadable`).
        var adoptingPids = Set<pid_t>()
        for i in world.indices where trackedActives.contains(world[i].activeWid) && tabsReadable(world[i]) && canFindTabs(world[i]) {
            for t in world[i].tabs.indices where t != world[i].activeTab && !world[i].tabs[t].tracked {
                world[i].tabs[t].tracked = true
                let wid = world[i].tabs[t].wid
                e.readUnits.append([.track(trackedWindow(identity: world[i].identity, wid: wid,
                        spaceIds: [], isAdopted: true)),
                    .input(.discoveryLanded(wid: wid, accepted: true, newlyTracked: true,
                        adoptedAsInactiveTab: true, queriedSpaceIds: [], isOrderedIn: false,
                        tabTitles: nil, tabGroupToken: nil))])
                adoptingPids.insert(world[i].pid)
            }
        }
        // Each adoption has the app read the tab bar of every window that app has, on any desktop
        // (`WindowEventReducer.reconcileTabsForAppEffects`).
        e.followUpReads = world.filter {
            adoptingPids.contains($0.pid) && tabsReadable($0) && $0.tabs.count > 1 && trackedActives.contains($0.activeWid)
        }.map { [tabRead($0)] }
        // The active tab's AXTabGroup read, WINDOWED ONLY (see `tabsReadable`).
        for w in world where w.tabs.count > 1 && tabsReadable(w) { e.readUnits.append([tabRead(w)]) }
        // authoritative Space re-query: a tracked active tab → its Space, every other tracked wid → `[]`, which is
        // what the per-window backfill in `syncSpacesState` answers for a tab on no Space.
        // An UNTRACKED minted active is not asked about, so its group is answered `[]` throughout: CGS lists the
        // background tabs on no Space, and the outgoing rep just genuinely left. That is how the re-query can wipe
        // a whole group mid-switch, between the minted wid's Space-join and its discovery
        // (`testMintedTabSwitchDoesNotDropTheTileWhileDiscoveryIsInFlight`).
        // The active tab of a window mid-transition is left unanswered: what the per-window query says of it then
        // is not measured.
        var spaceMap = [CGWindowID: [UInt64]]()
        let transitioning = windowsInSpaceTransition
        for wid in queriedWids { spaceMap[wid] = [] }
        for w in world where trackedActives.contains(w.activeWid) {
            spaceMap[w.activeWid] = transitioning.contains(w.activeWid) ? nil : [w.space]
        }
        if !spaceMap.isEmpty {
            // `placedByWindowServer` is empty: in the model the two OS reads never contradict each other, so
            // every unplaced wid is a confirmed empty. The contradiction is a live-OS anomaly with no
            // capture to model it — inventing one would grade changes against a world we have not observed.
            e.readUnits.append([.input(.spacesSynced(windowToSpaces: spaceMap, queried: queriedWids,
                answered: Set(spaceMap.keys), placedByWindowServer: [], topologyChanged: false))])
        }
        // phantom pass: active tabs on the visible Space are VISIBLE; every wid is in ALL (Finder retains
        // the windows). The order of THIS vs the title/sync reads is a race the interleaving fuzz varies.
        // ...and a MINIMIZED window is on no screen, so CGS does not list it as visible — while still
        // listing it in ALL. That asymmetry is what makes minimized windows look phantom to the naive rule,
        // and why `PhantomWindowDetector` exempts them explicitly.
        let visible = Set(world.filter { $0.space == currentVisibleSpace && !$0.isMinimized }.map { $0.activeWid })
            .subtracting(transitioning)
        let all = Set(world.flatMap { $0.allWids })
        e.readUnits.append([.input(.cgsWindowListsRead(visible: visible, all: all,
            queried: queriedWids))])
        // the switcher captures what it is showing; the pixels land after the reads that decided the layout
        e.readUnits.append(world.map { .thumbnailCaptured(wid: $0.activeWid) })
        return e
    }

    // MARK: - projection

    private func trackedWindow(identity: Int, wid: CGWindowID, spaceIds: [UInt64],
                               isAdopted: Bool = false) -> TrackedWindow {
        let w = world.first { $0.identity == identity }!
        // The WINDOW title, which is what discovery records. With `composedWindowTitles` it carries a suffix
        // the AX TAB title does not, so the two can never be compared successfully — see that flag.
        let tabTitle = w.title(of: wid) ?? w.tabs[w.activeTab].title
        let title = os.composedWindowTitles ? tabTitle + Self.windowTitleSuffix : tabTitle
        let frame = w.frame(of: wid)
        return TrackedWindow(id: "wid-\(wid)", wid: wid, pid: w.pid, title: title,
            size: frame.size, position: frame.position, spaceIds: spaceIds,
            spaceIsBorrowed: false, isFullscreen: w.isFullscreen && !isAdopted, isFullscreenMirrored: false,
            // The scan adopts no window with the minimized mark (`isInTheStateOfAnInactiveTab`).
            isMinimized: w.isMinimized && !isAdopted, isWindowlessApp: false, cgsPhantomLatch: false,
            // A brand-new window has NO pixels yet — its capture lands later, as its own read.
            lastFocusOrder: 0, creationOrder: Int(wid), hasThumbnail: false)
    }
}
