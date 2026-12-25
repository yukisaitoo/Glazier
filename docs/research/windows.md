# Windows

How the app learns which windows exist and where they are, how it moves and resizes them through Accessibility, and how it takes pictures of them.

## The window server

### Asking for window notifications replaces the previous watch list

`SLSRequestNotificationsForWindows` sets the list of windows a connection hears about. It does not add to it. Two callers on the one connection silence each other, so there is one caller, and it always passes the whole list.

- **Checked:** Not checked here, `AltTab: src/macos/api-wrappers/SkyLight.framework.swift:148-155`, measured on 26.5.
- **Used by:** `WindowServerEvents`, the only caller.

### Window geometry comes from the window server, not from Accessibility

Moves and resizes come from window server notifications (806 and 807) and one `SLSWindowQueryWindows` read for all windows concerned. Both answer when the app is busy. Don't subscribe to Accessibility's moved and resized notifications: they come from the app.

- **Checked:** Not checked, `AltTab: src/windowserver/README.md`.
- **Used by:** `WindowServerEvents`, `AxObserverRegistry`.

### One query reads every field of many windows

`SLSWindowQueryWindows` asks about a list of windows in one round trip, and the `SLSWindowIterator*` calls read the answer row by row without asking again. Bounds have their origin at the top left of the main display. Titles are only filled in when bit 0 of the options is set. The query waits while the window server is busy, so make it off the main thread: AltTab measured up to 27 ms during a Space change, against 84 microseconds at rest.

- **Checked:** By hand, 27.2.1, 2026-12-21, for process ID and bounds, with one window: `scripts/doctor.sh`, check `window query answers as the window list does`. Not checked: titles and times, `AltTab: src/windowserver/WindowServerQuery.swift`.
- **Used by:** `WindowServerQuery`.

### A new window sends no event of its own in its first 7 ms

The first event on a new window's own stream comes no sooner than about 7 ms after the create. So the app may first ask whether a window is worth tracking and subscribe after that, a median of 7.2 ms after the create, and loses nothing that could be measured.

- **Checked:** Not checked here, `AltTab: src/window-model/Applications.swift` (`applyDiscoveredChain`), measured on 26.5 over 25 cycles with the window server kept busy. Subscribing on the create event gave the same 54 first events, the same 7 ms floor and the same 49 windows.
- **Used by:** `WindowDiscovery.applyDiscoveredChain`, which also reads everything afresh as it subscribes.

### Our own windows must be left out of every window list

The switcher, the snap preview and the Space number are windows too, and the Space number shows on every Space. The engine refuses a window of our own process that has no title bar. The settings and setup windows have one, and are listed like any other.

- **Checked:** Not checked for the snap preview: nobody has looked.
- **Used by:** `Windows.isOwnUntitledSurface`.

### The front window is not always the one the user means

While a panel of ours has the keyboard, the front app can be us. So a feature asks for the last focused window that is not ours, and not for `NSWorkspace.frontmostApplication`.

- **Checked:** Our code only: `LastFocusedWindowResolverTests`.
- **Used by:** `LastFocusedWindowResolver`, `Snapper`.

## Accessibility

### The Accessibility timeout is process-wide

`AXUIElementSetMessagingTimeout` on the system-wide element sets the timeout for every Accessibility call in the process. Window tracking sets 1 second, and its focus logic depends on that value, so nothing else may set it. A timeout set on one app's element holds for that element alone.

- **Checked:** Not checked, `AltTab: src/macos/api-wrappers/AXUIElement.swift:7-9`.
- **Used by:** `AXUIElement` in `WindowTracking`, `FocusIntentPolicy`.

### An Accessibility call can block for as long as the other app is hung

Each call is a round trip to the other app. So calls run off the main thread, on a scheduler with fixed lanes and at most 3 calls in flight for one app: an app that hangs holds up its own calls and nobody else's.

- **Checked:** Not checked, `AltTab: src/util/BackgroundWork.swift:22-46`.
- **Used by:** `AxCallScheduler`, `Desktop.act(on:)`.

### One Accessibility observer per app, all on one thread

One `AXObserver` for each app, never one for each window, all on one run-loop thread. A thread for each app would tie the number of threads to the number of apps. The observer listens for focus, main window, title, created and destroyed.

- **Checked:** Not checked, `AltTab: src/accessibility/AxObserverRegistry.swift:3-20, 576-580`.
- **Used by:** `AxObserverRegistry`.

### A window's ID comes from a private call

`_AXUIElementGetWindow` gives the window number behind an Accessibility element. For an element inside a window it gives the number of that window, so a matching number does not prove that the element is the window. Rectangle falls back to matching by process and frame when the call fails. Glazier has no fallback.

- **Checked:** By hand, 27.2.1, 2026-12-21: `scripts/doctor.sh` compares the number with the window on screen.
- **Used by:** `AXUIElement.cgWindowId`.

### Writing a window's frame does not bring it forward

Setting another app's window size and position through Accessibility changes the frame and nothing else. The front app stays in front, and the window keeps its place in the stack.

- **Checked:** By hand, 27.2, 2026-12-17: `scripts/probe-window-move.sh` at `4431116`, with and without `--front`: compare `frontmostBefore` with `frontmostAfter` and `stackIndexBefore` with `stackIndexAfter`. Again on 27.2.1, 2026-12-21, with `scripts/probe-snap.sh` at `27e2804`. Not checked: a minimised, hidden or full screen window, another Space, a second display.
- **Used by:** `Snapper`, every probe that moves a window.

### A window's size depends on whether size or position is written first

Accessibility has no write for a whole frame, and macOS limits a window's size by where it is now: by its display's edges and by the Dock. So the order matters:

