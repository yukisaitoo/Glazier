# Panels

Windows the app floats over everything else and that never take focus: the Space number box now, the switcher panel and the snap preview later.

## A borderless panel at status-bar level shows over everything without taking focus

- **Rule:** A borderless, non-activating `NSPanel` at `.statusBar` level, ordered in with `orderFrontRegardless()` by an app that is not the active one, shows in front of other apps' windows. It does not become the key window and the front app does not change. `hidesOnDeactivate` must be false: a panel's default is true, and the app is never active.
- **Evidence:** `ISS: Sources/InstantSpaceSwitcher/UI/OSDWindow.swift:19-29` for the set-up, which there is an `NSWindow`. Run here with the real panel while a browser was the front app: level 25, on the active Space, not key, the front app the same before and after, alpha 1 while shown and 0 after the fade.
- **How verified:** `VERIFIED (command)`: `scripts/probe-space-number.sh`, fields `level`, `isKey`, `isOnActiveSpace`, `frontmostBefore`, `frontmostAfter`, `alphaWhileShown`, `alphaAfterFade`. `UNVERIFIED (inferred)` that `hidesOnDeactivate` left at true would hide it: not tried.
- **Verified on:** macOS 27.2.1, 2026-12-20.
- **Recheck when:** a macOS update.
- **Relied on by:** `SpaceSwitching` (`SpaceNumberPanel`). The probe does not show that the box is in front of a full-screen app or of the menu bar.

## A window on every Space stays on screen through a Space switch

- **Rule:** A window with `.canJoinAllSpaces` is on screen before, during and after a switch, so it can stay up through switches made one after another. A window without it stays on the Space it was ordered in on: an instant switch takes it off screen at once, and the Dock's slide carries it away with its Space. `.fullScreenAuxiliary` lets either kind show over a full-screen app.
- **Evidence:** `ISS: Sources/InstantSpaceSwitcher/UI/OSDWindow.swift:50-60`.
- **How verified:** `UNVERIFIED (read in source)`.
- **Recheck when:** the box rides along with a slide, or blinks between fast switches.
- **Relied on by:** `SpaceSwitching` (`SpaceNumberPanel`, `SpaceNumberPolicy.staysOnAllSpaces`).

## A window on one Space moves to the active Space only by being ordered out and in

- **Rule:** `orderFrontRegardless()` on a window that is still ordered in on another Space does not bring it to the active one. `isOnActiveSpace` tells the case, and `orderOut` followed by `orderFrontRegardless()` puts the window on the active Space. The same is needed after changing `collectionBehavior`: the new value takes effect when the window is ordered in again.
- **Evidence:** `ISS: Sources/InstantSpaceSwitcher/UI/OSDWindow.swift:79-83, 100-104`.
- **How verified:** `UNVERIFIED (read in source)`.
- **Recheck when:** with Quick slide on, the number does not show after a switch.
- **Relied on by:** `SpaceSwitching` (`SpaceNumberPanel`).

## A view change shows a frame later than an alpha change

- **Rule:** Setting a window's `alphaValue` takes effect in the window server at once. A changed label is only drawn on the next display pass. So a window made visible right after its text was changed shows the old text for one frame, unless the window is drawn first: `layoutSubtreeIfNeeded()`, `display()`, `CATransaction.flush()`.
- **Evidence:** `ISS: Sources/InstantSpaceSwitcher/UI/OSDWindow.swift:132-138`.
- **How verified:** `UNVERIFIED (read in source)`.
- **Recheck when:** the old number flashes in the box.
- **Relied on by:** `SpaceSwitching` (`SpaceNumberPanel.drawNow`).

## Setting alpha through the animator ends a fade that is under way

- **Rule:** While `animator().alphaValue` is fading a window, setting `alphaValue` through the animator again inside an animation group of duration 0 replaces the fade. And while a fade runs, reading `alphaValue` does not say how far it has got, so "is the box up" is kept as a flag of the app's own.
- **Evidence:** `ISS: Sources/InstantSpaceSwitcher/UI/OSDWindow.swift:11-13, 125-129`.
- **How verified:** `UNVERIFIED (read in source)`. `scripts/probe-space-number.sh` shows only the ends: alpha 1 while shown, 0 once the fade is over.
- **Recheck when:** a box that was fading stays half visible after a switch.
- **Relied on by:** `SpaceSwitching` (`SpaceNumberPanel.setAlpha`, `SpaceNumberPolicy.isShowing`).

## A pointer on the top edge of a screen is outside the screen's frame to CGRect.contains

- **Rule:** With the pointer pushed to the very top of a screen, where the menu bar is, `NSEvent.mouseLocation.y` equals the screen frame's `maxY`. `CGRect.contains` counts that edge as outside, so a search for "the screen the pointer is on" finds none. `NSMouseInRect(point, frame, false)` counts the top edge as inside and the bottom edge as outside.
- **Evidence:** `ISS: Sources/InstantSpaceSwitcher/UI/OSDWindow.swift:89-90`.
- **How verified:** `VERIFIED (test: SpaceNumberLayoutTests.aPointerOnTheTopEdgeIsOnThatScreen)` for what `NSMouseInRect` counts as inside. `UNVERIFIED (read in source)` that the pointer really reads `maxY` there.
- **Verified on:** macOS 27.2, 2026-12-20, the `NSMouseInRect` half only.
- **Recheck when:** the box shows on the wrong screen with the pointer in the menu bar.
- **Relied on by:** `SpaceSwitching` (`SpaceNumberLayout`).
