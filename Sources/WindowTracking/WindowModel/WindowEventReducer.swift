import CoreGraphics
import Foundation

/// The pure orchestration reducer: evolves a `TrackedWindowState` in response to one `ReducerInput` and returns the
/// `ReducerEffect`s the shell must execute. This is where the ADAPTER-LAYER decisions live: which event or
/// async read result changes the model how. So a recorded debug log replays as a unit test (see `TestReducerRunner`). The phantom verdict is `PhantomWindowDetector`'s; the reducer only
/// says when it is asked and applies it.
/// `AttentionModel` runs in `AttentionDriver`; its decisions reach the reducer only as `.attentionCommitted`.
///
/// **Replay fidelity is the constraint:** the reducer must read state at the same point in the same sequence
/// the live path would, so a replayed decision sees identical facts to a live one. Anything that re-decides
/// in the shell, or reads the model at a different moment than the reducer does, breaks that and the corpus
/// stops being evidence.
enum WindowEventReducer {

    // MARK: - the reducer entry point

    /// Evolve the state by one input and return the effects to execute. Covers what `WindowServerEvents.route`
    /// and its `handle` dispatch; the shell routes events here and executes the effects, it decides nothing itself.
    static func reduce(_ state: inout TrackedWindowState, _ input: ReducerInput) -> [ReducerEffect] {
        switch input {
        case .windowCreated(let wid, _, let inSpaceTransition):
            state.carried.moveDiscoveryAt.removeValue(forKey: wid)
            // Space switches emit storms of transient animation/snapshot windows; ignore creates briefly
            // around a Space transition so they aren't mistaken for real windows. One that is still there
            // when the transition ends is looked at then (`spaceTransitionEnded`).
            guard !inSpaceTransition else {
                state.carried.createdInSpaceTransition.insert(wid)
                return []
            }
            // Remember it's brand-new so its first focus event can promote it even if its app has since
            // gone background (cmd-N spam, then the switcher: the burst's 808s land while the app is inactive).
            state.carried.recentlyCreated.insert(wid)
            // Discover just this new wid right away (not the throttled full rescan, which made a new window
            // take ~1-2s to appear). If the window is still 0x0 at create time it'll be
            // rejected on size and re-discovered from its first move/resize (see `.windowMovedOrResized`). A
            // window created on another Space (discoverWindow's current-Space acquisition can't reach it) is
            // picked up by the next switcher-show full rescan.
            return [.discoverWindow(wid: wid)]
        case .windowDestroyed(let wid):
            return windowDestroyed(&state, wid: wid)
        case .windowMovedOrResized(let wid, let resized, let inSpaceTransition):
            guard shouldDiscoverAfterGeometry(&state, wid: wid, resized: resized,
                inSpaceTransition: inSpaceTransition) else { return [] }
            return movedResizedOrOrderedIn(&state, wid: wid, orderedIn: false, now: 0, inSpaceTransition: inSpaceTransition)
        case .windowOrderedIn(let wid, let now, let inSpaceTransition):
            state.carried.moveDiscoveryAt.removeValue(forKey: wid)
            return movedResizedOrOrderedIn(&state, wid: wid, orderedIn: true, now: now, inSpaceTransition: inSpaceTransition)
        case .windowOrderedOut(let wid, let inSpaceTransition):
            return windowOrderedOut(&state, wid: wid, inSpaceTransition: inSpaceTransition)
        case .windowFocused(let wid, _):
            state.carried.moveDiscoveryAt.removeValue(forKey: wid)
            return windowFocused(&state, wid: wid)
        case .spaceMembershipChanged(let wid, let spaceId, let added, let now, let inSpaceTransition):
            return spaceMembershipChanged(&state, wid: wid, spaceId: spaceId, added: added, now: now,
                inSpaceTransition: inSpaceTransition)
        case .spaceTransitionStarted:
            state.carried.moveDiscoveryAt.removeAll()
            // The Space-switch reaction's CHEAP half, on the leading edge of the 1329/1401 burst: re-read the Space
            // topology, which is one CGS round-trip and the only part a summon needs. Everything per window waits for
            // the burst to settle. Deliberately NO `.refreshUi`: a repaint now would draw the transition's window
            // storm mid-churn. See docs/window-tracking/spaces-and-visibility.md "A Space change is handled in two
            // halves".
            return [.refreshSpacesTopology]
        case .spaceChangeSettled:
            return spaceChangeSettled(&state)
        case .spaceTransitionEnded:
            return spaceTransitionEnded(&state)
        case .appActivated(let pid, _):
            // It names an app and nothing else, so which window the user landed on can only come from the app:
            // `AttentionModel` reuses its last answer, asks once when it has none, or waits when an answer is
            // already on its way.
            state.frontmostPid = pid
            return []
        case .discoveryLanded(let wid, let accepted, let newlyTracked, let spaceMembership, let isOrderedIn):
            return discoveryLanded(&state, wid: wid, accepted: accepted, newlyTracked: newlyTracked,
                spaceMembership: spaceMembership, isOrderedIn: isOrderedIn)
        case .titleChanged(let wid):
            return state.window(wid) == nil ? [] : [.refreshUi(wids: [wid], onlyWhileSwitcherOpen: true)]
        case .axFocusedWindowRead:
            return []
        case .axFocusedWindowReadFailed:
            // The app did not answer. `AttentionDriver` records the silence so the read it issued stops
            // being outstanding; nothing about the model changes, because a missing answer is not evidence
            // against whatever the app said last.
            return []
        case .windowServerStateRead(let snapshots):
            return windowServerStateRead(&state, snapshots)
        case .spacesSynced(let windowToSpaces, let queried, let answered, let placedByWindowServer, let topologyChanged):
            return spacesSynced(&state, windowToSpaces: windowToSpaces, queried: queried,
                answered: answered, placedByWindowServer: placedByWindowServer, topologyChanged: topologyChanged)
        case .livenessConfirmedDead(let wid):
            // A CLOSE the OS confirmed twice: the cached element died AND the app no longer lists the wid
            // among its windows (`removeIfClosedAfterOrderOut`, which keeps the window on a stale-ref-only
            // verdict). Logged with its reason so a capture says WHICH path condemned it.
            guard state.window(wid) != nil else { return [] }
            return [.log(state.removalLog(wid, reason: "axElementDead")), .removeWindow(wid)]
                + refrontAfterFocusedWindowBecomesUnavailable(&state, wid: wid)
        case .axElementEnded(let wid):
            guard let i = state.windowIndex(wid) else { return [] }
            state.windows[i].isAxElementEnded = true
            return [.log("axElementEnded #\(wid)"), .reconcileAxElementEnd(wid)]
        case .axElementReconciled(let wid, let verdict):
            guard let i = state.windowIndex(wid) else { return [] }
            // Whatever the answer, it is one: with nothing settled, the window is listed as before.
            state.windows[i].isAxElementEnded = false
            guard verdict == .confirmedClosed else { return [.log("axElementEnd #\(wid) \(verdict)")] }
            return [.log(state.removalLog(wid, reason: "axDestroyReconciled")), .removeWindow(wid)]
                + refrontAfterFocusedWindowBecomesUnavailable(&state, wid: wid)
        case .cgsWindowListsRead(let visible, let all, let queried):
            return cgsWindowListsRead(&state, visible: visible, all: all, queried: queried)
        case .attentionCommitted(let wid, let at):
            return attentionCommitted(&state, wid: wid, at: at)
        }
    }

