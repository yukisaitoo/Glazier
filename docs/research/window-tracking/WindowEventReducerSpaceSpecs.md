# WindowEventReducer — Space-transition effects — Specs

## Summary

Covers the SPLIT between the two reactions to a Space switch: `spaceTransitionStarted` (the leading edge of
the 1329/1401 burst) and `spaceChangeSettled` (its trailing edge, 250ms later), plus how Space answers are
applied. Specs + Tests without a same-named kernel, like `WindowEventReducerPhantom`: the subject is which
effects each branch emits, not a pure function of its own.

Driven through `WindowEventReducer.reduce` directly: the subject is the exact effect list each branch returns,
which a direct call asserts with exact equality.

## The split

With only a trailing 250ms debounce, the active Space stays stale for ~273ms after every switch (measured
live), and a Cmd+Tab inside that window is filtered, sorted and DISCOVERED against the Space the user had
just left. That is not merely a display filter: `Window.init` defaults a new window to
`[Spaces.currentSpaceId]` and the Space-join branch gates promotion on `visibleSpaces`, so a stale active
Space poisons the model exactly while the arriving Space's windows are being reported.

The reaction is therefore split by cost:

- the topology is **a fact that flips** — one CGS round-trip (p50 0.097ms, measured), valid immediately
  because CGS already answers with the new Space at the first 1329. It goes on the leading edge, which emits
  exactly `[.refreshSpacesTopology]` and writes nothing on the model itself.
- per-window membership and the WindowServer state re-query are **a state that settles** — they are what the
  transition's window storm is churning, so an early answer is a wrong answer that has to be re-taken. They
  stay on the trailing edge, with the shortcut re-check and the repaint.

**The leading edge must NOT repaint.** Painting the instant the Space flips draws the transition's window
storm mid-churn: the per-window membership and the WindowServer re-query have not run, so the list is filtered
and sorted against facts that are about to change, and the user watches it re-order under them.

The settled repaint recaptures only the windows on a Space now on screen. Each capture costs the OS three
signature validations in its permission service, and recapturing every window on every switch was enough to
exhaust it on a busy desktop and make macOS ask for Screen Recording again. Windows elsewhere keep
their thumbnail until focused or until the switcher opens.

## Scope and completion are separate facts

`syncSpacesState` captures the tracked wid list on main, does its Space enumeration plus per-window backfill
off-main, and applies the result when it lands. A window discovered in that gap is in the model but was never
part of the question. Treating that silence as an answer turns it into a verdict — "CGS places this window
nowhere", the strong phantom signal — and hides a window whose own discovery had just read its Space
correctly. The input carries both the wids in the issue-time scope and the wids for which a query actually
completed:

- a window outside `queried` keeps its Space;
- a window inside `queried` but outside `answered` keeps its prior Space — attempted is not answered;
- a completed `[]` is an explicit negative: it turns the window phantom and feeds the dead-window sweep;
- an answer is applied even to a window it never asked about. The map is built by enumerating every Space,
  not from the queried list, so a window appended mid-flight is usually in it; skipping is for silence, and
  dropping a fact we hold would leave the window under the current-Space guess its discovery fell back on.

## An empty Space answer is not evidence on its own

`CGSCopySpacesForWindows` answers a non-NULL **empty** array for a wid CGS has no record of at all (measured
on macOS 26: wid 0, 1, 999999 and UINT32_MAX all answer `[]`). So "this window is on no Space", "there is no
such window" and a read that found nothing arrive as one value, and the strong phantom signal would hide the
window on all three, permanently, since nothing re-derives membership afterwards. `syncSpacesState`
corroborates the wids it could not place against the WindowServer, which omits a wid it does not know and
reports a non-zero `spaceTypeMask` for one it places, and passes the contradictions to the reducer. A window
the WindowServer places keeps the last membership CGS itself reported — stale at worst, where the
alternatives are hiding it with no recovery path or inventing a Space other rules would read as truth. A real
answer always beats the keep, so a window that genuinely changed Space is not frozen at its old one.

## A transition that never commits, and transitions that overlap

An **abandoned swipe** — fingers travel below the Dock's commit threshold and lift — fires the transition's
leading edge and then settles on the Space it started from. The WindowServer genuinely begins moving windows
in between, so this is not a no-op at the event layer, only at the answer layer. The model ends where it was:
same current Space, same visible Spaces, same windows. The reducer cannot tell an abandoned transition from a
completed one, so the settled pass re-queries either way and both converge on the answer rather than on a
guess.

