# Calls to other apps

Almost everything window tracking wants to know, it has to ask another process. Asking is slow, and the other side may be hung. This file says how the asking is organised so that one stuck app never holds up the rest. The rules that concern a single function are in its comment: `AxCallScheduler`, `CgsCallScheduler`, `BackgroundWork` and the pure types `AxCallBook`, `RetryPolicy`, `InFlightCap`, `SurfaceAcquisitionPolicy`, `AxTraversalPolicy` and `AxSubscriptions`.

## One hung app never holds up the others

An Accessibility call waits for the app it asks. If the app is busy, the call holds its worker thread for one second, the timeout that is set for the whole process. An app with 12 windows is asked about 12 windows, so without limits one hung app could take every worker there is.

- **Lanes.** Calls run in one of three pools: first tries (8 workers), bulk scans (6) and retries (6). macOS lends the caller's priority to the app that answers, so a lane's priority also decides how fast apps answer it. Window server reads have a pool of their own (4), because they never wait on an app.
- **At most 3 calls per app** run at once, over all lanes. Window commands such as close and minimise have a separate pool of 4 and a limit of 2 per app. Bringing a window forward is never limited: the user is waiting for it.
- **One call per key.** A key names a question, such as "the title of window 12". While one is running, only the newest request behind it is kept. So a slow app is asked less often, and a quick one is not held back.
- **Quarantine.** An app whose call timed out has all its calls moved to the retry lane, until one succeeds. Giving up on a call does not end the quarantine, or an app that is hung for good would be declared healthy once a minute.

## What an answer means for the next question

| Outcome | Asked again? | Quarantine |
| --- | --- | --- |
| It worked | No | Ends |
| The app has no answer: a dead element, an attribute it does not have | No | Unchanged |
| It timed out | After 0.2, 1, 2, then every 5 seconds, for up to 60 | Begins |
| It timed out, and the question must not be asked twice | No | Begins |
| Nothing could be learned, which says nothing of the app: the screen is locked, or the app refused a read that is still owed | On the same schedule | Unchanged |

Some calls are not asked twice (`appUnresponsiveDoNotRetry`), because something else asks again or the answer would come too late:

- A subscription has its own schedule, below.
- A search by number comes again with the next opening of the switcher.
- A read of the title, or of the Dock's hovered icon, asks about a moment that has passed.
- A block given to `TrackingEngine.act` is a user's command: a snap that arrives a minute after its key press would move a window nobody is asking about.

Three things to know about the edges:

- A newer request for the same key replaces a call that waits to be retried, and starts at once. **Not for a quarantined app:** a key that is asked on every opening of the switcher would then run one timeout after another and fill the retry lane.
- A block that swallows its own timeout and returns counts as a success, and lifts the quarantine of an app that is still hung.
- A screen lock longer than 60 seconds uses up the budget, and leaves the app on the shared lanes.

The one read that is retried although the app refused it is the second opinion on whether a window still exists. Giving up there could leave a closed window listed for good: Finder keeps the window server's side of it, so no destroy event ever comes.

## Searching an app's elements by number

A window on another Space cannot be asked for. See docs/research/window-tracking-facts.md "No call turns a window number into an element". What is left is to try element numbers one by one and ask each "which window are you in?". That is a sweep.

- **A sweep is bounded by time, 250 ms, and not by a highest number.** Numbers have 64 bits and a long-running app's windows sit at high, scattered ones. One sweep covers some 9,700 numbers.
- **Where it starts decides whether it finds anything.** Three sweeps from 0 covered 0 to 30,000 and found nothing, while Finder's windows sat at about 31,000. An element is numbered when its window is made, so an app's windows lie close together. A sweep starts 4,000 below the lowest window already known.
- **Three tries for one situation, then no more until something changes** (`SurfaceAcquisitionPolicy`). The situation is the app's set of windows. One try is too few: an app that has just started has not built its elements yet. Unlimited tries are no better, because finding nothing is ordinary: on a desktop with four windows, twelve surfaces without an element were none of them windows (the Dock, Spotlight, Control Center and the like).
- **One sweep looks for all of an app's missing windows.** The tries start from 0, then from below the lowest known window, then from 0 again, because a window can be older than every known one. Firefox's only window sat at number 43, under descendants numbered up to 14,000.

Only the search is limited, never an event. A surface that moves or comes to the front is looked at again through the cheap route. And the records are dropped, or not made, when they would mean nothing: while the screen is locked every app lists no windows, and an app that starts answering after a silence gets a fresh budget. Otherwise waking the Mac would write off every window that had no element yet.

## Listening to an app

Each app gets one Accessibility observer, on the app element, with five notifications: focused window, main window, title, window created, element destroyed. There is none per window. **Never subscribe to "focused UI element changed":** JetBrains apps, LibreOffice and MATLAB have trouble when another app listens for it. A notification more costs almost nothing: the first one on a process takes about 25 ms, each further one about 0.1 ms.

All that is owed is asked for in one call to the pool, which ends at the first notification the app is too busy for. So a hung app costs one second and not five. What was refused is asked for again on one schedule for the whole app (`AxSubscriptions`):

- **Not supported:** never asked again.
- **Busy, or any other refusal:** after 0.1, 0.2, 0.4 and 0.8 seconds, then waits that double from 1 second to 256, some 8.5 minutes in all. That is long enough for a login item that is still starting. After that only the user coming back to the app, a wake or an unlock asks again, so a silent app costs an idle Mac nothing. "API disabled" counts as busy too: some apps answer it although Accessibility is granted.
- **The observer outlived what it named:** the next round makes a new one and asks for everything again. The schedule goes on, since some apps answer every new observer with a dead element.

The first time an app answers at all, every window is looked for again. Only the first time: with six silent apps on a Mac, one full search for each try came to 903 in 55 minutes.
