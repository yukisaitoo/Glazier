# Testing facts

What macOS lets a check do to a real window without disturbing the person at the Mac, what a drawing with no window on screen shows and what it does not, and why there is no virtual display to test on. The checks themselves are in `docs/testing.md`.

## Checks on real windows

That writing a window's frame does not bring it forward is in `windows.md`.

### A window opened at the back by a background process stays out of the way

A process with the accessory activation policy that opens a window with `orderBack` never becomes the front app, and its window appears behind the others. `orderFrontRegardless` puts the window in front, still without making the app active.

- **Checked:** By hand, 27.2, 2026-12-17: `scripts/probe-window-move.sh`, with and without `--front`. On an empty desktop the window is of course seen.
- **Used by:** `GlazierFixture`, `SettingsWindowProbe`, `OnboardingWindow.showWithoutFocus`.

### Starting the app with `open -g` does not bring it forward

`open -n -g -W <app> --args ...` starts a new copy in the background and waits for it to quit. The app in use stays in front.

- **Checked:** By hand, 27.2, 2026-12-17: `scripts/probe-window-move.sh`, field `frontmostBefore`.
- **Used by:** every script that starts the test copy.

### A probe becomes the active app by opening its own bundle again

A process with the accessory policy that was started with `open -n` from a shell does not become the active app by asking. Not with `NSApp.activate()` and `makeKeyAndOrderFront`, not with `NSRunningApplication.current.activate(options: [])`, and not with the regular policy. Its window is in front and drawn as a background window. Running `/usr/bin/open` on its own bundle path works: within about a second the process is active and its window is key.

When Mission Control is then closed through `open -g -a "Mission Control"`, the app that was in front before comes back about 300 ms before Mission Control has gone. So such a probe sees it open with its window key, and close with its window at the back.

- **Checked:** By hand, 27.2.1, 2026-12-22: `scripts/probe-settings-focus.sh 3`, field `becameActiveBy`. The ways that fail were tried once.
- **Used by:** `SettingsFocusProbe`.
- **Recheck when:** the probe reports `becameActiveBy: nothing`.

### Full screen takes over the display and the focus

A background process that puts its window into full screen gets a Space of its own on that display, becomes the front app, and that Space is shown. Ending the process undoes all three. So full screen on a real display is a check the owner starts, and nothing tells the fixture to go full screen before its window is known to be on a virtual display.

- **Checked:** By hand, 27.2, 2026-12-17, by accident: the fixture took the owner's screen for about five seconds.
- **Used by:** `scripts/probe-virtual-display.sh`, which stops when the window is on another display.

### A window can be captured while it is behind other windows

`SCScreenshotManager` with a filter for one window (`SCContentFilter(desktopIndependentWindow:)`) returns that whole window, title bar included, even when another covers it. Nothing is brought forward.

- **Checked:** By hand, 27.2, 2026-12-17: `scripts/probe-window-move.sh`, field `capture`, and the PNG beside the result. Not checked here: a window on another Space, a minimised or a full screen one. What AltTab found for those is in `windows.md`.
- **Used by:** `WindowCapture`, `WindowWatchProbe`, the pictures in the switcher.

### A window at the back is drawn as a background window

A switch that is on is grey, a default button has no accent colour, the title is dim and the close buttons are grey. So a capture of such a window shows its shape, sidebar and layout truthfully, and its colours as the user hardly sees them. Judge colours from the gallery's renders or from the preview.

- **Checked:** By hand, 27.2, 2026-12-19: `scripts/gallery.sh --captures`, then compare `build/gallery/window-windowSnapping-light.png` with `build/gallery/snapping-on-light.png`.
- **Used by:** `SettingsWindowProbe`.

### A capture right after a change of page can show the old sidebar row in bold

When the settings window changes page from code while it is at the back, a capture 0.7 seconds later shows the new row highlighted and the old one still in bold. A change of the window's appearance makes all of it draw again, and a capture after that is right.

- **Checked:** By hand, 27.2, 2026-12-19: `scripts/gallery.sh --captures` with and without the change of appearance. Not checked: the cause, and whether a window the user can see does the same.
- **Used by:** `SettingsWindowProbe.captureEveryPage`.

### The window server needs a moment to list a new window

A window that has just been ordered in can be missing from ScreenCaptureKit's list. A probe that captures its own new window waits or asks again until it is there, and keeps a window that goes by itself on screen meanwhile.