- In general, write size, position, then size again.
- For a window that is not wholly on its display, write the size first. Moving it first can make macOS resize it against the Dock.
- For any other window, begin with the write that leaves it less far off screen.
- Ask once more for a size that came back smaller, after the position is set, with at least the window's minimum size.

- **Checked:** Not checked, `Rectangle: General/AccessibilityElement.swift:159-215`, `WindowMover/StandardWindowMover.swift:38-52`.
- **Used by:** `FrameWriteOrder`, `FrameWriter`. The probes use the plain three writes.

### Enhanced user interface must be off while a frame is written

With `AXEnhancedUserInterface` on, an app animates or mishandles a frame write. Switch the flag off on the app's element for the write, and back on afterwards.

In a Chromium browser leave it off: switching it back on turns the browser's whole accessibility tree back on, which is slow. The exception is while VoiceOver or Switch Control is running and needs it. Browsers are told by bundle ID, with a release channel after a dot.

- **Checked:** Not checked, `Rectangle: General/AccessibilityElement.swift:217-233, 643-740`.
- **Used by:** `EnhancedUserInterfacePolicy`.

### A size write that grows a window onto the Dock's edge comes back a point short

When the new size would put the window's edge on the edge the Dock holds, macOS makes the window one point smaller. That is no refusal. Moving the window to line up with the opposite edge would show the missing point, so a difference of one point counts as none.

- **Checked:** Not checked, `Rectangle: WindowMover/WindowMover.swift:14-19`.
- **Used by:** `EdgeAlignment.tolerance`.

### Some windows cannot be resized, and some take another size than asked

A window can be resized only when its size attribute can be set. A window of fixed size is moved and not resized. A window with a smallest size takes the nearest size it allows, and the write still reports success. Terminals take whole rows and columns, so they can end up to a cell away though nothing limits them. So read the frame back after a write, line the window up with the edge its layout touches, and compare a repeated shortcut with the frame the app accepted, not the one asked for.

- **Checked:** By hand, 27.2.1, 2026-12-21, on AppKit windows of the fixture: `scripts/probe-snap.sh` at `27e2804` with `--min-size 900x300`, `--fixed-size` or `--cell-size 9x17`, field `layouts`. Not checked: that a window without the resizable style says so, and real terminals (`Rectangle: General/WindowSizeWarning.swift:6-18`).
- **Used by:** `SnapRequest`, `FrameWriter`, `EdgeAlignment`, `SnapHistory`.

### A system dialog may say its size can be set and then ignore the write

A window with the subrole `AXSystemDialog` is treated as one of fixed size: moved, never resized. `WindowAdmissionResolver` turns this subrole away, so only a window whose subrole was not yet read when it was tracked gets that far.

- **Checked:** Not checked, `Rectangle: Managers/WindowManager.swift:175`, which does it and does not say why.
- **Used by:** `SnapRequest`.

### A window's minimum size is read from two attributes that are not standard

`AXMinSize`, and if that is missing `AXMinimumSize`. Neither is in Apple's list, and which apps answer is not known, so the answer is a hint: a window that gives none is treated as having no minimum.

- **Checked:** Not checked, `Rectangle: General/AccessibilityElement.swift:149-152`.
- **Used by:** `FrameWriter`, `WindowAccess`.

### A snap costs the model two updates

Writing size, position and size again brings two move or resize notifications, each followed by one look at that window. The model holds the new frame within about 55 ms. Five snaps of one window asked for at once run as two, the first and the last, and cost three updates. So a snap needs no throttle of its own.

- **Checked:** By hand, 27.2.1, 2026-12-21, one small window with nothing to redraw: `scripts/probe-snap.sh` at `27e2804`, fields `single` and `burst`, and the two lines it prints from its log. A heavy app may send more.
- **Used by:** `Snapper`.

### The visible area of a screen can be stale after the Dock changes

`NSScreen.visibleFrame` can keep the Dock's old space after the Dock moves, hides or shows. Rectangle reads the Dock's own frame through Accessibility at every action and corrects for it. Glazier does not, and nobody has looked for the fault on macOS 27.

- **Checked:** Not checked, `Rectangle: General/ScreenDetection.swift:214-436`.
- **Used by:** nothing yet.
- **Recheck when:** a snap lands under the Dock or short of it after the Dock was moved or its hiding changed.

### After a move to another display the size may not have been applied

Glazier has no action that moves a window to another display. For one that does: the position can be right and the size wrong. Rectangle reads the size back and writes the frame again when it is wrong, once at once and once 25 ms later.

- **Checked:** Not checked, `Rectangle: Managers/WindowManager.swift:303-307, 361-383`.
- **Used by:** nothing.

## Pictures of windows

### A window is captured with captureScreenshot, and a full screen window with captureSampleBuffer

ScreenCaptureKit has two calls for one picture, and each fails in its own way:

- `captureSampleBuffer` makes and destroys a capture stream for each call. On some Macs that leaks window server memory until macOS logs the session out.
- `captureScreenshot` makes no stream. It fails with `SCStreamError` -3811 for a full screen window whose Space is not showing, and for a tab that is not the one its window shows.

So only a full screen window goes to `captureSampleBuffer`, and a tab is captured while it is the active one. Finding the windows (`SCShareableContent`) is costly, so its answer is kept and asked for again only for a window it does not hold. A window coming back from the Dock is drawn scaled down for about 0.65 seconds: a capture taken then shows a small window in an empty frame.

- **Checked:** By hand, 27.2.1, 2026-12-21, only that failed captures give -3811 here. Not checked here: the rest, `AltTab: src/window-capture/WindowCaptureSpecs.md`, measured on 26.5.1 and 27. How much captures cost is in `permissions.md`.
- **Used by:** `WindowCaptureScreenshots`, `WindowThumbnails`.
- **Recheck when:** a tile keeps an old or empty picture.
