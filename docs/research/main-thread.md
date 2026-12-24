# Main thread

The main thread is one budget shared by all three features. All entries, unless stated: **How verified:** `UNVERIFIED (read in source)`. **Verified on:** not yet. **Recheck when:** any macOS update.

## Ordinary AppKit calls can be a round trip to another process

- **Rule:** Any AppKit call that changes first responder, orders a window or resizes one may block on another process. AltTab measured a text field resigning first responder freezing the main thread for 3.0 seconds.
- **Evidence:** `AltTab: AGENTS.md` "Main-thread IPC", `src/main-thread-ipc.md` (evidence and audited call sites). That file is here as `docs/research/window-tracking/main-thread-ipc.md`.
- **Relied on by:** `Switcher`, `SettingsUI`, anything on a latency-critical path.

## Visible work first, bookkeeping after

- **Rule:** On paths the user feels (summoning the switcher, a key press while cycling, dismissing with focus), do the visible work first. A CoreAnimation transaction commits when the run-loop turn ends, so `alphaValue` and `orderOut` reach the screen only then. Defer anything that can stall with `DispatchQueue.main.async` and re-check state inside the block.
- **Evidence:** `AltTab: AGENTS.md`.
- **Relied on by:** `Switcher`, `SpaceSwitching` (space number box).

## Window events come in bursts, so an open list is drawn after a burst and not at its start

- **Rule:** An app that quits with 34 windows sends all 34 destroy notifications within 14 ms. A list drawn on the first event of a burst has to be drawn again for the rest, so an open list gathers changes and draws once at the end.
- **Evidence:** `AltTab: src/util/SchedulingPolicy.swift` (`RepaintCoalescingPolicy`), measured on its switcher over 785 requests: drawing at the end took 361 paints and a p90 latency of 30 ms, drawing at the start 392 paints and 200 ms. A paint of 35 tiles took 21 ms.
- **Relied on by:** `Switcher` (`SwitcherRefreshPolicy`, which gathers for 50 ms, a figure of its own that was not part of the measurement).

## A frame is sent just before the run loop sleeps

- **Rule:** Core Animation sends the implicit transaction, which is what was drawn in this turn, from a run loop observer for `beforeWaiting` and `exit` at order 2000000. An observer for `beforeWaiting` with a lower order runs before the frame is sent, one with a higher order after it.
- **Evidence:** An AppKit program that prints `CFCopyDescription(CFRunLoopGetMain())` after changing a layer lists `CA::Transaction::observer_callback` with `activities = 0xa0, order = 2000000`. The fork puts its rescan in an observer of order 0, which is before the frame.
- **How verified:** `VERIFIED (command)`: that program, compiled with `swiftc` and run. The two orders around it also ran in that sequence.
- **Verified on:** macOS 27.2.1, 2026-12-23.
- **Relied on by:** `DesktopModel` (`Desktop.rescanOnceIdle`).

## A stalled main thread kills every tap that runs on it

- **Rule:** ISS's gesture tap and AltTab's mouse tap both run on the main run loop and can swallow events. While the main thread is busy, matching events stall system-wide, and then macOS disables the tap.
- **Evidence:** `ISS: ISS.c:680`. `AltTab: src/events/CursorEvents.swift:36-45`.
- **Relied on by:** `Input` gives taps their own thread and run loop.

## Work done inside a tap callback delays the user's input

- **Rule:** ISS calls `CGWindowListCopyWindowInfo` inside its tap callback at every swipe start, and again on every instant switch. Glazier's core does the same on the tap thread, and once more when a switch lands while the Space number box is on. The call is cheap here: a fraction of a millisecond with a handful of windows on screen.
- **Evidence:** `ISS: ISS.c:563, 514`. Timed here, 50 calls each, with 6 windows on screen: the on-screen list took a median of 0.16 ms and at worst 3.85 ms, and the on-screen list without desktop elements a median of 0.09 ms and at worst 0.17 ms.
- **How verified:** `VERIFIED (command)`: `scripts/doctor.sh`, check `window list call time`.
- **Verified on:** macOS 27.2.1, 2026-12-20.
- **Recheck when:** a macOS update, or swipes feel late with many windows open.
- **Limits of the evidence:** Timed on the main thread of a probe that does nothing else, not inside a tap callback. One desktop with few windows: the time for dozens of windows was not measured. The slow call was one of 50 and which one was not recorded.
- **Relied on by:** `SpaceSwitchCore`, which makes the call on the tap thread. It could read the answer from `DesktopModel` instead: nothing forces it.

## Some AppKit types are main-thread only, some are not

- **Rule:** `NSResponder` and `NSCell` subclasses and `NSTextInputContext` must stay on the main thread (AppKit asserts it). `NSWorkspace` and `NSRunningApplication` are documented thread-safe and may run off it.
- **Evidence:** `AltTab: AGENTS.md`.

## Thread count is a budget too

- **Rule:** macOS holds a process to 64 threads or so. Window tracking has one run-loop thread for every app's Accessibility observer, and queues and schedulers with a fixed number of lanes: 39 threads at most, and it asserts that the total stays at or under 50. `Input` has one more thread, for the event taps.
- **Evidence:** `AltTab: src/util/BackgroundWork.swift:22-46, 82`.
- **Relied on by:** `WindowTracking` (`BackgroundWork.addPotentialThreadCount`). Snapping and space switching reuse the existing schedulers and the input thread. They do not add queues.

## C callbacks reach Swift through a main-thread assumption

- **Rule:** ISS's C core calls back into Swift with `MainActor.assumeIsolated`, which crashes if the callback arrives off the main thread. Moving the tap to its own thread changes which thread those callbacks arrive on.
- **Evidence:** `ISS: AppDelegate.swift:32-39`.
- **Relied on by:** `SpaceSwitching`. The wrapper must hop to the main actor explicitly.