- **Checked:** Not checked how long it takes. `SettingsWindowProbe` asks every 120 ms, and once had its window captured twice within 0.63 seconds.
- **Used by:** `SpaceNumberProbe`, `SettingsWindowProbe`.
- **Recheck when:** a probe says that ScreenCaptureKit does not list its window.

### A capture's pixels are in the display's colour space

The image is tagged with the colour space of the display the window is on, and its numbers are in that space: sRGB (0.10, 0.60, 0.50) came back as (0.34, 0.65, 0.58) on the built-in screen. The probe's own conversion to sRGB did not change that, and why is not known. So don't compare a captured colour with a drawn one. Compare shapes, sizes, or two captures from the same display.

- **Checked:** By hand, 27.2, 2026-12-17: `scripts/probe-window-move.sh`, fields `centreRed`, `centreGreen`, `centreBlue`.
- **Used by:** every check that reads a capture.

### A capture of one window shows a material with nothing behind it

A window whose background is an `NSVisualEffectView` comes back as a flat fill in the material's tint. A capture of the display (`SCContentFilter(display:excludingWindows:)`) with a `sourceRect` shows the material blurred over what is behind it. The rect is in points from the display's top left, and one capture takes about 20 ms once the shareable content is there. Such a picture holds whatever is on screen, so it stays in `build/`.

- **Checked:** By hand, 27.2.1, 2026-12-20: `scripts/probe-space-number.sh`, which keeps both pictures. The 20 ms came from a burst no script repeats.
- **Used by:** `SpaceNumberProbe`.

## Drawing without a window on screen

`OffscreenRenderer` in `Sources/TestSupport` does this for every render test.

### A view in a window that is never shown still draws fully

Put the view in a borderless `NSWindow` that is never ordered in, lay it out, let the run loop turn once, and draw it with `cacheDisplay(in:to:)`. SwiftUI forms, switches, pickers, sliders and buttons all draw. Setting `window.appearance` switches the whole picture between light and dark.

Two steps were never tried without: the wait of 0.05 seconds, which every render pays for, and the view behind that fills with `windowBackgroundColor`, since `cacheDisplay` draws views and not the window's own background.

- **Checked:** By test (test: OffscreenRendererTests.drawsWindowBackedSwiftUIControls) and (test: OffscreenRendererTests.followsTheRequestedAppearance).
- **Used by:** every render test.

### A window that says it has the key appearance draws active controls

Before AppKit draws a control it asks the window `hasKeyAppearance`. A window that is never shown answers no, and its switches come out grey and its default button without the accent colour. A subclass that answers yes gets the look of the front window. The method is not in the SDK: declare an `@objc` method of that name.

Overriding `isKeyWindow` and `isMainWindow` changes nothing, and neither does posting the did-become-key notifications, nor answering `_hasKeyAppearance`, `_hasActiveAppearance`, `_hasActiveControls` or `_hasMainAppearance`. SwiftUI's `appearsActive` turns only the default button blue.

- **Checked:** By test (test: OffscreenRendererTests.drawsControlsAsInTheFrontWindow).
- **Used by:** `OffscreenRenderer`. The app itself never replaces this method.

### Plain layers draw offscreen, and a glass view draws as a flat fill

`cacheDisplay` draws layers added by hand: images, text cut short with dots, a rounded fill, opacity, also inside a scroll view. An `NSGlassEffectView` and an `NSVisualEffectView` come out as one flat colour that follows the appearance, in their rounded shape, with what is on top of them. So a render shows layout, type and icons, and not how glass or a material looks. Judge that by eye, in the preview.

- **Checked:** By hand, 27.2.1, 2026-12-21: `scripts/render.sh <dir>`, then `switcher-rows-dark.png` and `space-number-light.png`. By test (test: SpaceNumberViewTests.drawsTheNumber) for what is on top.
- **Used by:** the renders of the switcher, the Dock previews, the Space number and the snap preview.

### A shadow cast by an empty layer does not show offscreen

A layer with a `shadowPath` and no contents casts a shadow on screen and none in a render. The switcher puts such a layer behind each picture. Rounded corners do draw.

- **Checked:** By hand, 27.2.1, 2026-12-21, for the render: `switcher-pictures-light.png`. Not checked: that the shadow shows on screen.
- **Used by:** whoever judges the switcher's tiles from a render.

### A sidebar list does not draw offscreen as it does in a window

A list in the sidebar style draws on a flat grey fill and not on the sidebar's material. In a `NavigationSplitView` its selected row once came out as a black bar with no label. Judge a sidebar from a capture of the real window: `scripts/gallery.sh --captures`. A page of a grouped form renders faithfully.

