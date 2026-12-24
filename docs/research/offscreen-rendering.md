# Offscreen rendering

Drawing a view to an image with nothing on screen, so UI can be reviewed without interrupting whoever is using the Mac. The code is `OffscreenRenderer` in `Sources/TestSupport`.

## A view in a window that is never shown still draws fully

- **Rule:** Put the view in a borderless `NSWindow` that is never ordered in, lay it out, let the run loop turn once, then `cacheDisplay(in:to:)` into a bitmap. SwiftUI forms, toggles, pickers, sliders and buttons all draw. No window appears.
- **Evidence:** Experiment in this repo. Renders of a grouped SwiftUI form in light and dark looked like a real settings pane: correct fonts, grouped section backgrounds, control shapes, separators.
- **How verified:** `VERIFIED (test: OffscreenRendererTests)`. `drawsWindowBackedSwiftUIControls` fails if the controls come out blank. To look at the result: `scripts/render.sh build/renders`.
- **Verified on:** macOS 27.2, 2026-12-17.
- **Recheck when:** a macOS update, or SwiftUI controls start coming out blank.
- **Relied on by:** every T3 test.

## SwiftUI needs one run-loop turn before it can be captured

- **Rule:** `layoutSubtreeIfNeeded()` alone is not enough for an `NSHostingView`. The renderer runs the run loop for 0.05 seconds before capturing.
- **Evidence:** Chosen from general knowledge of SwiftUI, and the tests pass with it. The smallest wait that works was not measured, and capture without the wait was not tried.
- **How verified:** `UNVERIFIED (inferred)`. The wait may be longer than needed or not needed at all.
- **Recheck when:** render tests become slow enough to matter. Each render costs this wait.
- **Relied on by:** `OffscreenRenderer`.

## The window background must be drawn by hand

- **Rule:** `cacheDisplay` draws the view tree, not the window's own background. The renderer hosts the view in a backdrop view that fills with `windowBackgroundColor`.
- **Evidence:** Design choice made before testing. Not confirmed by trying it without the backdrop.
- **How verified:** `UNVERIFIED (inferred)` for the need. `VERIFIED (test: OffscreenRendererTests.followsTheRequestedAppearance)` that with the backdrop, the background is light in light mode and dark in dark mode.
- **Relied on by:** `OffscreenRenderer`.

## Appearance is set on the window

- **Rule:** Setting `window.appearance` to `.aqua` or `.darkAqua` switches the whole render, whatever the system appearance is.
- **How verified:** `VERIFIED (test: OffscreenRendererTests.followsTheRequestedAppearance)`.
- **Verified on:** macOS 27.2, 2026-12-17.
- **Relied on by:** T3 renders in both appearances.

## A window that says it has the key appearance draws active controls

- **Rule:** Before it draws a control, AppKit asks the control's window `hasKeyAppearance`. A window that is never shown answers no, so a switch that is on draws grey and a default button draws without the accent colour: the look of a window behind the one in use. A window subclass that answers yes gets the look of the front window. `hasKeyAppearance` is not in the SDK. The subclass replaces it by declaring an `@objc` method of that name.
- **Evidence:** Experiment here on 2026-12-19, comparing renders of the Spaces page (two switches that are on) and of onboarding (a default button). Overriding `isKeyWindow` and `isMainWindow` changed nothing. Posting the did-become-key and did-become-main notifications changed nothing. Setting SwiftUI's `appearsActive` environment value turned the default button blue and left the switches grey. `hasKeyAppearance` alone turned both. Four other names tried alone (`_hasKeyAppearance`, `_hasActiveAppearance`, `_hasActiveControls`, `_hasMainAppearance`) changed nothing.
- **How verified:** `VERIFIED (test: OffscreenRendererTests.drawsControlsAsInTheFrontWindow)`. It renders one switch that is on and fails if no pixel is strongly coloured. It also fails on a Mac whose accent colour is Graphite.
- **Verified on:** macOS 27.2, 2026-12-19.
- **Recheck when:** a macOS update. The method is private, so it can be renamed without notice. The test then fails.
- **Relied on by:** `OffscreenRenderer`, and so every render in the gallery. Test tooling only: the app never calls or replaces this method.

