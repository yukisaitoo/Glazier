import CoreGraphics
import Foundation

/// One window as the reducer sees it: who writes and clears each fact.
struct TrackedWindow: Equatable {
    let wid: CGWindowID
    var pid: pid_t
    var title = ""
    var size: CGSize?
    var position: CGPoint?
    /// CGS's own type for a Space's number is UInt64. Until an answer lands it is a guess: the current Space.
    var spaceIds = [UInt64]()
    var isFullscreen = false
    var isMinimized = false
    /// the latched CGS phantom verdict; the user-facing value is the derived `isPhantom`
    var cgsPhantomLatch = false
    /// The WindowServer's ordered-in bit (`WsWindowState.isVisible`): this window is ON SCREEN right now. Written by
    /// the order events, the batched state query and discovery, and turned off when the window leaves its last Space.
    /// A window whose bit was never learned reads FALSE, and so counts as off screen (`isClosingOffScreen`).
    var isOrderedIn = false
    /// The WindowServer's compositing alpha (`WsRawWindow.alpha`). `0` is the alpha-0 phantom family stated
    /// exactly rather than inferred; 1 is every ordinary window. Defaults to 1 so an unset fixture is opaque.
    var alpha: Float = 1
    /// What the window server last said of the window's Spaces. `unavailable` while `spaceIds` is still a guess.
    var spaceMembershipObservation = SpaceMembershipObservation.unavailable
    /// **The MRU truth**: the uptime at which the OS last told us this window came forward (the event's own
    /// `now`, never a time we invent). 0 = never seen focused, which sorts behind every window that was.
    /// Stored rather than derived because it is the one thing that survives a LATE report: a window
    /// discovered 80ms after its order-in, or any event we could only apply once the wid was tracked, is
    /// placed by WHEN IT HAPPENED instead of when we got around to it (a late WeChat window would otherwise land last).
    var focusedAt: TimeInterval = 0
    /// DERIVED from `focusedAt` by `recomputeFocusRanks`: the dense MRU rank (0 = most recent). Never assign
    /// it to express a focus; call `noteFocus`.
    var lastFocusOrder = 0
    var creationOrder = 0
    /// The app ended the window's AX element, and whether the window is closed is not settled yet.
    var isAxElementEnded = false

    /// The app ended the window's AX element and the WindowServer ordered its surface out: to the user it
    /// is closed, though the cross-source verdict is still 150ms+ away. Apps that retain the surface on
    /// close (Electron: Slack, Joplin) need that verdict to remove it, and an alt-tab in between drew the
    /// closed window (`testAxElementEndHidesTheWindowOnlyOnceItLeftTheScreen`). An AX end on a window still on
    /// screen proves nothing and keeps it.
    /// A hidden app can end its element without closing the window (WeChat).
    func isClosingOffScreen(appHidden: Bool) -> Bool {
        isAxElementEnded && !isOrderedIn && !appHidden
    }

    /// Whether the window is one the user cannot see and does not expect in a list: a background tab among them.
    /// Worked out at read time, so a window whose Spaces recover shows again immediately.
    var isPhantom: Bool { PhantomWindowDetector.isPhantom(self) }
}

enum SpaceMembershipObservation: Equatable {
    case unavailable
    case known([UInt64])

    var spaceIds: [UInt64]? {
        guard case .known(let ids) = self else { return nil }
        return ids
    }
}

/// The pure, replayable snapshot of the window model: everything the event-handling ORCHESTRATION reads and writes,
/// lifted off the live object graph into one value type. `WindowEventReducer` evolves it as `(TrackedWindowState,
/// ReducerInput) -> [ReducerEffect]`; the adapters shrink to an IO shell that snapshots, reduces, applies, and
/// executes effects. So a debug-log recording replays as a unit test.
struct TrackedWindowState: Equatable {
    var windows = [TrackedWindow]()
    var apps = [pid_t: ApplicationState]()

