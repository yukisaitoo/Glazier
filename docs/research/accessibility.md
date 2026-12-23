# Accessibility

Reading and changing other apps' windows through the Accessibility API. All entries, unless stated: **How verified:** `UNVERIFIED (read in source)`. **Verified on:** not yet. **Recheck when:** any macOS update.

## Setting a frame takes size, then position, then size again

- **Rule:** macOS clamps a window's size to the display it is currently on. So a move to a bigger area must set size, then position, then size again.
- **Evidence:** `Rectangle: Rectangle/General/AccessibilityElement.swift:159-168`.
- **Relied on by:** `AppShell` (`SnapProbe`), for its plain write of a frame. `Snapping` works the order out for each window: see "Moving a window that is off screen before resizing it can make macOS resize it against the Dock".

## Enhanced user interface must be off while a frame is written

- **Rule:** If an app has `AXEnhancedUserInterface` on, frame writes animate or misbehave. Read it on the app element, turn it off for the write, then restore it. Chromium-based apps need special handling by bundle ID.
- **Evidence:** `Rectangle: AccessibilityElement.swift:217-233, 643-739` (bundle ID list at 649-667).
- **Relied on by:** `Snapping`.

## Some windows cannot be resized, and some refuse the size asked for

- **Rule:** A window is resizable only if its size attribute is settable. Fixed-size windows are moved, not resized. Windows that accept a different size than asked are realigned to the intended edge and pulled back on screen. A size write through Accessibility is held to an AppKit window's smallest size, and to whatever the window does to a frame it is given: the write reports success and the window takes the nearest size it allows.
- **Evidence:** `Rectangle: AccessibilityElement.swift:130-136`, `WindowMover/` (`FixedSizeWindowMover`, `EdgeAlignmentWindowMover`, `BestEffortWindowMover`), chain at `Managers/WindowManager.swift:411-418`. Run here on the fixture's window: with `minSize` 900 wide it took 900 when asked for 840 and 560, with the resizable style off it kept its size through every layout, and with `setFrame` rounding down to 9 by 17 it took 837 by 1037 when asked for 840 by 1050.
- **How verified:** `VERIFIED (command)` for the last sentence: `scripts/probe-snap.sh --min-size 900x300`, `--fixed-size` and `--cell-size 9x17`, field `layouts`. `UNVERIFIED (read in source)` that a window without the resizable style says its size cannot be set: the probe's result is the same either way.
- **Verified on:** macOS 27.2.1, 2026-12-21, on AppKit windows of the fixture only.
- **Relied on by:** `Snapping` (`SnapRequest`, `FrameWriter`).

## A system dialog may say its size can be set and then ignore the write

- **Rule:** A window with the subrole `AXSystemDialog` may report a size that can be set and keep its size when it is written. So it is treated as one of fixed size, which is moved and never resized.
- **Evidence:** `Rectangle: Managers/WindowManager.swift:175`, which counts the subrole as fixed size and does not say why. That such a window ignores the write is the likely reason, and nobody has looked at one.
- **How verified:** `UNVERIFIED (inferred)`.
- **Relied on by:** `Snapping` (`SnapRequest`). `WindowAdmissionResolver` turns this subrole away, so only a window whose subrole was not read yet when it was tracked can get there.

## After a move to another display the size may not have been applied

- **Rule:** After a write that moves a window to another display, the window can have the right position and the wrong size. Rectangle writes the frame again only when the size read back is not the size asked for: once at once, and once more 25 ms later.
- **Evidence:** `Rectangle: Managers/WindowManager.swift:303-307, 361-383`.
- **Relied on by:** nothing. Glazier has no action that moves a window to another display (`docs/parity.md`).

## Full screen is detected by the green button's subrole

- **Rule:** There is no direct "is full screen" attribute that Rectangle trusts. It reads the subrole of the full-screen button. It does so for a drag, for animations and for new windows. A snap by shortcut does not check for full screen at all.
- **Evidence:** `Rectangle: AccessibilityElement.swift:357-360`. The keyboard path, `Managers/WindowManager.swift:68-218`, never reads it.
- **Relied on by:** nothing. `Snapping` takes full screen from the model (`DesktopWindow.isFullscreen`), for a shortcut and for a drag.

## One Accessibility observer per app, all on one thread

- **Rule:** AltTab creates one `AXObserver` per app, never one per window, all on a single run-loop thread. It listens only for focus, main window, title, created and destroyed.
- **Evidence:** `AltTab: src/accessibility/AxObserverRegistry.swift:3-20, 576-580`.
- **Relied on by:** `DesktopModel`.

## The Accessibility timeout is process-wide

- **Rule:** `AXUIElementSetMessagingTimeout` on the system-wide element sets the timeout for every Accessibility call in the process. AltTab sets 1 second, and its focus logic depends on that value.
- **Evidence:** `AltTab: src/macos/api-wrappers/AXUIElement.swift:7-9`, `FocusIntentPolicy.swift:54`.
- **Relied on by:** `DesktopModel` owns the value. No other module may set it.

