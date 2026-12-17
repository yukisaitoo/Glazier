# Main thread

The main thread is one budget shared by all three features. All entries: **How verified:** `UNVERIFIED (read in source)`. **Verified on:** not yet. **Recheck when:** any macOS update.

## Ordinary AppKit calls can be a round trip to another process

- **Rule:** Any AppKit call that changes first responder, orders a window or resizes one may block on another process. AltTab measured a text field resigning first responder freezing the main thread for 3.0 seconds.
- **Evidence:** `AltTab: AGENTS.md` "Main-thread IPC", `src/main-thread-ipc.md` (evidence and audited call sites). That file moves here in Phase 3.
- **Relied on by:** `Switcher`, `SettingsUI`, anything on a latency-critical path.

## Visible work first, bookkeeping after

- **Rule:** On paths the user feels (summoning the switcher, a key press while cycling, dismissing with focus), do the visible work first. A CoreAnimation transaction commits when the run-loop turn ends, so `alphaValue` and `orderOut` reach the screen only then. Defer anything that can stall with `DispatchQueue.main.async` and re-check state inside the block.
- **Evidence:** `AltTab: AGENTS.md`.
- **Relied on by:** `Switcher`, `SpaceSwitching` (space number box).

## A stalled main thread kills every tap that runs on it

- **Rule:** ISS's gesture tap and AltTab's mouse tap both run on the main run loop and can swallow events. While the main thread is busy, matching events stall system-wide, and then macOS disables the tap.
- **Evidence:** `ISS: ISS.c:680`. `AltTab: src/events/CursorEvents.swift:36-45`.
- **Relied on by:** `Input` gives taps their own thread and run loop.

## Work done inside a tap callback delays the user's input

- **Rule:** ISS calls `CGWindowListCopyWindowInfo` inside its tap callback at every swipe start, and again on every instant switch.
- **Evidence:** `ISS: ISS.c:563, 514`.
- **Relied on by:** `SpaceSwitching` should read that answer from `DesktopModel` instead, once Phase 3 lands.

## Some AppKit types are main-thread only, some are not

- **Rule:** `NSResponder` and `NSCell` subclasses and `NSTextInputContext` must stay on the main thread (AppKit asserts it). `NSWorkspace` and `NSRunningApplication` are documented thread-safe and may run off it.
- **Evidence:** `AltTab: AGENTS.md`.

## Thread count is a budget too

- **Rule:** AltTab uses three run-loop threads (input devices, Mission Control, Accessibility observers), several operation queues, and schedulers with fixed lane counts. It asserts the total stays at or under 50 and is at about 44.
- **Evidence:** `AltTab: src/util/BackgroundWork.swift:22-46, 82`.
- **Relied on by:** `DesktopModel`. Snapping and space switching reuse the existing schedulers and the input thread. They do not add queues.

## C callbacks reach Swift through a main-thread assumption

- **Rule:** ISS's C core calls back into Swift with `MainActor.assumeIsolated`, which crashes if the callback arrives off the main thread. Moving the tap to its own thread changes which thread those callbacks arrive on.
- **Evidence:** `ISS: AppDelegate.swift:32-39`.
- **Relied on by:** `SpaceSwitching`. The wrapper must hop to the main actor explicitly.