    /// Physical promotion evidence held over the discovery gap, in one of two strengths.
    enum FocusPromotion: Equatable {
        /// The OS put an untracked window on the visible Space (1325). Applied on arrival unless the window was just
        /// created: then only its app can say that it took the focus.
        case asserted(at: TimeInterval)
        /// An untracked window merely ordered in. It is eligible for rediscovery repair only if it belongs to
        /// the app that was FRONTMOST at that instant, and the pid is what an untracked wid cannot tell us —
        /// so the check waits for discovery. Applied at `at`, behind any newer confirmed attention: fronting
        /// it on arrival would hand the order to a window the user has already left.
        case circumstantial(at: TimeInterval, frontmostPid: pid_t)
    }

    /// Uptime of the input being reduced (`systemUptime`), stamped by the shell before each dispatch. An
    /// input fact like any other, not a clock read: it exists so the branches that move the MRU without an
    /// event of their own (a re-front after a close) can stamp `focusedAt` with the moment they ran. Branches
    /// whose input CARRIES a `now` pass that instead — it is the truer time.
    /// Deliberately NOT carried between dispatches: every dispatch stamps its own.
    var now: TimeInterval = 0

    /// **Everything the reducer remembers that has NO home in the live model.** The bridge can rebuild the fields
    /// above from the model on every dispatch; these have nowhere to be rebuilt FROM.
    /// `TrackedWindowStateBridge.snapshot()` starts from a fresh `TrackedWindowState()`, so a field it does not carry
    /// is empty at the start of every single input, and a set written by one event and read by the next silently never
    /// fires. No replay test can catch that: `TestReducerRunner` threads one state through a whole scenario and never
    /// round-trips it through the bridge.
    ///
    /// They are grouped into ONE value so the bridge parks the whole thing in one assignment each way. Add fields
    /// HERE, not to `TrackedWindowState`. If a new field truly belongs at the top level,
    /// `TrackedWindowStateFieldsTests` fails until it is classified.
    struct Carried: Equatable {
        /// **Wids the WindowServer said were newly created, rather than existing surfaces shown again.** A create
        /// event (811) is the only thing that tells the two apart, and the difference decides whether an arrival
        /// may take the front: a wid that joins the visible Space with no create is a tab the user went to, while a
        /// wid that was born joins that same Space just by existing. A window that really did take keys is fronted
        /// by its app's own answer, not from here. Cleared on focus, destroy and removal.
        var recentlyCreated = Set<CGWindowID>()
        /// Wids created while a Space transition discounted creates, and not destroyed since. Nearly all are
        /// the transition's own throwaway surfaces and are destroyed before it ends. One that is still here
        /// at `spaceTransitionEnded` gets its discovery then, and nothing else would give it one: a window
        /// that opens and sits still sends no further event, and no rescan runs unasked.
        var createdInSpaceTransition = Set<CGWindowID>()
        /// wid → the Space a `windowRemovedFromSpace` (1326) took it off while it was still untracked. In a quick run
        /// of new tabs, one goes to the back before its discovery lands, and discovery would otherwise leave it on the
        /// Space it was assumed to be on, as a window of its own. Cleared if the wid joins a Space again, or on
        /// destroy or removal.
        /// The Space matters, not just the fact: a window going full screen also leaves its old Space, having just
        /// joined a new one, and must keep that one.
        var pendingSpaceRemoval = [CGWindowID: UInt64]()
        /// wids that received physical promotion evidence (a visible-Space join or an order-in in the front app)
        /// while still untracked, with the time it happened. `.discoveryLanded` consumes it as structural repair,
        /// so a rediscovered tab or re-shown window is neither stranded at the back nor wrongly given a front the
        /// user has since left. Cleared on destroy/removal. See `TrackedWindowState.FocusPromotion`.
        var pendingFocusPromotion = [CGWindowID: FocusPromotion]()
        /// Leading move-discovery attempts, including those whose asynchronous admission has not landed yet.
        var moveDiscoveryAt = [CGWindowID: TimeInterval]()
        /// Wids the WindowServer took OFF screen (an 816) and has not put back yet. A "minimized" that arrives late is
        /// believed only for one of these.
        var offScreen = Set<CGWindowID>()
        /// Untracked wids the WindowServer ordered in since their last order-out: not minimized, whatever the
        /// minimized tag their discovery reads says (`WindowEventReducer.discoveryLanded`).
        var orderedInUntracked = Set<CGWindowID>()
        /// How many times a window read on screen but fully transparent has been read again
        /// (`WindowEventReducer.windowServerStateRead`). Bounded, so a window that stays that way is not polled.
        var transparentRereads = [CGWindowID: Int]()
        /// Untracked wid → the Space it last JOINED. An untracked wid leaving a Space means two different
        /// things: gone to the back before discovery ever reached it (drop what it had pending), or simply MOVED — it
        /// joined another Space first, which is what a fullscreen transition looks like. Only the Space it is
        /// leaving tells them apart.
        var untrackedJoinedSpace = [CGWindowID: UInt64]()

