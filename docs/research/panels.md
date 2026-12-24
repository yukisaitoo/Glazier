# Panels

Panels the app shows without becoming the active app: the Space number box, the switcher, the Dock previews and the snap preview.

## A borderless panel at status-bar level shows over everything without taking focus

- **Rule:** A borderless, non-activating `NSPanel` at `.statusBar` level, ordered in with `orderFrontRegardless()` by an app that is not the active one, shows in front of other apps' windows. It does not become the key window and the front app does not change.
- **Evidence:** `ISS: Sources/InstantSpaceSwitcher/UI/OSDWindow.swift:19-29` for the set-up, which there is an `NSWindow`. Run here with the real panel while a browser was the front app: level 25, on the active Space, not key, the front app the same before and after, alpha 1 while shown and 0 after the fade.
- **How verified:** `VERIFIED (command)`: `scripts/probe-space-number.sh`, fields `level`, `isKey`, `isOnActiveSpace`, `frontmostBefore`, `frontmostAfter`, `alphaWhileShown`, `alphaAfterFade`.
- **Verified on:** macOS 27.2.1, 2026-12-20.
- **Recheck when:** a macOS update.
- **Relied on by:** `SpaceSwitching` (`SpaceNumberPanel`). The probe does not show that the box is in front of a full-screen app or of the menu bar.

## A panel hides while its app is not active unless hidesOnDeactivate is false

- **Rule:** An `NSPanel` has `hidesOnDeactivate` true by default, where an `NSWindow` has it false. Glazier is hardly ever the active app, so each of its panels sets it to false.
- **Evidence:** `ISS: Sources/InstantSpaceSwitcher/UI/OSDWindow.swift:19-29`, which there is an `NSWindow` and does not set it. The two defaults are from Apple's reference, from memory, not re-read for this entry.
- **How verified:** `UNVERIFIED (inferred)` that a panel left at true would not show: not tried.
- **Recheck when:** a panel does not show, or goes when another app comes to the front.
- **Relied on by:** `SpaceSwitching` (`SpaceNumberPanel`), `Snapping` (`SnapPreviewPanel`), `Switcher` (`SwitcherPanel`, `AppWindowsPanel`).

## A material in a clear window is shaped with a mask image

- **Rule:** An `NSVisualEffectView` that fills a clear, borderless window gets its rounded shape from `maskImage`: a small rounded-square image with cap insets, which AppKit stretches. The mask shapes the material itself. A corner radius on the view's layer is not used for this.
- **Evidence:** The box was first shaped by a layer corner radius, as in `ISS: Sources/InstantSpaceSwitcher/UI/OSDWindow.swift:31-35`. The owner saw, after real Space switches on 2026-12-20, "a slight background overhang on the corners": the box curved, with something square behind it. Captures of the screen around the box made by the probe showed clean corners with the layer radius, while the box appeared, stayed and faded, so the overhang was never reproduced. The mask image and `hasShadow = false` were put in against the two likely causes: a material not clipped by the layer, and a shadow taken from the square window.
- **How verified:** `VERIFIED (command)` that the masked box is rounded on screen and offscreen: `scripts/probe-space-number.sh`, picture `space-number.json-on-screen.png`, and `scripts/render.sh`. With both changes in, the owner switched Spaces again on 2026-12-20 and reported the overhang gone. Which of the two removed it was not tried.
- **Verified on:** macOS 27.2.1, 2026-12-20.
- **Recheck when:** a square shows behind the corners of the box or of the snap preview.
- **Relied on by:** `SpaceSwitching` (`SpaceNumberView`, `SpaceNumberPanel`), `Snapping` (`SnapPreviewView`, `SnapPreviewPanel`).

## A window on every Space stays on screen through a Space switch

- **Rule:** A window with `.canJoinAllSpaces` is on screen before, during and after a switch, so it can stay up through switches made one after another. A window without it stays on the Space it was ordered in on: an instant switch takes it off screen at once, and the Dock's slide carries it away with its Space. `.fullScreenAuxiliary` lets either kind show over a full-screen app.
- **Evidence:** `ISS: Sources/InstantSpaceSwitcher/UI/OSDWindow.swift:50-60`.
- **How verified:** `VERIFIED (command)`, by hand, for the window on every Space: the owner switched fast on 2026-12-20 and the box stayed up while its number changed. The same run showed it over a full-screen app. `UNVERIFIED (read in source)` for the window on one Space: the owner used the quick slide and did not say what the old number did.
- **Verified on:** macOS 27.2.1, 2026-12-20.
- **Under another app's window:** a panel on every Space that was ordered directly under another app's window is still there after the switch. `VERIFIED (command)`, by hand: on 2026-12-24, with the release build at `1b67d5f`, the owner held a dragged window at a side edge until the Space changed, and reported that the snap preview works. To repeat: do the same, and look for the preview behind the window before letting go.
- **Recheck when:** the box rides along with a slide, or blinks between fast switches.
- **Relied on by:** `SpaceSwitching` (`SpaceNumberPanel`, whose box is always on every Space), `Snapping` (`SnapPreviewPanel`).

