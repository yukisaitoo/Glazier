# Accessibility

Reading and changing other apps' windows through the Accessibility API. All entries: **How verified:** `UNVERIFIED (read in source)`. **Verified on:** not yet. **Recheck when:** any macOS update, unless stated.

## Setting a frame takes size, then position, then size again

- **Rule:** macOS clamps a window's size to the display it is currently on. So a move to a bigger area must set size, then position, then size again.
- **Evidence:** `Rectangle: Rectangle/General/AccessibilityElement.swift:159-168`.
- **Relied on by:** `Snapping`.

## Which goes first, size or position, depends on which overflows less

- **Rule:** Rectangle's main path picks size-first or position-first by comparing which order pushes the window less far off screen, then re-places the window using the size the app actually accepted, then retries with at least the window's minimum size.
- **Evidence:** `Rectangle: AccessibilityElement.swift:172-215`, `WindowMover/StandardWindowMover.swift` (`ImmediateFrameOrder`).
- **Relied on by:** `Snapping`. `ImmediateFrameOrder` is pure and ports as is.

## Enhanced user interface must be off while a frame is written

- **Rule:** If an app has `AXEnhancedUserInterface` on, frame writes animate or misbehave. Read it on the app element, turn it off for the write, then restore it. Chromium-based apps need special handling by bundle ID.
- **Evidence:** `Rectangle: AccessibilityElement.swift:217-233, 643-739` (bundle ID list at 649-667).
- **Relied on by:** `Snapping`.

## Some windows cannot be resized, and some refuse the size asked for

- **Rule:** A window is resizable only if its size attribute is settable. Fixed-size windows are moved, not resized. Windows that accept a different size than asked are realigned to the intended edge and pulled back on screen.
- **Evidence:** `Rectangle: AccessibilityElement.swift:130-136`, `WindowMover/` (`FixedSizeWindowMover`, `EdgeAlignmentWindowMover`, `BestEffortWindowMover`), chain at `Managers/WindowManager.swift:411-418`.
- **Relied on by:** `Snapping`.

## A move to another display needs retries

- **Rule:** After a cross-display move the first frame write is often not honoured. Rectangle retries once at once and once after 25 ms.
- **Evidence:** `Rectangle: Managers/WindowManager.swift:303-383`.
- **Relied on by:** `Snapping`.

## Full screen is detected by the green button's subrole

- **Rule:** There is no direct "is full screen" attribute that Rectangle trusts. It reads the subrole of the full-screen button.
- **Evidence:** `Rectangle: AccessibilityElement.swift:357-360`.
- **Relied on by:** `Snapping`. `DesktopModel` may already know this from the window server. Phase 4 picks one source.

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
