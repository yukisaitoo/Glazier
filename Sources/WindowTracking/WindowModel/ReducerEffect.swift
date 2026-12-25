import CoreGraphics

/// A request the reducer makes of the shell — every side effect of the orchestration. The shell executes
/// them verbatim, so the reducer decides WHAT happens and the shell only does it.
enum ReducerEffect: Equatable {
    /// acquire + discriminate a possibly-new wid (`Applications.discoverWindow`)
    case discoverWindow(wid: CGWindowID)
    /// AX-probe a just-ordered-out window; feeds back `livenessConfirmedDead` only when the app also stopped
    /// listing the wid (`WindowCloseConfirmation.removeIfClosedAfterOrderOut`)
    case probeWindowLiveness(CGWindowID)
    /// per-window AX read of the title and the title bar's buttons; feeds back `titleChanged`
    /// (`Applications.refreshWindowTitle`)
    case readTitle(wid: CGWindowID)
    /// batched WS geometry/fullscreen query; feeds back `windowServerStateRead`
    /// (`Applications.updateWindowStatesViaWindowServer`); one active batch plus a deduplicated pending set
    case queryWindowServerState(wids: [CGWindowID])
    /// the same query, after the length of an OS animation (`TrackedWindowStateBridge.recheckInterval`)
    case queryWindowServerStateLater(wids: [CGWindowID])
    /// set `application.focusedWindow` and say that the focus moved
    case applyFocus(CGWindowID)
    /// Forget that the app named this window as its focused one (`AttentionDriver.windowInvalidated`)
    case invalidateAttention(CGWindowID)
    /// `TrackingHooks.windowsChanged(wids)`: capture `wids`, then repaint whatever is open.
    /// `onlyWhileSwitcherOpen` skips the capture unless a UI that shows pictures is open; without it the
    /// capture runs with everything closed as well. The shell passes every change on: see
    /// `TrackedWindowStateBridge`.
    case refreshUi(wids: [CGWindowID], onlyWhileSwitcherOpen: Bool)
    /// remove the window from the live model (`Windows.removeWindows`, view/scheduler/subscription cleanup)
    case removeWindow(CGWindowID)
    case reconcileAxElementEnd(CGWindowID)
    /// Preserve a short semantic shell before a WindowServer surface is removed. It may be transferred only
    /// to a new wid whose AX element is explicitly equal.
    case retireSurface(CGWindowID)
    /// hold every capture of this window until its restore animation is over, then take one
    /// (`WindowThumbnails.deferCaptureUntilRestoreEnds`)
    case deferCaptureUntilRestoreEnds(wid: CGWindowID)
    /// re-read the Space topology alone (`Spaces.refresh` — one CGS round-trip, 0.1ms p50), so the switcher
    /// filters and sorts against the Space being ARRIVED on. Fires on the leading edge of a transition.
    case refreshSpacesTopology
    /// refresh Space topology + per-window membership after a Space change settles (`Applications.syncSpacesState`).
    /// Queried off-main, so both are current only once `spacesSynced` comes back. An answer older than a later sync
    /// is dropped (`SpaceSyncFence`), and that later one comes back.
    case refreshSpacesTopologyAndSync
    /// re-derive `screenId` from the window's fresh `spaceIds` (`Window.updateScreenId` — an
    /// `NSScreen`-coupled read the reducer can't do)
    case updateScreenId(CGWindowID)
    /// the model has no focused-window fact for the process an activation named; issue its bounded AX read
    /// (`FocusedWindowReads.onActivation`)
    case readFocusedWindowOnActivation(pid: pid_t)
    /// One fact about what this input decided. The shell joins them into one line per input
    /// (`TrackedWindowStateBridge.logDecisions`); the replay harness records them individually as the step's trace.
    case log(String)
}