    // MARK: - WS-event branches

    private static func windowDestroyed(_ state: inout TrackedWindowState, wid: CGWindowID) -> [ReducerEffect] {
        // For a wid never discovered too: nothing else drains what is remembered for one created and destroyed
        // without a landing.
        state.carried.dropRemovedWindow(wid)
        // The WindowServer's own facts about the wid end with it.
        state.carried.createdInSpaceTransition.remove(wid)
        state.carried.moveDiscoveryAt.removeValue(forKey: wid)
        state.carried.offScreen.remove(wid)
        state.carried.orderedInUntracked.remove(wid)
        state.carried.untrackedJoinedSpace.removeValue(forKey: wid)
        if state.window(wid) != nil {
            return [.log(state.removalLog(wid, reason: "wsDestroyed")),
                    .retireSurface(wid), .removeWindow(wid)]
                + refrontAfterFocusedWindowBecomesUnavailable(&state, wid: wid)
        }
        return []
    }

    /// A rejected popup can move every display frame. Reserve the leading attempt before async
    /// discovery, so both in-flight and completed rejections share the cap. No timer or permanent verdict:
    /// later movement can observe changed semantics; resize and explicit lifecycle/focus signals bypass it.
    private static func shouldDiscoverAfterGeometry(_ state: inout TrackedWindowState, wid: CGWindowID,
                                                    resized: Bool, inSpaceTransition: Bool) -> Bool {
        guard state.window(wid) == nil else { return true }
        guard !inSpaceTransition else { return false }
        if resized {
            state.carried.moveDiscoveryAt.removeValue(forKey: wid)
            return true
        }
        if let previous = state.carried.moveDiscoveryAt[wid], state.now - previous < 1 { return false }
        state.carried.moveDiscoveryAt = state.carried.moveDiscoveryAt.filter { state.now - $0.value < 1 }
        // Some surfaces never emit a destroy. Expiration is lazy; the hard cap also bounds a burst of new wids.
        if state.carried.moveDiscoveryAt.count >= 256,
           let oldest = state.carried.moveDiscoveryAt.min(by: { $0.value < $1.value })?.key {
            state.carried.moveDiscoveryAt.removeValue(forKey: oldest)
        }
        state.carried.moveDiscoveryAt[wid] = state.now
        return true
    }

