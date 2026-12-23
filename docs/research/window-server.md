# Window server

How the app learns what windows exist and where they are. All entries, unless one says otherwise: **How verified:** `UNVERIFIED (read in source)`. **Verified on:** not yet. **Recheck when:** any macOS update.

## Asking for window notifications replaces the previous watch list

- **Rule:** `SLSRequestNotificationsForWindows` sets the list of watched windows for the connection. It does not add to it. Two callers on the shared main connection silence each other.
- **Evidence:** `AltTab: src/macos/api-wrappers/SkyLight.framework.swift:148-155`.
- **Relied on by:** `DesktopModel`, which is the only module allowed to call it.

## Window geometry comes from the window server, not from Accessibility

- **Rule:** Moves and resizes are read from window server notifications (806, 807) and a batched `SLSWindowQueryWindows` read. The app does not subscribe to Accessibility moved or resized notifications.
- **Evidence:** `AltTab: src/windowserver/README.md`, `src/accessibility/AxObserverRegistry.swift:3-20, 576-580`.
- **Relied on by:** `DesktopModel`, and `Snapping`, which reads no frame back into the model itself.

## A snap costs the model two updates

- **Rule:** Writing a window's size, position and size again through Accessibility makes the window server send two move or resize notifications that reach the reducer, each followed by one look at that window. Listeners of `Desktop.observe` are told twice. The model holds the new frame within about 55 ms of the request. Five snaps of one window asked for at once run as two blocks, the first and the last, and cost three updates.
- **Evidence:** Experiment. The fixture's window was put at a frame once, and then at five frames at once. For the one: the frame was reported back 37 ms after the request, the log has `windowMovedOrResized` 41 and 53 ms after it, each followed by `surface accepted` for the same window, and nothing else until the probe's end mark half a second later. For the five: two reports, three `windowMovedOrResized`, one line `coalesced 1 WindowServer geometry events`, and the window at the fifth frame. In both the model's frame, the window server's and the one asked for were equal.
- **How verified:** `VERIFIED (command)`: `scripts/probe-snap.sh`, fields `single` and `burst`, and the two lines it prints from `build/probe/snap.log`.
- **Verified on:** macOS 27.2.1, 2026-12-21.
- **Recheck when:** the engine's handling of 806 and 807 changes, or a snap is seen to stall the app.
- **Limits of the evidence:** One small window of a process with no Dock icon and nothing in it to redraw. A heavy app may send more notifications as it lays itself out. No picture is refreshed: with no panel up that shows pictures, a move or resize asks for no capture.
- **Relied on by:** `Snapping`: a snap needs no throttle of its own.

## One query reads every field of many windows

- **Rule:** `SLSWindowQueryWindows` asks the window server about a list of window numbers in one round trip. The `SLSWindowIterator*` calls then read the answer row by row without asking again. A row's process ID and bounds are the same as the public window list's: the bounds have their origin at the top left of the main display. Titles are only filled in when bit 0 of the options is set. The query waits while the window server is busy, so it is made off the main thread: AltTab measured up to 27 ms during a Space transition against 84 microseconds at rest.
- **Evidence:** `AltTab: src/windowserver/WindowServerQuery.swift`, `src/macos/api-wrappers/SkyLight.framework.swift:159-225`.
- **How verified:** `VERIFIED (command)` for the process ID and the bounds: `scripts/doctor.sh`, check `window query answers as the window list does`, compares every ordinary on-screen window with `CGWindowListCopyWindowInfo`. On 2026-12-21 it matched 1 of 1. The titles and the timings are `UNVERIFIED (read in source)`.
- **Verified on:** macOS 27.2.1, 2026-12-21, with one ordinary window on screen.
- **Relied on by:** `WindowTracking` (`WindowServerQuery`).

## The window server tap needs no permission

- **Rule:** Window server notifications can be registered before Accessibility is granted. AltTab installs this tap first, then runs the permission gate.
- **Evidence:** `AltTab: src/App.swift:225-255`.
- **Relied on by:** nothing now. `AppShell` starts the tracking after the permission check, all at once.

## A new window sends no event of its own in its first 7 ms