        /// Drops what is remembered for a window that left the model. `offScreen` and `orderedInUntracked` stay:
        /// they mirror the WindowServer's own state, which outlives our record of the window.
        mutating func dropRemovedWindow(_ wid: CGWindowID) {
            recentlyCreated.remove(wid)
            pendingSpaceRemoval.removeValue(forKey: wid)
            pendingFocusPromotion.removeValue(forKey: wid)
            transparentRereads.removeValue(forKey: wid)
        }
    }
    var carried = Carried()

    var visibleSpaces = [UInt64]()
    var frontmostPid: pid_t?

    // MARK: window access

    func window(_ wid: CGWindowID) -> TrackedWindow? {
        windows.first { $0.wid == wid }
    }

    func windowIndex(_ wid: CGWindowID) -> Int? {
        windows.firstIndex { $0.wid == wid }
    }

    // MARK: MRU

    /// What a surface the WindowServer retired leaves to the one replacing it under the same AX element.
    struct RetiredSurface {
        let wid: CGWindowID
        let focusedAt: TimeInterval
        /// Its place in the focus order, which is all a window never focused has (`focusedAt` 0).
        let focusRank: Int
        let creationOrder: Int
    }

    /// Hands `retired`'s focus time and creation order to its replacement, already in `windows`
    /// (docs/window-tracking/discovery.md "When a window is gone"). `mayRestoreFocus` is the shell's half of the
    /// answer to whether the replacement is its app's focused window again: a window focused more recently, in
    /// any app, keeps it from being that. Returns whether it is.
    mutating func inheritRetiredSurface(_ newWid: CGWindowID, from retired: RetiredSurface, mayRestoreFocus: Bool) -> Bool {
        guard let i = windowIndex(newWid) else { return false }
        windows[i].focusedAt = retired.focusedAt
        windows[i].creationOrder = retired.creationOrder
        if retired.focusedAt == 0 { move(i, toFocusRank: min(retired.focusRank, windows.count - 1)) }
        let restoresFocus = mayRestoreFocus
            && !windows.contains { $0.wid != newWid && $0.focusedAt > retired.focusedAt }
        _ = recomputeFocusRanks(preferring: restoresFocus ? newWid : nil)
        return restoresFocus
    }

    private mutating func move(_ index: Int, toFocusRank rank: Int) {
        let old = windows[index].lastFocusOrder
        for i in windows.indices where windows[i].lastFocusOrder >= rank && windows[i].lastFocusOrder < old { windows[i].lastFocusOrder += 1 }
        windows[index].lastFocusOrder = min(rank, old)
    }

    /// Record that the OS brought `wid` forward at time `at`, then re-derive the ranks. Usually `at` is the
    /// newest time in the model and the window lands at the front.
    ///
    /// What differs is LATE news: a signal we could only apply after the fact slots in behind whatever the OS
    /// focused in the meantime, instead of jumping to the front (wrong — it steals a front the user has
    /// already left) or landing at the back (wrong — a WeChat window discovered 80ms late would go last).
    ///
    /// STRICTLY older news is refused: a report about T1 cannot undo what the OS said at T2 > T1.
    /// Returns this wid, then every other window whose rank moved.
    mutating func noteFocus(_ wid: CGWindowID, at: TimeInterval) -> [CGWindowID] {
        guard let fi = windowIndex(wid), at >= windows[fi].focusedAt else { return [wid] }
        windows[fi].focusedAt = at
        return [wid] + recomputeFocusRanks(preferring: wid).filter { $0 != wid }
    }