    /// moved/resized/ordered-in. Tracked → refresh just that window's WindowServer facts (geometry, fullscreen) from
    /// a WS query, NOT an AX read; one active query plus a batched follow-up. An order-in also re-reads the title
    /// (and clears the minimized flag, below). Untracked → mutable physical or semantic evidence may now make the
    /// surface admissible, so discover it again (moves are rate-limited above). Standard and main windows do not wait
    /// for non-zero geometry.
    private static func movedResizedOrOrderedIn(_ state: inout TrackedWindowState, wid: CGWindowID, orderedIn: Bool,
                                                now: TimeInterval, inSpaceTransition: Bool) -> [ReducerEffect] {
        // Consumed here whatever we decide below, and for untracked wids too, so the set stays self-draining
        // and mirrors the WindowServer's own on-screen bit rather than accumulating our interpretation of it.
        if orderedIn { state.carried.offScreen.remove(wid) }
        if orderedIn, state.window(wid) == nil { state.carried.orderedInUntracked.insert(wid) }
        if let i = state.windowIndex(wid) {
            guard orderedIn else { return [.queryWindowServerState(wids: [wid])] }
            // An order-in IS the ordered-in bit turning on, so it is recorded here rather than waiting for the
            // batched query. The CGS latch goes with it: the bit is the exact fact that beat it, and a latch kept past
            // the order-in would re-phantom the window on its next order-out, which only the CGS pass may do
            // (`testAnOrderInClearsTheLatchSoALaterOrderOutDoesNotRephantom`).
            state.windows[i].isOrderedIn = true
            state.windows[i].cgsPhantomLatch = false
            var effects: [ReducerEffect] = [.queryWindowServerState(wids: [wid]), .readTitle(wid: wid)]
            // An order-in of a window we believe is MINIMIZED is the un-minimize, and this event is the only
            // timely witness of it: the app and the WindowServer both go on saying minimized for half a second or
            // more, and a stale flag dims the tile and hides the window from `LastFocusedWindowResolver`. It needs
            // no timing, because the OS never orders a minimized window in for any other reason. See
            // docs/window-tracking/spaces-and-visibility.md "Minimising and coming back".
            if state.windows[i].isMinimized {
                state.windows[i].isMinimized = false
                effects.append(.log("unminimized #\(wid) (ws orderedIn while flagged minimized)"))
                // REPAINT, because the switcher may be open: minimizing from the panel leaves it open, and
                // the tile the user is looking at has to lose its minimized indicator. Nothing else on this event
                // does it: the WS query queued above ends up a no-op (the frame is unchanged and its late
                // `isMinimized=true` is rejected once the wid left `offScreen`), the title read reports no change,
                // and an 815 moves no MRU. No wids to re-capture HERE: the OS draws the window scaled down for the
                // length of the restore animation, so every capture of it is held until that is over.
                effects.append(.refreshUi(wids: [], onlyWhileSwitcherOpen: true))
                effects.append(.deferCaptureUntilRestoreEnds(wid: wid))
            }
            // **An 815 is not a raise the user made.** It is emitted for every window of a Space being re-shown,
            // for every window of an app being activated, and for a genuine Cmd+` alike, and nothing in the event
            // tells them apart. What is left here is about window STATE.
            return effects
        }
        guard !inSpaceTransition else { return [] }
        // A re-show of a window we do not track YET: the one 815 that can move the order. WeChat puts its window away
        // instead of closing it, and on reopen the OS re-shows the SAME wid with no create event and no 808. Remember
        // the signal with the time it happened, so discovery (~80ms later) can place it where it belongs. The
        // frontmost pid is carried along because an untracked wid has no pid: discovery confirms the window is that
        // app's. See docs/window-tracking/focus.md "Only two things may move a window to the front of the order".
        if orderedIn, state.carried.pendingFocusPromotion[wid] == nil, let frontmostPid = state.frontmostPid {
            state.carried.pendingFocusPromotion[wid] = .circumstantial(at: now, frontmostPid: frontmostPid)
        }
        return [.discoverWindow(wid: wid)]
    }

    private static func windowOrderedOut(_ state: inout TrackedWindowState, wid: CGWindowID,
                                         inSpaceTransition: Bool) -> [ReducerEffect] {
        // Recorded BEFORE the transition guard below, and for untracked wids too: the order-outs this set
        // exists to remember are exactly the ones a Space switch causes, and they can land on either side
        // of the notification that arms `inSpaceTransition` (measured: the fullscreen-enter 816s came in
        // the same millisecond as the Space notification, the exit's 815s came 519ms BEFORE it). Skipping
        // them here would leave the re-show indistinguishable from a raise, which is the whole point.
        state.carried.offScreen.insert(wid)
        state.carried.orderedInUntracked.remove(wid)
        // Before the transition guard too, for the same reason: the bit describes the WHOLE order-out stream, so it
        // stays true to the WindowServer rather than to our interpretation of it.
        guard let i = state.windowIndex(wid) else { return [] }
        state.windows[i].isOrderedIn = false
        // A tracked window left the screen: closed, or merely minimized / hidden / moved to another
        // Space. WS's destroy event (804) lags a real close by seconds — or never fires — for apps
        // that retain the CGWindow (Finder), so we can't wait for it; the AX element dies within
        // ~20ms. Probe AX: dead ⇒ closed ⇒ remove now; alive ⇒ just off-screen ⇒ keep. Skip during
        // a Space transition — then an order-out is just the leaving Space's windows going off
        // -screen, not a close, and the post-transition syncSpacesState reconcile covers it.
        guard !inSpaceTransition else { return [] }
        // Minimize has no dedicated WS event: it surfaces as an order-out that isn't a close, ~500ms in, when the
        // WindowServer's minimized bit is long settled. So ASK the WindowServer. Don't read AX `kAXMinimized` instead:
        // that is a call into the window's OWN app, which stalls for as long as it is busy animating; the window then
        // stays unflagged, and the show's phantom pass, seeing it absent from the CGS visible list, latches it and
        // drops it from the switcher entirely.
        return [.probeWindowLiveness(wid), .queryWindowServerState(wids: [wid]), .readTitle(wid: wid)]
    }