## A sidebar list does not draw offscreen as it does in a window

- **Rule:** A SwiftUI list in the sidebar style draws offscreen on a flat grey fill, not on the sidebar's material, and in a `NavigationSplitView` its selected row drew as a solid black bar with its label invisible. In a real window the same views draw the usual material and rounded highlight. A page of a grouped form renders faithfully.
- **Evidence:** The black bar was seen on 2026-12-17 in renders of the whole settings view, when it was a `NavigationSplitView`, against captures of the real window. The settings renders have drawn the page alone since then, so that picture can no longer be made with a script. The flat grey fill is in the render of the preview's picker, which is a sidebar-style list.
- **How verified:** `VERIFIED (command)` for the grey fill: `scripts/gallery.sh`, then look at `build/gallery/preview-picker.png`. `UNVERIFIED (inferred)` that the black bar still happens: it was seen once and is not reproduced by any current render.
- **Verified on:** macOS 27.2, 2026-12-19 for the fill, 2026-12-17 for the bar.
- **Recheck when:** any macOS update, or a change to `OffscreenRenderer`.
- **Relied on by:** anyone reviewing a render. Judge a sidebar from a capture of the real window: `scripts/gallery.sh --captures`.

## A material draws offscreen as a flat fill

- **Rule:** An `NSVisualEffectView` drawn through `cacheDisplay` comes out as one flat colour that follows the appearance: light grey in light, dark grey in dark. The rounded shape its mask image gives it is kept, and so is what is drawn on top of it. Nothing behind it shows through and nothing is blurred. So a render shows a panel's shape, size and type, and not how the material looks over real windows.
- **Evidence:** Renders of `SpaceNumberView` (HUD material, a mask image with corner radius 18) on 2026-12-20: a flat rounded square with the number on it, in both appearances.
- **How verified:** `VERIFIED (command)`: `scripts/render.sh build/renders`, then look at `space-number-light.png` and `space-number-dark.png`. `VERIFIED (test: SpaceNumberViewTests.drawsTheNumber)` that what is on top of the material is drawn.
- **Verified on:** macOS 27.2.1, 2026-12-20.
- **Recheck when:** a macOS update, or a change to `OffscreenRenderer`.
- **Relied on by:** anyone reviewing a render of a panel. A capture of the real window does not show the material either: see `live-testing.md` "A capture of one window shows a material with nothing behind it". Judge a material by eye, in the preview.

## Plain layers draw offscreen, and a glass view draws as a flat fill

- **Rule:** `cacheDisplay` draws the sublayers a layer-backed view was given by hand: image layers, text layers with their truncation, a rounded fill, opacity, all in the flipped coordinates of a flipped view, also inside a scroll view. An `NSGlassEffectView` comes out as one flat colour that follows the appearance, in its rounded shape, with its content view drawn on top.
- **Evidence:** Renders of the window switcher's tiles, which are layers and not views, on 2026-12-21: icons, titles cut short with dots, the dimmed icon of a minimised window, the highlight under the selected tile, three rows inside the scroll view.
- **How verified:** `VERIFIED (command)`: `scripts/render.sh build/renders`, then look at `switcher-rows-dark.png` and `switcher-many-light.png`. `TileGridViewTests` draws the same view and checks its sizes, and that a selection, a hover, a picture and a button symbol each change what is drawn.
- **Verified on:** macOS 27.2.1, 2026-12-21.
- **Recheck when:** a macOS update, or a change to `OffscreenRenderer`.
- **Relied on by:** the switcher's T3 renders. This answers open spike 3 in `docs/testing.md` for the switcher: layout, type and icons can be judged from a render, the glass cannot.

## A shadow cast by an empty layer does not show offscreen