## A window on one Space moves to the active Space only by being ordered out and in

- **Rule:** `orderFrontRegardless()` on a window that is still ordered in on another Space does not bring it to the active one. `isOnActiveSpace` tells the case, and `orderOut` followed by `orderFrontRegardless()` puts the window on the active Space. The same is needed after changing `collectionBehavior`: the new value takes effect when the window is ordered in again.
- **Evidence:** `ISS: Sources/InstantSpaceSwitcher/UI/OSDWindow.swift:79-83, 100-104`.
- **How verified:** `UNVERIFIED (read in source)`.
- **Recheck when:** the setup window does not come up on the active Space when a step is done.
- **Relied on by:** `Permissions` (`OnboardingWindow.showWithoutFocus`).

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
- **Relied on by:** `SpaceSwitching` (`SpaceNumberPanel.setAlpha`, `SpaceNumberPolicy.isShowing`), `Snapping` (`SnapPreviewPanel`).

## A pointer on the top edge of a screen is outside the screen's frame to CGRect.contains

- **Rule:** With the pointer pushed to the very top of a screen, where the menu bar is, `NSEvent.mouseLocation.y` equals the screen frame's `maxY`. `CGRect.contains` counts that edge as outside, so a search for "the screen the pointer is on" finds none. `NSMouseInRect(point, frame, false)` counts the top edge as inside and the bottom edge as outside.
- **Evidence:** `ISS: Sources/InstantSpaceSwitcher/UI/OSDWindow.swift:89-90`.
- **How verified:** `VERIFIED (test: SpaceNumberLayoutTests.aPointerOnTheTopEdgeIsOnThatScreen)` for what `NSMouseInRect` counts as inside. `UNVERIFIED (read in source)` that the pointer really reads `maxY` there.
- **Verified on:** macOS 27.2, 2026-12-20, the `NSMouseInRect` half only.
- **Recheck when:** the box shows on the wrong screen with the pointer in the menu bar.
- **Relied on by:** `SpaceSwitching` (`SpaceNumberLayout`).

## A panel can be ordered directly under another app's window

- **Rule:** `order(.below, relativeTo:)` takes the window number of any window on screen, another app's too, and puts the panel just under it: over every window that was under that one. It only works when both are at the same window level, so a panel that is to sit under an ordinary window is at the normal level.
- **Evidence:** `Rectangle: Snapping/FootprintWindow.swift:362-379`, with its comment "Relative ordering only applies within the same window level". Run here in the release build: the owner dragged windows to the screen's edges on 2026-12-21 and said the outline "does appear and it is correct".
- **How verified:** `UNVERIFIED (read in source)` for the ordering. The owner's report shows the panel is seen during a drag, at the right place. It does not say whether it was under the dragged window or over it, and no probe looks.
- **Verified on:** macOS 27.2.1, 2026-12-21, as far as that goes.
- **Recheck when:** the outline covers the window being dragged, or hides behind other windows.
- **Relied on by:** `Snapping` (`SnapPreviewPanel`).

## A non-activating panel takes keys and leaves the front app in front

- **Rule:** An `NSPanel` with the `.nonactivatingPanel` style whose `canBecomeKey` is true becomes the key window on `makeKeyAndOrderFront` without its app becoming the active one. The app the user was in stays the front app, with its menu bar, and the panel gets the keys, which reach the app as ordinary key events that a local `NSEvent` monitor sees. Made key while its alpha is 0, it takes keys before anything is drawn. When another window takes the keyboard from it, asking for it back in the same turn of the run loop is ignored: it has to be asked for on the next turn.
- **Evidence:** `AltTab: src/switcher/main-window/TilesPanel.swift` (`show`, `windowDidResignKey`), `src/events/KeyboardEvents.swift`.
- **How verified:** `VERIFIED (command)` that the panel gets keys through a local monitor: the release build's log on 2026-12-21 has a line for each arrow key and each Return the owner pressed with the panel up, and each Return picked. To repeat: use those keys in the switcher and look for the `key: ` lines, category `switcher`. `UNVERIFIED (read in source)` for the rest: that the app behind stays the front app, and that the keyboard is taken back when lost. The owner used it and reported no fault, which is not the same as having looked for one.
- **Verified on:** macOS 27.2.1, 2026-12-21, for the keys.
- **Recheck when:** macOS is updated.
- **Relied on by:** `Switcher` (`SwitcherPanel`, `WindowSwitcher`).

## A panel that gives the keyboard back too early loses the window that was picked