- **Checked:** By hand, 27.2, 2026-12-19, for the grey fill: `build/gallery/preview-picker.png` after `scripts/gallery.sh`. Not checked: that the black bar still happens.
- **Used by:** `ScenarioRenderGallery`, which draws a settings page alone.

### Increase Contrast draws offscreen only where SwiftUI does the drawing

While Increase Contrast is off in System Settings, a window with a high contrast appearance draws exactly as with the plain one. SwiftUI's environment value `_colorSchemeContrast`, set to `.increased`, changes what SwiftUI draws itself: separators, secondary text, the fill of a button and of a slider's track. It reaches nothing drawn by AppKit or by hand-made layers, so not the switcher, the Space number or the snap preview. What the real setting adds was not looked at: judge that with the setting on.

- **Checked:** By test (test: OffscreenRendererTests.aHighContrastAppearanceDrawsAsThePlainOne) and (test: OffscreenRendererTests.theContrastEnvironmentValueChangesWhatSwiftUIDraws). The value is underscored: if it goes, the second test stops compiling.
- **Used by:** `ScenarioRenderGallery`, for `GLAZIER_RENDER_CONTRAST=1 scripts/render.sh <dir>`.

### Text in a Mac app does not follow a text size setting

SwiftUI on macOS draws text at one size whatever `dynamicTypeSize` it is given. The Text Size setting in System Settings is kept per app, and its list holds Apple's apps only. So there are no renders in larger text.

- **Checked:** By test (test: OffscreenRendererTests.textKeepsItsSizeAtALargerDynamicTypeSize). When it fails, text has begun to scale and the pages need a look at the larger sizes. By hand, 27.2.1, 2026-12-21, for the list: `defaults read com.apple.universalaccess FontSizeCategory`.
- **Used by:** `docs/design.md`.

## A virtual display

Private CoreGraphics classes (`CGVirtualDisplay` and three beside it, declared in `Sources/VirtualDisplayAPI`) make a display with no hardware behind it, with no permission. The hope was a place for test windows and Spaces that nobody sees. A window can be put there, moved and captured, and the display gets its own list of Spaces and goes away with its process. It is not used all the same, because of the next two entries. Nor would it make a Space switch a polite check: a second Space there takes a full screen window, and nobody knows whether a switch can be aimed at that display, since it goes to the one the pointer is on.

All of it was seen by hand on 27.2, 2026-12-17, on a MacBook with only its built-in display, with `scripts/probe-virtual-display.sh`. Never run that without the owner's go-ahead.

### Attaching a virtual display changes the built-in display's resolution

The built-in display went from 1680 by 1050 to 1440 by 900 the moment the virtual one was attached, and back when it went. 47 windows changed their frame meanwhile.

- **Checked:** By hand, twice: `during.json` and `after.json`. Not checked: the cause. macOS seems to keep a resolution for each set of displays, and a new set starts at the panel's default.
- **Used by:** the rule that this probe needs a go-ahead.

A way out nobody has tried: with the display attached, set the built-in one back to the owner's resolution and save that for good. The virtual display has the same identifier at every run, because the fixture gives the same vendor, product and serial number, so macOS might remember. It writes a display preference, so ask first.

### A full screen window on a virtual display takes the focus, and killing it strands its Space

Full screen there adds a Space to that display alone and leaves the real one as it was. But the fixture becomes the front app, so the keyboard points at a window nobody can see.

When the fixture was killed in full screen, the display vanished and its full screen Space moved to the real display and stayed, with no window in it. So the fixture leaves full screen before it exits on a terminate or interrupt signal, and the script waits for it. That has not been run on a virtual display. A kill signal cannot be caught, so never send one then.

To clear a stray Space: open Mission Control, move the pointer over its thumbnail and click the button at its top left. Restarting the Dock does not help: the Space is saved in `com.apple.spaces`, and the Dock reads it back.

- **Checked:** By hand: `scripts/probe-virtual-display.sh --full-screen`. Not checked: that leaving full screen first avoids it.
- **Used by:** `GlazierFixture`.

### A window must be created for the screen, not just at coordinates on it

A window made with global coordinates inside the virtual screen came up on the main display. `NSWindow(contentRect:styleMask:backing:defer:screen:)`, with a rect relative to that screen, puts it there. Why is not known.

- **Checked:** By hand: the script prints the fixture's `note` line and stops when the window is on another display.
- **Used by:** `GlazierFixture`. Find the display by the ID the fixture prints: that number changes from run to run.
