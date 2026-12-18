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

## Controls draw as they do in an inactive window

- **Rule:** The offscreen window is never key, so controls draw in their inactive state. A toggle that is on comes out grey instead of the accent colour. A slider's filled part is grey. Layout, text and shapes are unaffected.
- **Evidence:** Seen in the sample renders on 2026-12-17: the first toggle was bound to `true` and drew grey with its knob on the right.
- **How verified:** `VERIFIED (command)`: `scripts/render.sh build/renders`, then look at `sample-settings-pane-light.png`.
- **Verified on:** macOS 27.2, 2026-12-17.
- **Relied on by:** anyone reviewing a render. Accent colour and "is this toggle on" cannot be judged from one. Not yet tried: whether the active look can be forced.

## A sidebar's selection does not draw offscreen

- **Rule:** In an offscreen render of a `NavigationSplitView`, the selected sidebar row draws as a solid black bar with its label invisible, and in the dark appearance the other sidebar labels draw too dark to read. In a real window the same view draws the usual rounded highlight. The detail side renders faithfully.
- **Evidence:** Seen on 2026-12-17 in `settings-*-light.png` and `settings-*-dark.png` from `scripts/render.sh`, against captures of the real window from `scripts/probe-settings-window.sh`.
- **How verified:** `VERIFIED (command)`: `scripts/render.sh build/renders` and look at `settings-general-light.png`, then `scripts/probe-settings-window.sh general` and look at the capture it names.
- **Verified on:** macOS 27.2, 2026-12-17.
- **Recheck when:** any macOS update, or a change to `OffscreenRenderer`.
- **Relied on by:** anyone reviewing a settings render. Judge the sidebar from the live capture, not from the render.

## Not yet known

- Whether materials (blur, glass) draw offscreen. The switcher panel and the snap preview use them. `cacheDisplay` reads the view's own drawing, and a material is composited by the window server from what is behind the window, so expect a flat fill at best. To test in Phase 2 with the space number box, the first real panel.
- Larger text sizes and Increase Contrast. Not tried yet.
- Bitmap scale. The renders came out at 2x on this Mac. What decides the scale for a window that is on no screen has not been checked.