    /// **An 808 is not attention** (docs/window-tracking/focus.md "Only two things may move a window to the front of
    /// the order"). It stays as evidence that a window EXISTS: an 808 for a wid we do not track yet discovers just
    /// that window, rather than a whole inventory.
    private static func windowFocused(_ state: inout TrackedWindowState, wid: CGWindowID) -> [ReducerEffect] {
        guard state.window(wid) != nil else { return [.discoverWindow(wid: wid)] }
        state.carried.recentlyCreated.remove(wid)
        return []
    }

    /// Closing or minimizing the window that holds MRU slot 0 hands the front to whoever held slot 1, which can belong
    /// to a DIFFERENT app than the one still frontmost. Re-front the frontmost app's own next window instead; no later
    /// event is sure to correct it. See docs/window-tracking/focus.md "When the first window goes".
    private static func refrontAfterFocusedWindowBecomesUnavailable(_ state: inout TrackedWindowState,
                                                                    wid: CGWindowID) -> [ReducerEffect] {
        guard let window = state.window(wid), window.lastFocusOrder == 0,
              let pid = state.frontmostPid, window.pid == pid else { return [] }
        let successor = state.windows
            .filter { $0.wid != wid && $0.pid == pid && !$0.isMinimized && !$0.isPhantom }
            .min { $0.lastFocusOrder < $1.lastFocusOrder }
        guard let successor else { return [] }
        return applyFocusAndBump(&state, wid: successor.wid, at: nil, .structuralRepair)
    }

    private static func attentionCommitted(_ state: inout TrackedWindowState, wid: CGWindowID,
                                           at: TimeInterval) -> [ReducerEffect] {
        guard let window = state.window(wid) else { return [] }
        var effects = applyFocusAndBump(&state, wid: wid, at: at, .attentionReducer)
        // A detach animation can leave alpha zero cached after the window becomes key. Attention invalidates
        // the in-flight visibility read, so request its replacement without inventing an opaque alpha.
        if window.alpha == 0 { effects.append(.queryWindowServerState(wids: [wid])) }
        return effects
    }

    /// **The one place the window order is written.** The pair every focus-bump site fires (focusedWindow + shortcut
    /// re-check, one effect), then the MRU promotion, a repaint, and a capture of at most two windows. `at` is the
    /// time the OS brought the window forward: the input's own `now` wherever the input carries one, and `state.now`
    /// for the branches that move the MRU without an event of their own.
    ///
    /// The captures run with the switcher closed too:
    /// - `wid`, because a window that was never captured would open the switcher with no picture;
    /// - the window that held the front, when this call moved it: the next summon waits for fresh pictures only for a
    ///   while, and without a capture now this window's tile could open on pixels from before the user worked in it. Not when it is a
    ///   tab that just went to the back: it is off screen and cannot be captured.
    ///
    /// Every other window whose rank moved kept its pixels, so they are not captured: promoting a new window moves the
    /// rank of every window there is.
    ///
    /// `source` says what entitles this call to write: an attention decision, or a structural repair, which is not a
    /// claim about the user at all. A raw physical event is neither.
    private static func applyFocusAndBump(_ state: inout TrackedWindowState, wid: CGWindowID,
                                          at: TimeInterval?,
                                          _ source: AttentionWriteSource) -> [ReducerEffect] {
        var effects: [ReducerEffect] = [.applyFocus(wid), .log(state.mruBumpLog(wid, source))]
        // Focusing proves the window is real: clear any stale phantom latch NOW rather than waiting for the
        // next show's CGS pass, which can land after the panel is up.
        if let i = state.windowIndex(wid) { state.windows[i].cgsPhantomLatch = false }
        let previousFront = state.windows.first { $0.lastFocusOrder == 0 && !$0.isPhantom }?.wid
        let toCapture = state.noteFocus(wid, at: at ?? state.now).filter { $0 == wid || $0 == previousFront }
        effects.append(.refreshUi(wids: toCapture, onlyWhileSwitcherOpen: false))
        return effects
    }