## An Accessibility call can block for as long as the other app is hung

- **Rule:** Each call is a round trip to the other app. AltTab runs them off the main thread through a scheduler with lanes and at most 3 calls in flight per app. Rectangle runs them on the main thread, which is safe for Rectangle alone but would freeze the switcher here.
- **Evidence:** `AltTab: src/util/BackgroundWork.swift:22-46` and `AxCallScheduler`. `Rectangle: Managers/WindowManager.swift` (synchronous).
- **Relied on by:** every module that touches another app's windows goes through the scheduler in `DesktopModel`.

## A window's ID comes from a private call, with two fallbacks

- **Rule:** `_AXUIElementGetWindow` maps an Accessibility element to a window ID. When it fails, Rectangle matches by process and frame in the window list, then falls back to a hash.
- **Evidence:** `Rectangle: Utilities/AXExtension.swift:95`, `AccessibilityElement.swift:281-306`.
- **Relied on by:** `DesktopModel` provides one window identity service for all features.

## A size write that grows a window onto the Dock's edge comes back a point short

- **Rule:** When a size write would put a window's edge on the edge the Dock holds, macOS makes the window one point smaller than asked. The window was not refused: moving it to line up with the opposite edge would put the missing point where it shows.
- **Evidence:** `Rectangle: WindowMover/WindowMover.swift:14-19` (`ClampedWindowAligner.alignmentTolerance`).
- **Relied on by:** `Snapping` (`EdgeAlignment.tolerance`).

## Moving a window that is off screen before resizing it can make macOS resize it against the Dock

- **Rule:** For a window that is not wholly on its display, write the size first, then the position. Otherwise the order that pushes the window less far off screen goes first.
- **Evidence:** `Rectangle: WindowMover/StandardWindowMover.swift:38-52` (`ImmediateFrameOrder`).
- **Relied on by:** `Snapping` (`FrameWriteOrder`).

## A size the app refuses may be accepted once the window has moved

- **Rule:** A display's edge or the Dock can limit a window's size where it sits now. A size that came back smaller than asked is written once more after the position is set, with at least the window's minimum size.
- **Evidence:** `Rectangle: General/AccessibilityElement.swift:170-215` (`setImmediateFrame`).
- **Relied on by:** `Snapping` (`FrameWriter.place`).

## Terminals size their windows in whole character cells

- **Rule:** A terminal window takes the nearest size that fits whole rows and columns, so it can come back up to a cell away from the size asked for though nothing limits it. Rectangle allows 40 points for Terminal, iTerm2, Ghostty, kitty, Alacritty and WezTerm.
- **Evidence:** `Rectangle: General/WindowSizeWarning.swift:6-18`.
- **Relied on by:** `Snapping` (`SnapHistory`: a repeated shortcut compares with the frame the app accepted, not the one asked for, so a terminal still cycles).

## A window's minimum size is read from two attributes that are not standard

- **Rule:** `AXMinSize`, and if that is missing `AXMinimumSize`, give the smallest size a window takes. Neither is in Apple's list of attributes, and which apps answer either is not known.
- **Evidence:** `Rectangle: General/AccessibilityElement.swift:149-152`, `Utilities/AXExtension.swift:8-9`.
- **Relied on by:** `Snapping` (`FrameWriter.place`, as a hint only: a window that answers neither is treated as having no minimum).

## A Chromium browser's Enhanced UI flag is left off after a write

- **Rule:** Switching `AXEnhancedUserInterface` back on in a Chromium browser turns its whole accessibility tree back on, which is slow. Rectangle switches the flag off for a frame write in any app, and switches it back on afterwards unless the app is a known Chromium browser, or always when VoiceOver or Switch Control is running. The browsers are matched by bundle ID, with a dot and anything after it allowed: Chrome, Chromium, Edge, Brave, Vivaldi, Opera and Opera GX in their channels, Arc, Dia, Comet, Atlas.
- **Evidence:** `Rectangle: General/AccessibilityElement.swift:217-233, 643-740`.
- **Relied on by:** `Snapping` (`EnhancedUserInterfacePolicy`).

## The visible area of a screen can be stale after the Dock changes

- **Rule:** `NSScreen.visibleFrame` can keep the Dock's old space after the Dock moves, hides or shows. Rectangle reads the Dock's own frame through Accessibility on every action and corrects the visible frame from it.
- **Evidence:** `Rectangle: General/ScreenDetection.swift:214-436` (`DockUtil.correctedVisibleFrame`, the comment at 215).
- **Recheck when:** a snap lands under or short of the Dock after the Dock was moved or its hiding changed.
- **Relied on by:** nothing. Not carried over. Nobody has looked for it on macOS 27.
