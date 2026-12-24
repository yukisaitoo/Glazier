# SchedulingPolicy — Specs

## Summary

`SchedulingPolicy` holds pure timing and budget decisions for throttling, AX retries and brute-force scans,
testable without real clocks or queues:

- **`ThrottleDecision`** — for one `throttleOrProceed` call: run on the leading edge, or (within the
  window) schedule a single trailing run and coalesce the rest. Used by `ThrottleSlot`.
- **`ThrottleSlot`** — one key's last-run time and the latest pending work. Used by `Throttler` and
  `ThrottlerWithKey`.
- **`RetryPolicy`** — backoff schedule, give-up, and what each AX call outcome does next and to its app.
  Used by `AxCallScheduler`.
- **`AxCallBook`** — `AxCallScheduler`'s per-key bookkeeping: one call per key, the latest request behind it,
  and generations that make a superseded attempt stale.
- **`InFlightCap`** — at most N items per owner at once, the rest parked in arrival order. Used per pid by
  `AxCallScheduler` (3) and by the window-command lane (`BackgroundWork.addCommand`, 2).
- **`SurfaceAcquisitionPolicy`** — may the inventory sweep spend another brute-force acquisition on a
  WindowServer surface it has repeatedly failed to find an AX element for?
- **`InactiveTabScanPolicy`** — may we brute-force an app's AX tree for the inactive tabs its AXTabGroup named
  but we hold no window for, and WHERE should that sweep start? That walk is the ONLY way to adopt an
  inactive tab (it appears in no per-Space CGS list) and it is expensive, so it is gated per requesting window on the
  SITUATION: the untracked titles plus the app's window count, which is what says whether anything has
  changed since we last looked. Used by `InactiveTabDiscovery.scan`.
- **`AxTraversalPolicy`** — the 250ms time budget and start anchor for private AXUIElementID sweeps. Used by
  `AXUIElement`'s brute-force walk and `InactiveTabDiscovery.scan`.
- **`CaptureOrder`** — on-screen tiles first in a capture burst. Used by `WindowCaptureScreenshots`.

## ThrottleDecision

- No prior fire, or the window has elapsed → run now (the window resets).
- Within the window with no tail pending → schedule one tail for the remaining time; with a tail pending →
  coalesce. A burst yields one leading run, one tail, and coalesces the rest.
- A clock that went backwards runs now.

## ThrottleSlot

One key's throttle state, holding the work its pending tail will run. The tail runs the LATEST work offered:
callers pass closures that carry values, and running the one that scheduled the tail would apply a burst's
second value and drop its last, leaving a window with a stale title.

- The tail counts as a run: the next call inside the window after it schedules a new tail.
- A leading-edge run empties the slot and retires the queued tail, so a tail its queue ran late cannot land
  older work over newer, nor run newer work before its own tail is due.
- A reset makes the next offer a leading edge again and retires the tail queued for the abandoned window.

## RetryPolicy

Retry 0/1/2/3/4… waits 200ms / 1s / 2s / 5s / 5s; counts past the last step clamp to 5s and negative counts
floor to the first step. Elapsed ≥ 60s gives up.

What an attempt's outcome does:

- Success completes the call and lifts the app's quarantine.
- A permanent no-answer (`AxError.noAnswer`) completes the call. It is not retried and leaves the app's
  quarantine as it was.
- A timeout (`.appUnresponsive`) is retried, and is the only outcome that quarantines the app: its calls move
  to the retry lane until one succeeds. Unhealthy is a property of the app, learned only from a real timeout.
- A timeout in a call that must not be asked again (`.appUnresponsiveDoNotRetry`) quarantines and completes. A
  notification subscription has its own retry schedule, a title read asks a question that has moved on, and the
  inventory sweep comes again with the next opening of the switcher. A block given to `TrackingEngine.act` runs
  once: a snap that arrived a minute after its key press would move a window nobody is asking about. A block that
  swallows its timeout and returns normally counts as a success and lifts the quarantine of an app that is still
  hung. One that learned nothing of the app, as a scan for tabs that found none, ends as a permanent no-answer.
- A "retry later" (`.retryLater`: the screen is locked, a subscription failed in a way that may pass, or the
  app refused the liveness second opinion's window-list read) is retried the same way but never quarantines.
  The liveness refusal is retried rather than dropped because giving up could leave a closed window listed for
  seconds or for good: Finder keeps its CGWindow, so no WindowServer destroy arrives.
  A lock longer than the budget gives up and leaves the app on the shared lanes.
- A retryable failure with a newer request queued on its key completes instead, so that request starts now
  rather than after the backoff, unless the request is for the same app and that app is quarantined (below).

## AxCallBook

- A key runs one call at a time and keeps only the latest request behind it; a finished call starts that
  request under a new generation, or releases the key.
- A request on a key that is only waiting out a backoff starts at once under a new generation, with a fresh
  retry count and budget. The old call's delayed retry then finds its generation gone and does not run. Only
  waiting counts: once the retry runs, a request queues behind it, so two calls for one key never overlap.
- Except for a quarantined app: a request for the same pid keeps the key's backoff. It waits as the pending
  call and replaces the old call at its retry, keeping the retry count and budget. Otherwise a key asked on
  every summon would run 1s timeouts back to back against a wedged app and fill the retry lane.
- A process exit releases every key whose call is addressed to it, whatever the call is doing: parked on the
  in-flight cap, running, or waiting to retry. The exit drops the parked calls, and nothing else would ever
  finish those keys, so the Dock's fixed keys after a Dock restart, or any per-pid key after pid reuse, would
  never run again. A stale call that is still running cannot quarantine the pid afterwards. A pending request
  addressed to another process starts at once. A pending request addressed to the dead process on another
  process's key (the Dock's keys, `badges`) is dropped.

