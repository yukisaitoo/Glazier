import Cocoa

/// The IO seam between the live model (`Windows.list` and its `Window` objects) and the pure `WindowEventReducer`: SNAPSHOT the live model into a `TrackedWindowState`, run the reducer, APPLY
/// the resulting state back onto the live objects, EXECUTE the effects. Runs synchronously on the main
/// thread, so the snapshot can't race the model.
///
/// The per-window half of that is ONE value, not a field list: a live `Window` holds its `TrackedWindow`
/// (`Window.tracked`), so snapshot reads it and apply hands the reduced one back whole. Everything else on
/// `Window` (thumbnail pixels, AX element, screenId…) stays shell-owned and is touched through effects.
class TrackedWindowStateBridge {
    /// Orchestration state with no live-model home — what happened to wids not tracked yet, the
    /// off-screen set — parked here between dispatches. See `TrackedWindowState.Carried`.
    static var carried = TrackedWindowState.Carried()
    /// How long the shell waits before the re-reads `WindowEventReducer.transparentRereadLimit` bounds.
    private static let recheckInterval: TimeInterval = 0.4

    /// Snapshot → reduce → apply → execute, in one call — the shell's one entry point into the reducer.
    static func dispatch(_ input: ReducerInput) {
        Applications.invalidateWindowStateReads(for: input)
        if case .spaceMembershipChanged(let wid, _, _, _, _) = input { Applications.windowChangedSpace(wid) }
        var state = snapshot()
        RescanAudit.recentInputs.append(input, at: state.now)
        var effects = WindowEventReducer.reduce(&state, input)
        // **The attention decision lands inside the SAME dispatch.** Deferring it to the next runloop turn
        // would let the switcher draw one frame from the old focus order: a stale preselected tile.
        let attention = AttentionEngine.dispatched(input)
        if let pid = attention.readPid { effects.append(.readFocusedWindowOnActivation(pid: pid)) }
        if let wid = attention.wid {
            let committed = ReducerInput.attentionCommitted(wid: wid, at: state.now)
            Applications.invalidateWindowStateReads(for: committed)
            RescanAudit.recentInputs.append(committed, at: state.now)
            effects += WindowEventReducer.reduce(&state, committed)
        }
        apply(state)
        execute(effects)
        logDecisions(input, effects)
    }

    /// The reduction's `.log` facts are JOINED into a single line rather than printed one by one. One user
    /// action produces one input, and one input can decide several things (a Space delta, an MRU bump) — lines that
    /// only mean anything read together, interleaved in the log with whatever else was happening. One line per event
    /// is what a capture is actually read as.
    private static func logDecisions(_ input: ReducerInput, _ effects: [ReducerEffect]) {
        guard Logger.debugEnabled else { return }
        let facts = effects.compactMap { effect -> String? in
            if case .log(let line) = effect { return line }
            return nil
        }
        // A raw WindowServer event is logged even when it decided nothing — that bare "this event arrived,
        // for this wid" is how a capture shows an event being IGNORED (muted mid Space-transition, an
        // untracked wid, a focus that didn't bump). The async read results are not: those
        // land on their own schedule (a resize drag re-queries WS state continuously), and saying "nothing happened"
        // that often is noise.
        guard !facts.isEmpty || isWindowServerEvent(input) else { return }
        let line = facts.isEmpty ? describe(input) : "\(describe(input)) | \(facts.joined(separator: " | "))"
        Logger.debug { line }
    }

    private static func isWindowServerEvent(_ input: ReducerInput) -> Bool {
        switch input {
        case .windowCreated, .windowDestroyed, .windowMovedOrResized, .windowOrderedIn, .windowOrderedOut,
             .windowFocused, .spaceMembershipChanged, .spaceTransitionStarted, .spaceChangeSettled,
             .spaceTransitionEnded, .appActivated:
            return true
        case .attentionCommitted:
            return false
        case .discoveryLanded, .titleChanged, .windowServerStateRead, .spacesSynced,
             .axFocusedWindowRead, .livenessConfirmedDead, .axElementEnded, .axElementReconciled,
             .cgsWindowListsRead, .axFocusedWindowReadFailed:
            return false
        }
    }