    /// 1325/1326 carry (spaceId, wid) in the payload, so update just that window's spaceIds — no CGS
    /// re-query / full rescan. This is also all a tab switch is from here: the tab that went to the back leaves the
    /// Space and is hidden by it, and the one that came forward joins it (docs/window-tracking/tabs.md).
    private static func spaceMembershipChanged(_ state: inout TrackedWindowState, wid: CGWindowID, spaceId: UInt64,
                                               added: Bool, now: TimeInterval,
                                               inSpaceTransition: Bool) -> [ReducerEffect] {
        guard let window = state.window(wid) else {
            return added ? untrackedWindowJoinedSpace(&state, wid: wid, spaceId: spaceId, now: now, inSpaceTransition: inSpaceTransition)
                : untrackedWindowLeftSpace(&state, wid: wid, spaceId: spaceId)
        }
        guard state.applySpaceMembershipDelta(wid, spaceId: spaceId, added: added) else { return [] }
        var effects: [ReducerEffect] = [.log("\(added ? "added" : "removed") tracked#\(wid) space=\(spaceId) sp\(window.spaceIds)"),
            .updateScreenId(wid), .refreshUi(wids: [wid], onlyWhileSwitcherOpen: true)]
        // A window of the app in front that was on no Space and joins the one on screen is the tab the user went to.
        // The app names it too, but only after a settle delay, and until then the order would point at the tab that
        // was left, which is hidden, and so at another window.
        let isTabComingForward = added && !inSpaceTransition && window.spaceIds.isEmpty && window.pid == state.frontmostPid
            && state.visibleSpaces.contains(spaceId)
        if isTabComingForward { effects += applyFocusAndBump(&state, wid: wid, at: now, .structuralRepair) }
        return effects
    }

    /// A wid that is not tracked yet joined a Space.
    private static func untrackedWindowJoinedSpace(_ state: inout TrackedWindowState, wid: CGWindowID, spaceId: UInt64, now: TimeInterval,
                                                   inSpaceTransition: Bool) -> [ReducerEffect] {
        // cancels a removal remembered by `untrackedWindowLeftSpace`
        state.carried.pendingSpaceRemoval.removeValue(forKey: wid)
        state.carried.untrackedJoinedSpace[wid] = spaceId
        var effects: [ReducerEffect] = [.log("added untracked#\(wid) space=\(spaceId)")]
        guard state.visibleSpaces.contains(spaceId) else { return effects }
        // An UNtracked window joining the CURRENT Space is being brought forward: a tab the user went to for the first
        // time. It arrives via a Space-add, not a create, so nothing else would front it. Flag it so discovery fronts
        // it the moment it's added.
        state.carried.pendingFocusPromotion[wid] = .asserted(at: now)
        // Discover it NOW, not at the next summon's full scan: such a tab can emit ONLY this Space-join, no create
        // (811), no focus (808), and until it's tracked its window has no tile. A join onto a VISIBLE Space means the
        // window is reachable by the current-Space acquisition. Idempotent (discovery no-ops if already tracked);
        // skipped mid Space-transition, where joins are animation noise, not a switch.
        if !inSpaceTransition { effects.append(.discoverWindow(wid: wid)) }
        return effects
    }

    /// A wid that is not tracked yet left a Space.
    private static func untrackedWindowLeftSpace(_ state: inout TrackedWindowState, wid: CGWindowID, spaceId: UInt64) -> [ReducerEffect] {
        // Remember the removal so discovery can honor the empty Space (a tab of a quick run, sent to the back before
        // it's tracked); a later add cancels it. Dropped, it would leave the tab shown as a separate window until the
        // next show.
        state.carried.pendingSpaceRemoval[wid] = spaceId
        // An UNTRACKED window leaving its Space went to the back before discovery ever reached it, and what it had
        // pending must die with it: nothing else drains it, and its promotion would front a background tab. But ONLY
        // if it did not merely MOVE: a window going fullscreen joins its new Space and then leaves the old one.
        // Compare against the Space it last joined.
        let movedElsewhere = state.carried.untrackedJoinedSpace[wid].map { $0 != spaceId } ?? false
        guard !movedElsewhere else { return [.log("removed untracked#\(wid) space=\(spaceId) (moved, kept pending)")] }
        state.carried.untrackedJoinedSpace.removeValue(forKey: wid)
        state.carried.recentlyCreated.remove(wid)
        state.carried.pendingFocusPromotion.removeValue(forKey: wid)
        return [.log("removed untracked#\(wid) space=\(spaceId)")]
    }

    /// The creates a transition discounted, for the wids that outlived it: the same reaction a create gets
    /// outside one, in wid order, so a replay is the same every time.
    private static func spaceTransitionEnded(_ state: inout TrackedWindowState) -> [ReducerEffect] {
        let stillUntracked = state.carried.createdInSpaceTransition.filter { state.window($0) == nil }.sorted()
        state.carried.createdInSpaceTransition.removeAll()
        state.carried.recentlyCreated.formUnion(stillUntracked)
        return stillUntracked.map { .discoverWindow(wid: $0) }
    }

    /// The Space-switch reaction, once the 1329/1401 burst settles: refresh the
    /// Space topology + per-window membership (cached for the switcher's hot path), re-read
    /// fullscreen for the current Space (the Safari full-screen-video window emits no resize/move event),
    /// and repaint any open switcher.
    private static func spaceChangeSettled(_ state: inout TrackedWindowState) -> [ReducerEffect] {
        [.refreshSpacesTopologyAndSync, .queryWindowServerState(wids: state.windows.map(\.wid)),
         .refreshUi(wids: widsOnVisibleSpaces(state), onlyWhileSwitcherOpen: false)]
    }