## InFlightCap

- Up to the limit per owner run at once; owners never wait on each other.
- A finished item hands its slot to the owner's oldest waiting item; the slot count does not drop.
- Removing an owner forgets its slots and drops what waits. A late finish for it cannot go negative.

## InactiveTabScanPolicy

The outcome of a scan is what gets recorded, and a situation (the untracked titles plus the app's window
count) gets a small budget rather than one shot: an app's AX tree that is not ready yet at launch makes the
first attempt fruitless. Measured live: with one shot, 82 tab reads named untracked tabs and the scan
adopted nothing, against 57 adoptions in a run whose first attempt happened to land.

- Three fruitless attempts on one situation are permitted. Past that cap the tree is left alone, because
  fruitless is ORDINARY, not an error: Finder destroys a backgrounded tab's window, so its AXTabGroup
  routinely names tabs with no window to find.
- Any change to the app's window set (a tab adopted, opened or closed) moves the titles or the count, and
  makes the window eligible again however exhausted the last situation was. It starts from the anchor then: after a few
  fruitless sweeps the cursor is far above the ids where a new tab's element is.
- The budget and the cursor belong to the window whose tab bar named the tabs. With one record per app, two tabbed
  windows would overwrite each other's on every turn, and neither would reach its cap or keep its cursor.
- A scan that adopted something spends no budget; only a fruitless attempt consumes it, and a fresh
  situation restarts it.
- The sweep starts near the app's own elements, not at 0. It walks AXUIElementIDs one by one under a
  wall-clock budget, so it covers a WINDOW of the id space. Measured live: three attempts from 0 covered
  ids `0..<30000` (~9.7k per 250ms) while Finder's window elements sat at ~31000. A tab's window element is
  minted when the tab is, so an app's windows cluster in a narrow band that a window we already track
  names; anchoring a margin below it finds them in a single attempt.
- A retry in the same situation resumes from the cursor of the last fruitless attempt, which beats the anchor. An adoption clears
  the cursor, so the next sweep re-anchors on the windows tracked by then.
- A sweep stops once it has as many title matches as there are untracked tabs, and the caller drops the
  ones parked on another window of the same app. The cursor steps over them. With a cursor shared by the app that made
  two tab groups uncrossable (measured on a cold launch with Finder holding two 3-tab groups: six tabs came back as the
  two active ones); with one per window, the other window's own sweep starts from the anchor and finds them.

## SurfaceAcquisitionPolicy

The same bounded, situation-keyed budget over the OTHER brute-force: the inventory sweep acquiring AX
elements for WindowServer surfaces it holds none for. Other-Space acquisition uses a remote-token sweep
capped by WALL CLOCK; eligible surfaces of one process share that 250ms traversal, but an unresolved process
set does not fail fast and must have a finite retry budget. Measured on a 4-window desktop, twelve such
surfaces existed (Dock, Spotlight, Control Center, WallpaperAgent, BetterDisplay, CopyQ, a Chrome surface,
PAH_Extension) and none was a window.

- A surface with no failure on record is always attempted. A failure is not a verdict: the situation keeps
  three attempts, because an app still building its accessibility tree at launch fails transiently. Past
  the cap the sweep leaves it out of subsequent process batches.
- The app gaining or losing a window restarts the budget; the counter is per situation, not cumulative.
- A situation's first and third attempts walk from id 0; its second walks from a margin below the lowest
  element id the app is known by (its tracked windows and the windows it just published), like the
  inactive-tab sweep. Id 0 reaches a window older than every known one (measured: Firefox's only window
  root at id 43); the anchor reaches a long-lived app's windows past the ids one 250ms walk from 0 covers.
  In a batch, the most-tried surface decides which attempt it is.
- **Only the inventory sweep is gated.** A surface that changes state reaches `Applications.discoverWindow`
  on its own event, through the cheap `kAXWindows` route with no brute-force, so refusing the sweep cannot
  make a window undiscoverable.
- **The caller owns the case a window set that never changes cannot judge**: it records no failure reached
  while the screen is locked, and drops a process's records once it starts answering accessibility again.
  Otherwise a wake writes off every window AltTab did not already hold an element for, and a quiescent
  background app never moves its window set to earn another attempt.

## Accessibility traversal

`AxTraversalPolicy.scan` visits candidates within a 250ms slice, with no numeric ID or candidate ceiling.
Callers that restart at zero can reach high, sparse IDs while time remains. If the deadline refuses an IPC,
the resume cursor names that unfinished candidate. A completed inspection, including a missing private
element, advances the cursor, up to the end of the UInt64 id range.
