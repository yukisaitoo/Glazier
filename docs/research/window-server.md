# Window server

How the app learns what windows exist and where they are. All entries, unless one says otherwise: **How verified:** `UNVERIFIED (read in source)`. **Verified on:** not yet. **Recheck when:** any macOS update.

## Asking for window notifications replaces the previous watch list

- **Rule:** `SLSRequestNotificationsForWindows` sets the list of watched windows for the connection. It does not add to it. Two callers on the shared main connection silence each other.
- **Evidence:** `AltTab: src/macos/api-wrappers/SkyLight.framework.swift:148-155`.
- **Relied on by:** `DesktopModel`, which is the only module allowed to call it.

## Window geometry comes from the window server, not from Accessibility

- **Rule:** Moves and resizes are read from window server notifications (806, 807) and a batched `SLSWindowQueryWindows` read. The app does not subscribe to Accessibility moved or resized notifications.
- **Evidence:** `AltTab: src/windowserver/README.md`, `src/accessibility/AxObserverRegistry.swift:3-20, 576-580`.
- **Relied on by:** `DesktopModel`. Hazard for `Snapping`: a snap produces a burst of 806 and 807 events, each of which can trigger a state query and a thumbnail refresh. `UNVERIFIED (inferred)`.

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

## The tracking engine is a pure reducer plus a bridge

- **Rule:** Not an OS fact, but the shape to keep. `WindowEventReducer.reduce(&state, input) -> [effect]` is pure. `TrackedWindowStateBridge` snapshots the live objects, runs the reducer, applies the result and runs the effects.
- **Evidence:** `AltTab: src/window-model/WindowEventReducer.swift:39`, `TrackedWindowStateBridge.swift:1-10`.
- **Relied on by:** `DesktopModel`. This is why about 1,160 tests run without a desktop.

## Our own windows must be left out of every window list

- **Rule:** The switcher panel, the snap preview and the space number box are windows too. The space number box shows on every Space at status-bar level. Rectangle's window-under-cursor search only skips its own windows that ignore mouse events.
- **Evidence:** `ISS: OSDWindow.swift`. `Rectangle: Rectangle/General/AccessibilityElement.swift:502-504`.
- **Relied on by:** `DesktopModel` (filter by our own process ID in one place).

## The front window is not always the one the user means

- **Rule:** Rectangle finds its target through `NSWorkspace.frontmostApplication`. While our own panel is key, that would be us.
- **Evidence:** `Rectangle: Rectangle/General/AccessibilityElement.swift:442`.
- **Relied on by:** `DesktopModel` tracks the last focused window that is not ours. `Snapping` asks for that.