- **Rule:** The window server's first event for one new window, on the per-window stream, comes no sooner than about 7 ms after the create. The app subscribes to a window only once a query has said it is worth tracking, a median of 7.2 ms after the create, and loses nothing measurable by it.
- **Evidence:** `AltTab: src/window-model/Applications.swift` (`applyDiscoveredChain`), measured on macOS 26.5 over 25 rapid create and destroy cycles, with 8 processes listing windows to drive the window server to about 99% CPU. From create to subscription: p50 7.2 ms, p99 12.7 ms. The first event never arrived before 7.1 ms. Against a build that subscribed on the create event (811): the same 54 first events, the same 7.0 ms floor, the same spread (p50 34 ms) and the same 49 windows accepted.
- **How verified:** `UNVERIFIED (read in source)`. Repeating the comparison needs a build that subscribes on the create event, and no script here makes one.
- **Verified on:** not yet.
- **Recheck when:** any macOS update.
- **Relied on by:** `WindowTracking` (`Applications.applyDiscoveredChain`), which also reads everything afresh as it subscribes.

## The tracking engine is a pure reducer plus a bridge

- **Rule:** Not an OS fact, but the shape to keep. `WindowEventReducer.reduce(&state, input) -> [effect]` is pure. `TrackedWindowStateBridge` snapshots the live objects, runs the reducer, applies the result and runs the effects.
- **Evidence:** `AltTab: src/window-model/WindowEventReducer.swift:39`, `TrackedWindowStateBridge.swift:1-10`.
- **Relied on by:** `DesktopModel`. This is why about 1,160 tests run without a desktop.

## Our own windows must be left out of every window list

- **Rule:** The switcher panel, the snap preview and the space number box are windows too. The space number box shows on every Space at status-bar level. Rectangle's window-under-cursor search only skips its own windows that ignore mouse events.
- **Evidence:** `ISS: OSDWindow.swift`. `Rectangle: Rectangle/General/AccessibilityElement.swift:502-504`.
- **Relied on by:** `DesktopModel` (filter by our own process ID in one place). The engine refuses a window of our own process that has no title bar, which the Space number box and the snap preview are. For the snap preview nobody has looked.

## The front window is not always the one the user means

- **Rule:** Rectangle finds its target through `NSWorkspace.frontmostApplication`. While our own panel is key, that would be us.
- **Evidence:** `Rectangle: Rectangle/General/AccessibilityElement.swift:442`.
- **Relied on by:** `DesktopModel` tracks the last focused window that is not ours. `Snapping` asks for that.

## A window is captured with captureScreenshot, and a full screen window with captureSampleBuffer

- **Rule:** ScreenCaptureKit has two calls for one picture of a window, and each fails in its own way. `SCScreenshotManager.captureSampleBuffer` makes and destroys a capture stream per call, which on some Macs leaks window server memory until macOS logs the session out. `captureScreenshot` makes no stream, and fails with `SCStreamError` -3811 for a full screen window whose Space is not showing and for a tab that is not the one its window shows. So every window is captured with `captureScreenshot` except a full screen one, and a tab is captured while it is the active one. Finding the windows (`SCShareableContent`) is costly, so its answer is kept and asked for again only for a window it does not hold. A window coming back from the Dock is drawn scaled down for about 0.65 seconds, and a capture taken then shows a small window in an empty frame.
- **Evidence:** `docs/research/window-tracking/WindowCaptureSpecs.md`, carried from the fork with its measurements (macOS 26.5.1 and 27). `AltTab: src/window-capture/WindowCaptureScreenshots.swift:211-215`, `WindowThumbnails.swift:41-45`.
- **How verified:** `VERIFIED (command)` only that -3811 is what a failed capture answers here: the release builds logged four of them in 45 minutes on 2026-12-21, each for a Terminal window, with the text "Failed to start stream due to audio/video capture failure" (`/usr/bin/log show --last 45m --info --predicate 'subsystem == "com.yukisaitoo.Glazier" AND messageType == error'`). Whether those windows were tabs not showing was not looked at. `UNVERIFIED (read in source)` for the rest.
- **Verified on:** macOS 27.2.1, 2026-12-21, for the error code.
- **Recheck when:** a macOS update, or a tile that keeps an old or empty picture.
- **Relied on by:** `WindowTracking` (`WindowCaptureScreenshots`, `WindowThumbnails`).
