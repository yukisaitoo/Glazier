# Window lifecycle — Specs

WindowServer owns the physical surface; AX owns the app-side element; neither may silently stand in for the
other. The reducer records `unverified`, `alive`, `axElementEnded`, `replacementPending`, `surfaceEnded`, and
`confirmedClosed` so an element generation ending is separate from a user-facing window ending.

## AX element end

`AXUIElementDestroyed` moves the window to `axElementEnded` and requests reconciliation. A fresh element for
the same wid heals it to `alive`. Independent WindowServer absence, a scoped non-tab AX absence with a retained
surface, a positive tab-count shrink, or a tab group no published window hosts any more may confirm closure.
Unknown, other-Space, and incomplete answers remain `replacementPending`. The join is time-bounded and late
results cannot revive a completed verdict: a found replacement or physical absence can decide from partial
evidence; any other partial result stays inconclusive. When it was the app that gave no answer, a window that is no
tab goes to the liveness probe, which asks for up to a minute (`AxElementEndPolicy.asksAgain`): an app that is busy
right after a close and keeps the surface sends nothing more. Tabs stay out, because the probe hands them back here.

A tab needs positive evidence: a still-published sibling whose tab bar lost a tab and does not still name this one, or no published window on a
Space the group was on still carrying the group's `AXTabGroup` (a whole-group close, where Finder keeps the
last surface). Every sibling is asked whether it is still published, even for a tab with no count of its own,
and a live sibling rules out the whole-group close.

An absence from the app's list is weighed when it lands (`MissingWindowPolicy`, for this path and for the liveness
probe). It is void while the screen is locked, when every app publishes zero windows, and when a Space changed since
the app was asked, because nobody knows then which Spaces the list is about. A void absence condemns nothing: the
window is probed again after the unlock or once the Space has settled. The probe never judges a tab by its absence
either: it hands the tab to this reconciliation. No other event is coming then, so two more facts count: a group
with every member on no Space is covered, and fewer tabs than the group has members is a shrink.

While the join runs, a window whose surface was also ordered out is left out of the switcher: to the user it
is closed already, and an alt-tab right after closing an Electron window must not draw it. One still on screen
stays. A hidden app also keeps its window: WeChat ends its accessibility element on hide without closing
the window, so only WindowServer absence can condemn it until the app is shown again. An inconclusive
reconciliation restores ordinary filtering.

## WindowServer surface end

An 804 definitively retires that surface and removes its live `Window`, but keeps a two-second semantic
retirement record containing MRU time, creation order, thumbnail, group membership, and whether it represented
the app's focus. A new wid may inherit those facts only when it belongs to the same process and its AX element
is explicitly equal. Any window focused more recently than the retired window, in any app and whether before or
after the retirement, keeps the replacement from taking the front; the app's `focusedWindow` then stays empty
until its next focused-window read. The matching is the shell's (`Windows.restoreSurfaceContinuity`), and what is
inherited is decided by `TrackedWindowState.inheritRetiredSurface`, pinned by `TrackedWindowStateTests`.

Process exit clears pending AX facts and surface retirements immediately.

## Observability ceiling

If a custom app retains both its AX element and WindowServer surface, posts no meaningful transition, and the
user action was not observed, AltTab cannot know that the user considers the window closed. No provider
priority or extra same-subsystem query can manufacture that fact.