Swipes faster than the animation put two leading edges back to back with no settle between them. The edge
holds no per-transition state, so the second is exactly the first.

## Whole topology snapshots apply in issue order

Space queries run on a concurrent lane. Each receives a `QueryIssueOrder` token before leaving main, and only
the newest issued answer may replace `Spaces` topology (the token's own tests are in
`QueryIssueOrderTests.swift`). A response cannot become newer merely by reaching main
last. Every reactive topology read advances the fence, including the leading edge of a later Space transition.

Which Space each window is on has a fence of its own (`SpaceSyncFence`), advanced only by the syncs that read it. A
topology-only read issued while `Applications.syncSpacesState` is in flight therefore replaces that sync's topology
and nothing else; an open switcher makes such a read right after every Space change. A newer sync replaces the whole
answer. A window whose 1325 or 1326 arrives while the sync runs is left out of it: the event is newer than what the
sync has read. A screen-parameter change starts a sync too, since a display can come back with its Space renumbered.

## `Spaces.currentSpaceId` follows `NSScreen.main`

`currentSpaceId` is the current Space of the display `NSScreen.main` names. Per AppKit behaviour noted in
AltTab (not measured here), that is the primary display while a fullscreen app is active on another
display, so with two displays it can name the primary display's Space while the user is in a fullscreen Space
on the secondary. Its readers carry that gap: `Window.init`'s default Space (corrected when discovery or
`syncSpacesState` lands) and `TrackingEngine.spaces()`. The focus path's cross-Space repair names it only for a window
of the same display (`OriginSpacePolicy`), so a Space left on another display is not repaired.
A reader that needs what is on screen uses `visibleSpaces`.

## A window admitted on attention learns its Space when its discovery lands

Exact attention (a click, AltTab's own target, an app's focus notification) can admit a window from its
WindowServer row before AX discovery describes it. That discovery then lands for a window that is already
tracked, so it is not `newlyTracked`, and must still record the membership it read for a window whose
membership was never observed. Left `.unavailable`, the app-side close check reads it as "outside the query's
scope", and a window the app had already confirmed closed stays in the switcher until the WindowServer
retires its surface — which a macOS 26 Finder window delayed past 30s (measured 2026-10-04). A window whose
membership is already known keeps it: live Space events are newer than the discovery's read.

## A window discovered with no frame asks the WindowServer for one

An app can create a window at 0x0 and size it a millisecond later. The resize then reaches AltTab while the
window is still untracked, and nothing re-reads the frame afterwards, so a landing with a zero-size frame
queries the WindowServer for that window (macOS 26, 2026-10-05). A landing with a real frame adds no query.

## A member that left a fullscreen group lends the group nothing

A tab dragged out of a fullscreen window onto its own fullscreen Space keeps the group's membership until the
reconcile pass unlinks it. A representative still waiting for its own capture borrows a sibling's thumbnail,
and only from the members left after that unlink: the departed tab is a separate window by then, and its pixels
on the group's tile would show the wrong window.

## In Glazier: every Space change reads the topology, and a transition has an end

Two rules here are Glazier's and not the fork's. Both exist because an instant Space switch lands in about 50 ms and the next can follow at once, and because Dock previews and snapping need a window before the switcher is next opened, which is what rescans every window.

- **Every 1329/1401 is a leading edge.** The fork takes "not already in a transition" as the sign of a new switch. With switches 60 ms apart the transition never ends between them, so only the first would re-read the topology and `visibleSpaces` would sit on the first stop until the burst settled. `WindowServerEvents` dispatches `spaceTransitionStarted`, which asks for the read, for every one. The read is the cheap half, and `testOverlappingTransitionsAreIdempotent` already holds the reducer to treating a second one like the first.
- **`spaceTransitionEnded`.** A create that arrives in a transition is remembered (`Carried.createdInSpaceTransition`) and dropped again by its destroy. When the 0.5 seconds are over, the wids still there and still untracked get the discovery a create outside a transition gets at once, and are entered in `recentlyCreated` so their arrival is not read as attention. Without it a window opened right after a switch stays untracked until the next full inventory: it sends no further event.

The times are the pure `SpaceTransitionPolicy`. It also takes "a switch was posted", which starts the marking before the window server announces anything and ends by itself after a second if nothing is announced.
