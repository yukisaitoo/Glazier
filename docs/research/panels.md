# Panels

Panels that Glazier shows while another app is the active one: the Space number, the switcher, the Dock previews and the snap preview.

## A borderless panel at status-bar level shows over everything without taking focus

A borderless, non-activating `NSPanel` at `.statusBar` level, ordered in with `orderFrontRegardless()`, shows in front of other apps' windows. It does not become the key window, and the front app stays the front app.

- **Checked:** By hand, 27.2.1, 2026-12-20: `scripts/probe-space-number.sh` at `bb927f5`, fields `level`, `isKey`, `isOnActiveSpace`, `frontmostBefore` and `frontmostAfter`. The owner saw it over a full screen app too. Not checked: over the menu bar.
- **Used by:** `SpaceNumberPanel`, `DockPreviewPanel`.

## A panel hides while its app is not active unless hidesOnDeactivate is false

An `NSPanel` has `hidesOnDeactivate` true by default, where an `NSWindow` has it false. Glazier is hardly ever the active app, so every panel of ours sets it to false.

- **Checked:** Not checked: the defaults are recalled from Apple's reference, and a panel left at true was not tried.
- **Used by:** `SpaceNumberPanel`, `SnapPreviewPanel`, `SwitcherPanel`, `DockPreviewPanel`.
- **Recheck when:** a panel does not show, or goes when another app comes to the front.

## A non-activating panel takes keys and leaves the front app in front

An `NSPanel` with the style `.nonactivatingPanel` whose `canBecomeKey` is true gets the keyboard from `makeKeyAndOrderFront`, and its app does not become the active one. The app the user was in keeps its menu bar. The keys arrive as ordinary key events that a local `NSEvent` monitor sees, also while the panel's alpha is 0. So the switcher takes keys before anything is drawn.

When another window takes the keyboard, asking for it back in the same turn of the run loop is ignored. Ask in the next one.

- **Checked:** By hand, 27.2.1, 2026-12-21, for the keys: press arrows and Return in the switcher, and look for `key: ` lines in the log, category `switcher`. Not checked: that the app behind stays in front, and taking the keyboard back (`AltTab: src/switcher/main-window/TilesPanel.swift`).
- **Used by:** `SwitcherPanel`, `WindowSwitcher`.

## A panel that gives the keyboard back too early loses the window that was picked

When the panel is ordered out, the app that was in front gets the keyboard again for a moment. Some apps answer by coming forward, over the window that was just picked: CapCut did. So make the panel invisible at once, and order it out only when the picked window's app has been asked forward, or after 100 ms.

- **Checked:** Not checked, `AltTab: src/switcher/main-window/TilesPanel.swift` (`orderOutOnceFronted`).
- **Used by:** `SwitcherPanel.dismissOnceFronted`.
- **Recheck when:** a picked window comes forward and falls back again.

## A panel that never has the keyboard still takes clicks, the first one included

A borderless `.nonactivatingPanel` whose `canBecomeKey` is false can be clicked without its app becoming active and without taking the keyboard from the app in front. Its view gets the very first click when `acceptsFirstMouse` answers true. At `.statusBar` level it shows above the Dock.

- **Checked:** Not checked, `AltTab: src/app-windows-panel/DockPreviewPanel.swift`, `AppWindowTile.swift`.
- **Used by:** `DockPreviewPanel`, `DockPreviewView`.
- **Recheck when:** a click on a Dock preview does nothing, or takes the keyboard from the app in front.

## A tracking area that is always active reports the pointer to a panel of an app that is not active

An `NSTrackingArea` with `.activeAlways` sends `mouseMoved`, `mouseEntered` and `mouseExited` whatever the state of its window and app. So a panel follows the pointer over itself with no event tap. A pointer that comes in is told as `mouseEntered`, and `mouseMoved` may only follow with its next movement, so what lights up under the pointer has to answer both. With `.inVisibleRect` the area follows the view's visible part and needs no rebuilding when the view changes size.

- **Checked:** Not checked, Apple's reference for `NSTrackingArea.Options.activeAlways`. Not checked either: whether a `mouseMoved` comes with the movement that enters.
- **Used by:** `TileGridView`, `DockPreviewView`.
- **Recheck when:** the highlight does not follow the pointer.

## A panel can be ordered directly under another app's window

`order(.below, relativeTo:)` takes the number of any window on screen, another app's too, and puts the panel just under it. It works only between windows at the same level, so the snap preview is at the normal level.

- **Checked:** By hand, 27.2.1, 2026-12-21, that the preview shows in the right place during a drag. Not checked: that it is under the dragged window and not over it (`Rectangle: Snapping/FootprintWindow.swift:362-379`).
- **Used by:** `SnapPreviewPanel`.
- **Recheck when:** the outline covers the window being dragged, or hides behind other windows.

## A window on every Space stays on screen through a Space switch

A window with `.canJoinAllSpaces` is on screen before, during and after a switch, also when it was ordered under another app's window. A window without it stays on the Space it was ordered in on. `.fullScreenAuxiliary` lets either kind show over a full screen app.

- **Checked:** By hand, 27.2.1: the Space number stays up and changes its number through fast switches (2026-12-20), and the snap preview is still there after a window is held at a side edge until the Space changes (2026-12-24). Not checked: a window on one Space (`ISS: Sources/InstantSpaceSwitcher/UI/OSDWindow.swift:50-60`).
- **Used by:** `SpaceNumberPanel`, `SnapPreviewPanel`, `SwitcherPanel`, `DockPreviewPanel`.
- **Recheck when:** the box blinks between fast switches.