    /// The windows a Space switch gives a reason to recapture: the ones on a Space now on screen. Every capture costs
    /// the OS ~39ms of CPU in its permission service (measured on macOS 27), and recapturing every window on every
    /// switch can exhaust it, see docs/window-tracking/captures.md "Which call takes the picture". Windows elsewhere
    /// keep their thumbnail until they are focused or the switcher opens, which recaptures them all.
    ///
    /// `visibleSpaces` is already current (the leading edge re-read it); membership is read before this pass's own
    /// sync lands, which is fine since a Space switch does not move windows between Spaces.
    private static func widsOnVisibleSpaces(_ state: TrackedWindowState) -> [CGWindowID] {
        state.windows.filter { $0.spaceIds.contains { state.visibleSpaces.contains($0) } }.map(\.wid)
    }

    // MARK: - async read results landing

    /// The apply-side of `Applications.addDiscoveredWindow`, after the shell acquired/discriminated the
    /// window and applied its raw AX/WS attributes. Decisions owned here: what happened to the wid while it was
    /// untracked, its Spaces and on-screen bit, the MRU promotion, the re-render.
    private static func discoveryLanded(_ state: inout TrackedWindowState, wid: CGWindowID, accepted: Bool,
                                        newlyTracked: Bool, spaceMembership: SpaceMembershipObservation,
                                        isOrderedIn: Bool) -> [ReducerEffect] {
        if accepted { state.carried.moveDiscoveryAt.removeValue(forKey: wid) }
        // A not-yet-admitted wid the OS has just CREATED is not a dead wid: a custom AXWindow root can become
        // admissible on its first move/resize. Everything below CONSUMES this wid's pending state, so a latent landing
        // must not spend it.
        guard accepted || !state.carried.recentlyCreated.contains(wid) else { return [] }
        // Consumed whatever the verdict, so that what is remembered for a rejected surface drains itself.
        state.carried.untrackedJoinedSpace.removeValue(forKey: wid)
        let orderedInWhileUntracked = state.carried.orderedInUntracked.remove(wid) != nil
        // A tab that went to the back before its discovery landed. Only a removal the query agrees with says so
        // (nothing, or the same Space it left, which the per-window CGS query reports stale right after): a window
        // placed on ANOTHER Space than the one it left has moved there, by going fullscreen.
        let wentToTheBack = state.carried.pendingSpaceRemoval.removeValue(forKey: wid).map { left in
            guard let queried = spaceMembership.spaceIds else { return false }
            return queried.isEmpty || queried == [left]
        } ?? false
        guard accepted, let i = state.windowIndex(wid) else { return [] }
        let isStaleOnScreen = wentToTheBack || state.carried.offScreen.contains(wid)
        // The shell wrote the WindowServer's minimized tag onto the window, and a Dock restore clears it only
        // when its animation ends, long after the discovery its order-in asked for (~80ms). An order-in since says the
        // window is not minimized, the OS never orders a minimized window in: one seen while the wid was untracked, or
        // the ordered-in bit of a window already tracked when it lands (admitted by attention, or kept on WindowServer
        // evidence and re-acquired), which the shell's write left alone (`testATrackedOrderInSurvivesAStaleLanding`).
        var changed = false
        if state.windows[i].isMinimized, orderedInWhileUntracked || (!newlyTracked && state.windows[i].isOrderedIn) {
            state.windows[i].isMinimized = false
            changed = true
        }
        var effects = [ReducerEffect]()
        if newlyTracked {
            // Seed the ordered-in bit from the same WindowServer row this discovery was discriminated on: no order
            // event ever fires for windows that were open before Glazier.
            state.windows[i].isOrderedIn = isOrderedIn && !isStaleOnScreen
            state.windows[i].spaceMembershipObservation = spaceMembership
        } else if isOrderedIn || orderedInWhileUntracked, !state.windows[i].isOrderedIn, !isStaleOnScreen,
                  state.windows[i].spaceMembershipObservation != .known([]) {
            // The same bit for a window attention admitted before AX described it. It is only ever turned ON here: an
            // order-out or a leave of its last Space since then is newer than the row this landing carries.
            state.windows[i].isOrderedIn = true
            state.windows[i].cgsPhantomLatch = false
            changed = true
        }
        // The real Spaces resolved off-main, over `Window.init`'s current-Space guess. A window attention admitted has
        // the same guess until now, and an empty answer for a window on screen contradicts itself.
        if newlyTracked || state.windows[i].spaceMembershipObservation == .unavailable,
           let spaceIds = wentToTheBack ? [] : spaceMembership.spaceIds {
            state.windows[i].spaceMembershipObservation = .known(spaceIds)
            if wentToTheBack || !spaceIds.isEmpty || !isOrderedIn {
                state.applyWindowSpaces(wid, spaceIds: spaceIds)
                effects.append(.updateScreenId(wid))
            }
        }
        // A window created at 0x0 and sized a millisecond later: the resize reached us while the wid was still
        // untracked, and no later event re-reads the frame, so the window kept 0x0 and its capture never
        // matched (`testADiscoveryWithNoFrameAsksTheWindowServerForOne`).
        if !(state.windows[i].size.map { $0.width > 0 && $0.height > 0 } ?? false) {
            effects.append(.queryWindowServerState(wids: [wid]))
        }
        let wasJustCreated = state.carried.recentlyCreated.remove(wid) != nil
        let promotion = state.carried.pendingFocusPromotion.removeValue(forKey: wid)
        guard newlyTracked else {
            if changed || wasJustCreated || promotion != nil { effects.append(.refreshUi(wids: [wid], onlyWhileSwitcherOpen: true)) }
            return effects
        }
        // Only for a newly tracked window. One attention admitted was already placed by attention at the time it
        // happened, and the user may have moved on since, so a late bump would steal that front.
        if let at = promotionTime(promotion, pid: state.windows[i].pid, wasJustCreated: wasJustCreated) {
            effects += applyFocusAndBump(&state, wid: wid, at: at, .structuralRepair)
        }
        effects.append(.log("discovered new#\(wid) app=\(state.apps[state.windows[i].pid]?.localizedName ?? "?") sp\(state.windows[i].spaceIds) wentToTheBack=\(wentToTheBack)"))
        effects.append(.refreshUi(wids: [wid], onlyWhileSwitcherOpen: false))
        return effects
    }