- **Rule:** Ordering the key panel out makes the app that was in front the key app again for a moment. Some apps answer that by bringing themselves forward again, over the window that was just asked to the front (the fork saw it with CapCut). So the panel is made invisible at once and ordered out only when the picked window's app has been asked forward, or after 100 ms.
- **Evidence:** `AltTab: src/switcher/main-window/TilesPanel.swift` (`orderOutOnceFronted`, `keyHoldLimit`).
- **How verified:** `UNVERIFIED (read in source)`.
- **Verified on:** not yet.
- **Recheck when:** a picked window comes forward and falls back again.
- **Relied on by:** `Switcher` (`SwitcherPanel.dismissOnceFronted`).

## A glass view needs its layer clipped to its corners

- **Rule:** `NSGlassEffectView` draws only what is inside its `contentView`. With its `cornerRadius` set and nothing else, macOS 27 draws a straight outline outside the rounded glass. Making the view layer-backed and clipping the layer to the same radius, with the continuous corner curve, hides it.
- **Evidence:** `AltTab: src/kit/EffectView.swift`, `EffectViewSpecs.md`, which says the cause is not known and that the clip should be rechecked on a later macOS.
- **How verified:** `UNVERIFIED (read in source)`. An offscreen render draws the glass as a flat fill and cannot show the outline: look at all four corners of the real panel, light and dark.
- **Verified on:** not yet.
- **Recheck when:** macOS is updated.
- **Relied on by:** `Switcher` (`NativeLook.roundCorners`, for `TileGridView` and `AppWindowsView`).

## A tracking area that is always active reports the pointer to a panel of an app that is not active

- **Rule:** A view's `NSTrackingArea` made with `.activeAlways` sends `mouseMoved`, `mouseEntered` and `mouseExited` whatever the state of its window and its app. A panel of a menu bar app that is never the active app can so follow the pointer over itself with no event tap. With `.inVisibleRect` the area follows the view's visible part and needs no rebuilding when the view is resized.
- **Evidence:** Apple's reference for `NSTrackingArea.Options.activeAlways`: "The owner of the tracking area receives messages regardless of first-responder status, window status, or application status."
- **How verified:** `UNVERIFIED (inferred)`: read in Apple's reference, not seen in the switcher's panel.
- **Verified on:** not yet.
- **Recheck when:** the highlight under the pointer is seen not to follow it.
- **Relied on by:** `Switcher` (the highlight under the pointer in `TileGridView` and `AppWindowsView`).

## A view can give tooltips and VoiceOver elements for things it draws as layers

- **Rule:** `NSView.addToolTip(_:owner:userData:)` gives a rectangle of a view a tooltip with no subview there. The owner is asked for the text: an object that does not answer `view:stringForToolTip:point:userData:` is asked for its `description`, so an `NSString` serves as its own owner. The view does not keep the owner alive. For VoiceOver, a view's `setAccessibilityChildren` takes `NSAccessibilityElement` objects, each with a role, a label and a frame in screen coordinates, which a subclass can work out when asked by overriding `accessibilityFrame`.
- **Evidence:** Apple's reference for `addToolTip(_:owner:userData:)` and for `NSAccessibilityElement`. The fork has neither: its tiles are views with a text field, and each is its own accessibility element (`AltTab: src/switcher/main-window/TileView.swift:34, 37, 206-211`).
- **How verified:** `UNVERIFIED (inferred)`. `TileGridViewTests` shows that the rectangles and the elements are made, not that a tooltip appears or that VoiceOver reads a tile. The header `NSWindow.h` says a window shows tooltips while its app is in the background only with `allowsToolTipsWhenApplicationIsInactive`, whose default is false: both panels set it. Not known either: whether a tooltip then shows in them, and whether one stays on screen after the panel hides. The fork clears a leftover with the private `abortAllToolTips`, which is not carried.
- **Verified on:** not yet.
- **Recheck when:** a tooltip is seen to stay behind, or VoiceOver is tried on the switcher.
- **Relied on by:** `Switcher` (`TileToolTips`, for the switcher and the Dock previews, `TileGridView.describeTiles`, `TileAccessibilityElement`).

## A panel that never has the keyboard still takes clicks, the first one included

- **Rule:** A borderless `.nonactivatingPanel` whose `canBecomeKey` is false is clicked like any window without its app becoming active and without taking the keyboard from the app in front. Its content view gets `mouseDown` and `mouseUp` for the very first click when it answers `acceptsFirstMouse` with true. Ordered in with `orderFrontRegardless` at the `.statusBar` level it shows above the Dock.
- **Evidence:** `AltTab: src/app-windows-panel/AppWindowsPanel.swift` (`canBecomeKey`, `level`, `orderFrontInvisible`), `AppWindowTile.swift` (`acceptsFirstMouse`, `mouseUp`).
- **How verified:** `UNVERIFIED (read in source)`.
- **Verified on:** not yet.
- **Recheck when:** a click on a Dock preview does nothing, or takes the keyboard from the app in front.
- **Relied on by:** `Switcher` (`AppWindowsPanel`, `AppWindowsView`).
