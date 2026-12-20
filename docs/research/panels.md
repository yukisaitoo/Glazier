# Panels

Windows the app floats over everything else and that never take focus: the Space number box now, the switcher panel and the snap preview later.

## A pointer on the top edge of a screen is outside the screen's frame to CGRect.contains

- **Rule:** With the pointer pushed to the very top of a screen, where the menu bar is, `NSEvent.mouseLocation.y` equals the screen frame's `maxY`. `CGRect.contains` counts that edge as outside, so a search for "the screen the pointer is on" finds none. `NSMouseInRect(point, frame, false)` counts the top edge as inside and the bottom edge as outside.
- **Evidence:** `ISS: Sources/InstantSpaceSwitcher/UI/OSDWindow.swift:89-90`.
- **How verified:** `VERIFIED (test: SpaceNumberLayoutTests.aPointerOnTheTopEdgeIsOnThatScreen)` for what `NSMouseInRect` counts as inside. `UNVERIFIED (read in source)` that the pointer really reads `maxY` there.
- **Verified on:** macOS 27.2, 2026-12-20, the `NSMouseInRect` half only.
- **Recheck when:** the box shows on the wrong screen with the pointer in the menu bar.
- **Relied on by:** `SpaceSwitching` (`SpaceNumberLayout`).