- **Rule:** A layer with no contents and no background that has a `shadowPath` casts a shadow on screen. Drawn offscreen it casts none. The rounded corners of a layer that clips to its bounds do draw offscreen.
- **Evidence:** The switcher's tiles put such a layer behind each window's picture (`TileLayer`, as the fork's `TileView` does). In the render `switcher-pictures-light.png` no picture has a shadow, and each has its rounded corners.
- **How verified:** `VERIFIED (command)` for the render: `scripts/render.sh <dir>`, then the bottom edge of a picture in `switcher-pictures-light.png` enlarged. `UNVERIFIED (read in source)` that the shadow shows on screen: `AltTab: src/switcher/main-window/TileView.swift:284-287`, `src/kit/NativeLook.swift`.
- **Verified on:** macOS 27.2.1, 2026-12-21.
- **Recheck when:** the renderer changes.
- **Relied on by:** whoever judges the switcher's tiles from a render: the shadow under a picture is only seen on screen.

## Increase Contrast draws offscreen only where SwiftUI does the drawing

- **Rule:** While Increase Contrast is off in System Settings, a window given the appearance `accessibilityHighContrastAqua` or `accessibilityHighContrastDarkAqua` draws exactly as with the plain one: `NSAppearance(named:)` answers with an appearance whose name is `NSAppearanceNameAqua` or `NSAppearanceNameDarkAqua`. SwiftUI's environment value `_colorSchemeContrast`, set to `.increased`, changes what SwiftUI draws itself: separators and secondary text get stronger, and so does the fill of a button and of a slider's track. It reaches nothing drawn by AppKit or by hand-made layers, so not the switcher's panel, the Space number box or the snap preview. The public `colorSchemeContrast` can only be read.
- **Evidence:** Experiment here on 2026-12-21 with `SampleSettingsPane`. The renders with the two high contrast names were the same bytes as the plain light and dark ones. The render with the environment value differed, and looked as described. What the real setting adds beyond this (an outline around controls and boxes, materials without see-through) was not looked at.
- **How verified:** `VERIFIED (test: OffscreenRendererTests.aHighContrastAppearanceDrawsAsThePlainOne)` and `VERIFIED (test: OffscreenRendererTests.theContrastEnvironmentValueChangesWhatSwiftUIDraws)`. `UNVERIFIED (inferred)` for what the real setting adds.
- **Verified on:** macOS 27.2.1, 2026-12-21.
- **Recheck when:** a macOS update. The environment value is underscored, so it can go without notice. The second test then stops compiling.
- **Relied on by:** `GLAZIER_RENDER_CONTRAST=1 scripts/render.sh <dir>`, which draws the settings pages and onboarding this way. Test tooling only. How the app looks with the real setting on is judged by eye with the setting on.

## Text in a Mac app does not follow a text size setting

- **Rule:** SwiftUI on macOS draws text at one size whatever `dynamicTypeSize` its environment holds, and `NSFont.preferredFont(forTextStyle: .body)` is 13 points. The Text Size setting under System Settings > Accessibility > Display is kept per app, by bundle ID, and the saved list holds Apple's apps only.
- **Evidence:** Experiment here on 2026-12-21: a line of body text drawn at `.large` and at `.accessibility5` came out as the same bytes. The saved list on this Mac names 13 apps, each `com.apple.`, and a `global` entry.
- **How verified:** `VERIFIED (test: OffscreenRendererTests.textKeepsItsSizeAtALargerDynamicTypeSize)` for SwiftUI. `VERIFIED (command)` for the list: `defaults read com.apple.universalaccess FontSizeCategory`. `UNVERIFIED (inferred)` that an app of ours cannot join that list: no public way is known, and none was tried.
- **Verified on:** macOS 27.2.1, 2026-12-21.
- **Recheck when:** a macOS update, or the test fails: that would mean text has started to scale, and the pages need a look at the larger sizes.
- **Relied on by:** `docs/design.md` "How design is checked": there are no renders in larger text.

## Not yet known

- Whether the selected-row highlight of a sidebar list draws offscreen now that the window reports the key appearance.
- Bitmap scale. The renders came out at 2x on this Mac. What decides the scale for a window that is on no screen has not been checked. `OffscreenRenderer.writePng` refuses a picture at a lower scale, so a gallery made on such a display fails and does not come out at half its size.