    /// Re-derive every window's dense MRU rank from `focusedAt`, most recent first. Windows never seen
    /// focused (`focusedAt == 0`) sort behind the rest and keep their relative order, since the tiebreak is the
    /// rank they already held. `preferring` wins an exact tie, so two windows brought forward at the same instant
    /// end up in the order the reports arrived. Returns the wids whose rank changed.
    mutating func recomputeFocusRanks(preferring preferred: CGWindowID? = nil) -> [CGWindowID] {
        let ranked = windows.indices.sorted {
            guard windows[$0].focusedAt == windows[$1].focusedAt else {
                return windows[$0].focusedAt > windows[$1].focusedAt
            }
            if let preferred, windows[$0].wid == preferred || windows[$1].wid == preferred {
                return windows[$0].wid == preferred
            }
            return windows[$0].lastFocusOrder < windows[$1].lastFocusOrder
        }
        var changed = [CGWindowID]()
        for (rank, i) in ranked.enumerated() where windows[i].lastFocusOrder != rank {
            windows[i].lastFocusOrder = rank
            changed.append(windows[i].wid)
        }
        return changed
    }

    /// The log fact every MRU bump emits, read before bumping.
    func mruBumpLog(_ wid: CGWindowID, _ source: AttentionWriteSource) -> String {
        let w = window(wid)
        let by = source == .attentionReducer ? "attention" : "repair"
        return "mru bump #\(wid) \(apps[w?.pid ?? 0]?.localizedName ?? "?") by=\(by) from=\(w?.lastFocusOrder ?? -1) sp\(w?.spaceIds ?? [])"
    }

    /// One line per window REMOVAL, naming the path that condemned it. Several paths can remove a window, and
    /// without this a capture shows one simply vanishing from the tile dump and reappearing later as a fresh
    /// discovery, with no way to tell which path ran. Carries the facts that
    /// separate a real close from a false verdict: its MRU slot and Space (both lost by the removal, which is
    /// why a re-discovered window comes back at the wrong position).
    func removalLog(_ wid: CGWindowID, reason: String) -> String {
        let w = window(wid)
        return "remove #\(wid) \(apps[w?.pid ?? 0]?.localizedName ?? "?") reason=\(reason)"
            + " mru=\(w?.lastFocusOrder ?? -1) sp\(w?.spaceIds ?? []) title='\(w?.title ?? "")'"
    }

    // MARK: Spaces

    /// Applies a complete answer about one window's Spaces. Returns whether they changed.
    /// A CGS verdict latched while the window's Spaces were briefly empty (mid Space-transition, e.g. going
    /// fullscreen) is dropped once it holds a Space again: docs/window-tracking/spaces-and-visibility.md "Phantom
    /// windows". A window hidden by its app keeps a Space all along, so it never recovers here.
    @discardableResult
    mutating func applyWindowSpaces(_ wid: CGWindowID, spaceIds: [UInt64]) -> Bool {
        guard let i = windowIndex(wid) else { return false }
        let before = windows[i].spaceIds
        windows[i].spaceMembershipObservation = .known(spaceIds)
        windows[i].spaceIds = spaceIds
        if before.isEmpty, !spaceIds.isEmpty { windows[i].cgsPhantomLatch = false }
        return spaceIds != before
    }

    /// Apply one 1325/1326 delta from its payload, with no CGS re-query. A 1325 also replaces the current Space a
    /// new window is assumed to be on until something answers. Returns whether the membership changed.
    mutating func applySpaceMembershipDelta(_ wid: CGWindowID, spaceId: UInt64, added: Bool) -> Bool {
        guard let i = windowIndex(wid) else { return false }
        var ids = windows[i].spaceIds
        if added {
            if windows[i].spaceMembershipObservation != .known(ids), !ids.contains(spaceId) { ids = [] }
            guard !ids.contains(spaceId) else { return false }
            ids.append(spaceId)
        } else {
            guard let j = ids.firstIndex(of: spaceId) else { return false }
            ids.remove(at: j)
        }
        // **Leaving every Space is leaving the screen, one-directional.** A window on no Space cannot be
        // composited on any display, so the ordered-in bit cannot still be true, and left set it would keep a tab
        // that went to the back in the list. The converse is NOT true and must not be written here: joining a Space
        // says nothing about being shown, which is exactly what a minimized window is.
        if ids.isEmpty { windows[i].isOrderedIn = false }
        return applyWindowSpaces(wid, spaceIds: ids)
    }
}