    /// The input as a short log prefix: the case name and its wid, not the whole associated-value dump.
    static func describe(_ input: ReducerInput) -> String {
        if case .windowServerStateRead(let snapshots) = input {
            return "windowServerStateRead \(snapshots.map { "#\($0.wid)" }.joined(separator: ","))"
        }
        // These carry a row for every window and name none.
        switch input {
        case .spacesSynced: return "spacesSynced"
        case .cgsWindowListsRead: return "cgsWindowListsRead"
        default: break
        }
        let full = String(describing: input)
        guard let paren = full.firstIndex(of: "(") else { return full }
        let name = String(full[..<paren])
        guard let wid = full.range(of: #"wid: (\d+)"#, options: .regularExpression) else { return name }
        return "\(name) #\(full[wid].dropFirst(5))"
    }

    /// Builds a FRESH `TrackedWindowState()` per dispatch; reducer memory is parked wholesale as `state.carried` (why
    /// it must be: `TrackedWindowState.Carried`). Everything else is a PROJECTION rebuilt from the live model:
    /// `Windows.list`, the app list, the `Spaces` topology, the frontmost pid.
    static func snapshot() -> TrackedWindowState {
        var state = TrackedWindowState()
        state.windows = Windows.list.map(\.tracked)
        for app in Applications.list { state.apps[app.pid] = app.state }
        state.carried = carried
        state.visibleSpaces = Spaces.visibleSpaces
        state.frontmostPid = Applications.frontmostPid
        // The time of the input about to be reduced. Stamped here so no reducer branch reads a clock itself
        // (a pure reducer can't) yet every MRU write can say WHEN it happened — see `TrackedWindowState.now`.
        state.now = ProcessInfo.processInfo.systemUptime
        return state
    }

    /// Write the reduced state back onto the live model; one record per window.
    static func apply(_ state: TrackedWindowState) {
        carried = state.carried
        Applications.frontmostPid = state.frontmostPid
        for window in state.windows { Windows.byWindowId[window.wid]?.tracked = window }
    }

    private static func execute(_ effects: [ReducerEffect]) {
        for effect in effects {
            switch effect {
            case .discoverWindow(let wid):
                Applications.discoverWindow(wid)
            case .probeWindowLiveness(let wid):
                if let w = Windows.byWindowId[wid] { WindowCloseConfirmation.removeIfClosedAfterOrderOut(w) }
            case .readTitle(let wid):
                if let w = Windows.byWindowId[wid] { Applications.refreshWindowTitle(w) }
            case .queryWindowServerState(let wids):
                Applications.updateWindowStatesViaWindowServer(wids)
            case .queryWindowServerStateLater(let wids):
                DispatchQueue.main.asyncAfter(deadline: .now() + recheckInterval) {
                    Applications.updateWindowStatesViaWindowServer(wids)
                }
            case .applyFocus(let wid):
                if let w = Windows.byWindowId[wid] {
                    w.application.focusedWindow = w
                    TrackingHooks.focusedWindowChanged()
                }
            case .invalidateAttention(let wid):
                AttentionEngine.windowInvalidated(wid)
            // The hook is told of every change. `onlyWhileSwitcherOpen` is about the pictures alone: with no UI
            // up that shows them, such a change names no window to capture again.
            case .refreshUi(let wids, let onlyWhileSwitcherOpen):
                let capturesToo = !onlyWhileSwitcherOpen || WindowThumbnails.isUiOpen
                TrackingHooks.windowsChanged(capturesToo ? wids.compactMap { Windows.byWindowId[$0] } : [])
            case .removeWindow(let wid):
                if let w = Windows.byWindowId[wid] { Windows.removeWindows([w]) }
            case .reconcileAxElementEnd(let wid):
                WindowCloseConfirmation.reconcileAxElementEnd(wid)
            case .retireSurface(let wid):
                Windows.retireSurfaceForReplacement(wid)
            case .deferCaptureUntilRestoreEnds(let wid):
                if let w = Windows.byWindowId[wid] { WindowThumbnails.deferCaptureUntilRestoreEnds(w) }
            case .refreshSpacesTopology:
                Spaces.refresh()
            case .refreshSpacesTopologyAndSync:
                Applications.syncSpacesState()
            case .updateScreenId(let wid):
                Windows.byWindowId[wid]?.updateScreenId()
            case .readFocusedWindowOnActivation(let pid):
                FocusedWindowReads.onActivation(pid)
            case .log:
                break  // joined into one line per input by `logDecisions`
            }
        }
    }
}