## A window on one Space moves to the active Space only by being ordered out and in

`orderFrontRegardless()` does not bring over a window that is still ordered in on another Space. Look at `isOnActiveSpace`, and call `orderOut` first when it is false. A new `collectionBehavior` also takes effect only when the window is ordered in again.

- **Checked:** Not checked, `ISS: Sources/InstantSpaceSwitcher/UI/OSDWindow.swift:79-83, 100-104`.
- **Used by:** `OnboardingWindow.showWithoutFocus`.
- **Recheck when:** the setup window does not come up on the active Space when a step is done.

## A view change shows a frame later than an alpha change

A window's `alphaValue` changes in the window server at once, and a changed label is drawn at the next display pass. A window made visible right after its text changed shows the old text for one frame. Draw it first: `layoutSubtreeIfNeeded()`, `display()`, `CATransaction.flush()`.

- **Checked:** Not checked, `ISS: Sources/InstantSpaceSwitcher/UI/OSDWindow.swift:132-138`.
- **Used by:** `SpaceNumberPanel.drawNow`.
- **Recheck when:** the old number flashes in the box.

## Setting alpha through the animator ends a fade that is under way

Set `animator().alphaValue` again, in an animation group of duration 0, and it replaces the fade that runs. Reading `alphaValue` during a fade does not say how far it has got, so "is the box up" is a flag of our own.

- **Checked:** Not checked, `ISS: Sources/InstantSpaceSwitcher/UI/OSDWindow.swift:11-13, 125-129`. `scripts/probe-space-number.sh` at `bb927f5` shows only the ends: alpha 1, then 0.
- **Used by:** `SpaceNumberPanel`, `SpaceNumberPolicy`, `SnapPreviewPanel`.
- **Recheck when:** a box that was fading stays half visible after a switch.

## A material in a clear window is shaped with a mask image

An `NSVisualEffectView` that fills a clear, borderless window gets its round corners from `maskImage`, a small rounded square with cap insets. A corner radius on its layer is not enough: with that, and the window's own shadow on, the owner saw something square behind the corners. The mask and `hasShadow = false` went in together, and which of the two cured it was not tried. Keep both.

- **Checked:** By hand, 27.2.1, 2026-12-20: `scripts/probe-space-number.sh` at `bb927f5`, the picture ending in `-on-screen.png`.
- **Used by:** `SpaceNumberView`, `SpaceNumberPanel`, `SnapPreviewView`, `SnapPreviewPanel`.
- **Recheck when:** a square shows behind the corners of the box or of the snap preview.

## A glass view needs its layer clipped to its corners

`NSGlassEffectView` with a `cornerRadius` and nothing else draws a straight outline outside its rounded glass. Clip its layer to the same radius, with the continuous corner curve. It draws only what is in its `contentView`.

- **Checked:** Not checked, `AltTab: src/kit/EffectViewSpecs.md`, which does not know the cause. A render cannot show it: look at all four corners of the real panel, light and dark.
- **Used by:** `NativeLook.roundCorners`.

## A pointer on the top edge of a screen is outside the screen's frame to CGRect.contains

With the pointer pushed to the very top, `NSEvent.mouseLocation.y` equals the frame's `maxY`, which `CGRect.contains` counts as outside. So a search for the screen the pointer is on finds none. `NSMouseInRect(point, frame, false)` counts the top edge as inside and the bottom edge as outside.

- **Checked:** By test (test: SpaceNumberLayoutTests.aPointerOnTheTopEdgeIsOnThatScreen) for `NSMouseInRect`. Not checked: that the pointer reads `maxY` there (`ISS: Sources/InstantSpaceSwitcher/UI/OSDWindow.swift:89-90`).
- **Used by:** `SpaceNumberLayout`.

## A view can give tooltips and VoiceOver elements for things it draws as layers

`addToolTip(_:owner:userData:)` gives a rectangle of a view a tooltip. An `NSString` can be its own owner, since an owner without `view:stringForToolTip:point:userData:` is asked for its `description`. The view does not keep the owner alive. A window shows tooltips while its app is in the background only with `allowsToolTipsWhenApplicationIsInactive`.

For VoiceOver, `setAccessibilityChildren` takes `NSAccessibilityElement` objects, each with a role, a label and a frame in screen coordinates.

- **Checked:** Our code only: `TileGridViewTests` shows that the rectangles and elements are made. Not checked: that a tooltip shows, that it goes with the panel, and that VoiceOver reads a tile. AltTab clears a leftover tooltip with the private `abortAllToolTips`.
- **Used by:** `TileToolTips`, `TileGridView`, `TileAccessibilityElement`.
- **Recheck when:** a tooltip stays behind after its panel has gone.

## A window opened at the back by a background process stays out of the way

A process with the accessory activation policy that opens a window with `orderBack` never becomes the front app, and its window appears behind the others. `orderFrontRegardless` puts the window in front, still without making the app active.

- **Checked:** By hand, 27.2, 2026-12-17: `scripts/probe-window-move.sh` at `bb927f5`, with and without `--front`. On an empty desktop the window is of course seen.
- **Used by:** `OnboardingWindow.showWithoutFocus`.