    /// The time at which a window found now came forward while it was still untracked, or nil when it did not. The time
    /// of the signal and not of the landing: discovery is async, the user may already have focused something else, and
    /// `noteFocus` slots it behind that.
    private static func promotionTime(_ promotion: TrackedWindowState.FocusPromotion?, pid: pid_t,
                                      wasJustCreated: Bool) -> TimeInterval? {
        switch promotion {
        // Armed by a join of the visible Space. For a wid with no create event that can only be saying "the user
        // switched to me". A window being BORN joins that same Space though, and fronting every birth would front
        // windows whatever the user was doing. The app's own focused-window notification names a new window or tab when
        // it really did take keys.
        case .asserted(let at): wasJustCreated ? nil : at
        case let .circumstantial(at, frontmostPid): frontmostPid == pid ? at : nil
        case nil: nil
        }
    }

    /// 4 re-reads at `recheckInterval` (0.4s): longer than any window animation measured.
    static let transparentRereadLimit = 4

    /// A batched WS state query landed (the apply-side of `Applications.updateWindowStatesViaWindowServer`):
    /// write the WindowServer-owned facts. Re-capture
    /// only on-screen windows: a window that just ordered out can't be screenshotted (a capture grabs a
    /// torn-down/blank "skeleton"), so keep its last on-screen frame and just refresh the layout.
    private static func windowServerStateRead(_ state: inout TrackedWindowState, _ snapshots: [WsWindowSnapshot]) -> [ReducerEffect] {
        var changedAny = false
        var toCapture = [CGWindowID]()
        var focusRepairs = [ReducerEffect]()
        // Returned whether or not anything changed: a window still transparent on its re-read changed nothing.
        var rereads = [CGWindowID]()
        for snap in snapshots {
            guard let i = state.windowIndex(snap.wid) else { continue }
            // **Refuse only the stale PAIR, not every `false`.** On a Dock restore the WindowServer's bits settle
            // later than the 815 that already put the window back on screen: the snapshot then says minimized AND
            // off-screen together, both stale. The minimized write below refuses its half; believing the other half
            // would undo the order-in and hide the restored window as a phantom
            // (`testAStaleMinimizedSnapshotAfterADockRestoreKeepsTheOnScreenBit`).
            //
            // Narrow on purpose. A plain `isVisible: false` with no minimized claim corrects a window whose order-OUT
            // we never saw, and that must still land (`testTheWindowServerQueryResyncsTheOnScreenBit`).
            let staleRestorePair = !snap.isVisible && snap.isMinimized
                && !state.carried.offScreen.contains(snap.wid)
            var changed = state.windows[i].position != snap.position || state.windows[i].size != snap.size
                || state.windows[i].isFullscreen != snap.isFullscreen
                || (state.windows[i].isOrderedIn != snap.isVisible && !staleRestorePair)
            state.windows[i].position = snap.position
            state.windows[i].size = snap.size
            state.windows[i].isFullscreen = snap.isFullscreen
            let wasPhantom = state.windows[i].isPhantom
            if !staleRestorePair { state.windows[i].isOrderedIn = snap.isVisible }
            // Alpha, from the same snapshot and for the same reason: it is a fact the WindowServer reports,
            // not a decision of ours, and `PhantomWindowDetector` needs it stated rather than inferred.
            if state.windows[i].alpha != snap.alpha {
                state.windows[i].alpha = snap.alpha
                changed = true
            }
            // On screen and fully transparent is how a window looks for the length of an animation: Finder
            // fades the window a tab is dragged out of, and no event reports the fade ending (macOS 27.0.1). Read
            // only once, the value would stay and hide the torn-out window as a phantom. An invisible reminder
            // window stays transparent, so the re-reads are bounded.
            if snap.isVisible, snap.alpha == 0 {
                let done = state.carried.transparentRereads[snap.wid, default: 0]
                if done < transparentRereadLimit {
                    state.carried.transparentRereads[snap.wid] = done + 1
                    rereads.append(snap.wid)
                }
            } else {
                state.carried.transparentRereads[snap.wid] = nil
            }
            if state.windows[i].isPhantom != wasPhantom { changed = true }
            // Minimized comes from this query, not from an AX read into the window's own app. The bit is LATE to clear
            // on a Dock restore, so a `true` is believed only while the window is off screen; once it has come back,
            // `movedResizedOrOrderedIn` has already ruled. A `false` is always believed: that direction is never
            // stale, so no un-minimize can be missed here.
            if state.windows[i].isMinimized != snap.isMinimized,
               !snap.isMinimized || state.carried.offScreen.contains(snap.wid) {
                state.windows[i].isMinimized = snap.isMinimized
                changed = true
                if snap.isMinimized {
                    let repair = refrontAfterFocusedWindowBecomesUnavailable(&state, wid: snap.wid)
                    // The order has left this window and the app has said nothing. Restored, it is named again, and
                    // that has to count as a move.
                    if !repair.isEmpty { focusRepairs += repair + [.invalidateAttention(snap.wid)] }
                }
            }
            if changed {
                changedAny = true
                if snap.isVisible { toCapture.append(snap.wid) }
            }
        }
        let later: [ReducerEffect] = rereads.isEmpty ? [] : [.queryWindowServerStateLater(wids: rereads)]
        guard changedAny else { return later }
        return focusRepairs + later + [.refreshUi(wids: toCapture, onlyWhileSwitcherOpen: true)]
    }

