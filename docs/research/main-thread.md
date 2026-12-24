# Main thread

The main thread is one budget shared by all three features. Event taps do not run on it: see `input.md` "A tap that can swallow events stalls them while its callback runs". How long it takes to list the windows on screen is there too.

## Ordinary AppKit calls can be a round trip to another process

A call that changes the first responder, orders a window or resizes one may wait on another process. AltTab measured a text field that gave up first responder freezing the main thread for 3.0 seconds. Keep such calls off the path between a key press and what the user sees.

- **Checked:** Not checked here, `AltTab: AGENTS.md` and `src/main-thread-ipc.md`. What single calls cost is under "Which AppKit calls may be made off the main thread".
- **Used by:** `SwitcherPresenter`, `SwitcherPanel`.

## Visible work first, bookkeeping after

What was drawn in a turn of the run loop, `alphaValue` and `orderOut` included, reaches the screen only when the turn ends. So on a path the user feels (opening the switcher, moving in it, picking a window) do the visible work first. Put what can stall in `DispatchQueue.main.async`, and look at the state again inside the block.

- **Checked:** Not checked, `AltTab: AGENTS.md`.
- **Used by:** `WindowSwitcher`, `SwitcherPresenter`, `SpaceNumberPanel`.

## A frame is sent just before the run loop sleeps

Core Animation sends what was drawn in this turn from a run loop observer for `beforeWaiting` and `exit`, at order 2000000. An observer for `beforeWaiting` with a lower order runs before the frame is sent, one with a higher order after it. Work that must not delay the frame needs the higher order.

- **Checked:** By hand, 27.2.1, 2026-12-23: a small AppKit program that changes a layer and then prints `CFCopyDescription(CFRunLoopGetMain())` lists `CA::Transaction::observer_callback` with `order = 2000000`.
- **Used by:** `Desktop.rescanOnceIdle`, `MainThreadWatch`.

## Window events come in bursts, so an open list is drawn after a burst and not at its start

An app that quits with 34 windows sends all 34 notifications within 14 ms. A list drawn at the first one has to be drawn again for the rest. AltTab measured both ways over 785 requests: drawing at the end took 361 paints with a p90 of 30 ms, drawing at the start 392 paints with a p90 of 200 ms.

- **Checked:** Not checked here, `AltTab: src/util/SchedulingPolicy.swift` (`RepaintCoalescingPolicy`).
- **Used by:** `SwitcherRefreshPolicy`, which gathers for 50 ms. That figure is Glazier's own and was not part of the measurement.

## Which AppKit calls may be made off the main thread

**Only on the main thread:** everything that descends from `NSResponder` (`NSWindow`, `NSView`, `NSApplication`) or `NSCell`, and `NSTextInputContext`. Each breaks in its own way:

- Setting a text field's string from another thread locks up both. AppKit's own lock for text and the main thread's drawing wait for each other.
- `makeFirstResponder` raises an exception.
- `orderOut` ends the process.

**Allowed elsewhere:** `NSRunningApplication`, whose header promises it, and `NSWorkspace.runningApplications`. So reading an app's icon belongs off the main thread. Moving it back would be the mistake.

What some of them cost, in milliseconds:

| Call | Time |
| --- | --- |
| `NSWorkspace.frontmostApplication` | 0.6 |
| `NSWorkspace.runningApplications` | 0.1 |
| `NSRunningApplication(processIdentifier:)` | 0.1 |
| The first `bundleURL`, `isHidden` and `icon` of an app | 56 |
| `activate(options:)` | 8.5 |
| `makeFirstResponder(nil)` while a text field has the keyboard | 63 |
| `makeKeyAndOrderFront` of the switcher's panel | 14 the first time, then 7 |
| `orderOut` of it | 3 to 9 |
| `CGEvent.tapEnable` | under 1, and up to 8 while the panel closes |
| `CGWindowListCopyWindowInfo` | 0.25 |

The first opening of a switcher after a launch cost about 60 ms more than later ones. Laying out its tiles in advance did not help.

- **Checked:** Not checked here. AltTab measured it on macOS 26.6.2, 2026-09-02, with a small program for each call, and by timing single statements in its own switcher. Glazier's switcher has not been timed this way.
- **Used by:** `WindowTracking`, `DesktopModel`, `Switcher`.

## Thread count is a budget too

A process has a soft limit of 64 threads. Window tracking has one run-loop thread for the Accessibility observers of all apps, and queues with a fixed number of lanes: at most 39 threads, and it asserts that the total stays at or under 50. `Input` adds one, for the event taps. A feature uses the schedulers that are there and adds no queue.

- **Checked:** Our code only: the assertion in `BackgroundWork.addPotentialThreadCount`. Not checked: the limit.
- **Used by:** `BackgroundWork`, the call schedulers.