    /// The off-main Spaces re-query landed (the apply-side of `Applications.syncSpacesState`): backfill the Space
    /// membership from every completed scoped answer.
    ///
    /// A window outside `queried`, or inside it but outside `answered`, keeps what it has, UNLESS the map places it:
    /// only SILENCE is ambiguous. The map is built by enumerating every Space, so a window appended mid-flight usually
    /// IS in it, and skipping that would leave the window on `Window.init`'s current-Space GUESS. See
    /// docs/window-tracking/spaces-and-visibility.md "An empty answer is not a verdict".
    private static func spacesSynced(_ state: inout TrackedWindowState, windowToSpaces: [CGWindowID: [UInt64]],
                                     queried: Set<CGWindowID>, answered: Set<CGWindowID>,
                                     placedByWindowServer: Set<CGWindowID>,
                                     topologyChanged: Bool) -> [ReducerEffect] {
        var effects = [ReducerEffect]()
        var changed = topologyChanged
        for w in state.windows {
            let wid = w.wid, ids = windowToSpaces[wid]
            let scopedAnswer = queried.contains(wid) && answered.contains(wid)
            let positiveEnumeration = ids?.isEmpty == false
            guard scopedAnswer || positiveEnumeration else { continue }
            // CGS named no Space for this wid and the WindowServer says it is on one. Keep the last membership CGS
            // itself reported: stale at worst, and the window stays reachable. The wids the WindowServer does NOT know
            // fall through and are wiped; those are the corpses, and `discardDeadPhantomWindows` removes them
            // outright.
            if ids?.isEmpty == true, placedByWindowServer.contains(wid) {
                effects.append(.log("spacesSync keepPlaced #\(wid) sp\(w.spaceIds) (WindowServer places it, CGS named none)"))
                continue
            }
            guard let ids else { continue }
            if state.applyWindowSpaces(wid, spaceIds: ids) { changed = true }
            effects.append(.updateScreenId(wid))
        }
        guard changed else { return effects }
        effects.append(.refreshUi(wids: [], onlyWhileSwitcherOpen: true))
        return effects
    }

    /// The phantom-detection pass (the apply-side of `Applications.refreshWindowsViaWindowServer`): the CGS verdict
    /// per window via the kernel, latched; re-render only windows whose DERIVED phantom actually flipped.
    private static func cgsWindowListsRead(_ state: inout TrackedWindowState, visible: Set<CGWindowID>,
                                           all: Set<CGWindowID>, queried: Set<CGWindowID>) -> [ReducerEffect] {
        var effects = [ReducerEffect]()
        var changed = [CGWindowID]()
        for i in state.windows.indices {
            let window = state.windows[i], wid = window.wid
            guard wid != CGWindowID(bitPattern: -1), queried.contains(wid) || all.contains(wid) else { continue }
            // No focus exemption: CGS keeps a reopened Electron window tagged invisible for seconds after it
            // is on screen and focused, and the ordered-in bit resolves that case on a fact instead of
            // on "but the user is looking at it".
            state.windows[i].cgsPhantomLatch = PhantomWindowDetector.cgsVerdict(window,
                appIsHidden: state.apps[window.pid]?.isHidden ?? false, inVisibleList: visible.contains(wid),
                inAllList: all.contains(wid), visibleSpaceIds: state.visibleSpaces)
            guard state.windows[i].isPhantom != window.isPhantom else { continue }
            effects.append(.log("PhantomDetect flip #\(wid) isPhantom=\(state.windows[i].isPhantom) (inVisible=\(visible.contains(wid)) inAll=\(all.contains(wid)) isMinimized=\(window.isMinimized) spaceIds=\(window.spaceIds))"))
            changed.append(wid)
        }
        if !changed.isEmpty { effects.append(.refreshUi(wids: changed, onlyWhileSwitcherOpen: false)) }
        return effects
    }
}
