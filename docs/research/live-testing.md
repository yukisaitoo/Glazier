# Live testing without taking over the session

What a test can do to a real window on the real desktop without disturbing whoever is using the Mac. These are the facts tier T4 in `docs/testing.md` rests on.

The tools: `GlazierFixture` opens one plain window in a separate process. The test copy of the app (`scripts/build.sh --test`) started with `--probe` runs one check and writes its result as JSON. `scripts/probe-window-move.sh` ties them together.

## Moving and resizing a window through Accessibility does not bring it forward

- **Rule:** Setting another process's window size and position through Accessibility changes its frame and nothing else. The app in front stays in front, and the window keeps its place in the stack of windows.
- **Evidence:** Experiment. The fixture window was moved by (60, 40) and grown by (80, 50). The frame read back through Accessibility and the frame reported by the window server both matched the request exactly. The frontmost app was the same before and 0.5 seconds after. The window's index in the on-screen list was unchanged, both when it started at the back (index 1 of 2) and when it started at the front (index 0 of 2).
- **How verified:** `VERIFIED (command)`: `scripts/probe-window-move.sh` and `scripts/probe-window-move.sh --front`. Compare `frontmostBefore` with `frontmostAfter`, `stackIndexBefore` with `stackIndexAfter`, and `frameRequested` with the two `frameAfter` values.
- **Verified on:** macOS 27.2, 2026-12-17.
- **Recheck when:** a macOS update.
- **Relied on by:** every T4 snapping test. `Snapping` itself: a snap must not change focus.
- **Seen again:** 2026-12-21, macOS 27.2.1, `scripts/probe-snap.sh`, with the writes made off the main thread through `Desktop.act(on:)`: the front app and the window's index were the same before and after six writes of the frame.
- **Limits of the evidence:** One fixture window from an app with no Dock icon, on a Space with only one other normal window, on one display. Not tried: a regular app with a Dock icon, a minimised or hidden window, a window on another Space or another display, a full-screen window.

## A window opened at the back by a background process stays out of the way

- **Rule:** A process with the accessory activation policy that opens a window with `orderBack` never becomes the front app, and its window appears behind the other windows on the Space. `orderFrontRegardless` puts the window in front, still without making the app active.
- **Evidence:** Same experiment. The frontmost app did not change in either run. Stack index was 1 of 2 with `orderBack` and 0 of 2 with `--front`.
- **How verified:** `VERIFIED (command)`: as above.
- **Verified on:** macOS 27.2, 2026-12-17.
- **Relied on by:** `GlazierFixture`, which defaults to the back, and `Permissions` (`OnboardingWindow.showWithoutFocus`).
- **Limits of the evidence:** "Behind" was behind a single window. If the desktop is showing, the fixture window is visible on it.

## Starting the app with `open -g` does not bring it forward

- **Rule:** `open -n -g -W <app> --args ...` starts a new copy in the background and waits for it to quit. The probe recorded the front app after it had started, and it was the app the owner was using, not Glazier.
- **How verified:** `VERIFIED (command)`: `scripts/probe-window-move.sh`, field `frontmostBefore`.
- **Verified on:** macOS 27.2, 2026-12-17.
- **Relied on by:** every script that starts the test copy.

## The window list is readable without Screen Recording

- **Rule:** `CGWindowListCopyWindowInfo` returns each window's owner process, layer and bounds without the Screen Recording grant. That was enough to find the fixture window and read its frame and stack position.
- **How verified:** `VERIFIED (command)`: the probe run above reported `"screenRecording" : false` and still filled in `frameAfterWindowServer` and both stack indexes.
- **Verified on:** macOS 27.2, 2026-12-17.
- **Relied on by:** T4 checks that only need geometry. They work on a build that has Accessibility alone.

## Capturing a window by ID needs Screen Recording

- **Rule:** Without the grant, `SCShareableContent` fails with error -3801, "The user declined TCCs for application, window, display capture".
- **How verified:** `VERIFIED (command)`: `scripts/probe-window-move.sh` run before the grant existed, field `errors`.
- **Verified on:** macOS 27.2, 2026-12-17.
- **Relied on by:** `Switcher` thumbnails, and any T4 test that checks a picture of a window.

## A window can be captured while it is behind other windows

- **Rule:** `SCScreenshotManager.captureImage` with a filter for one window (`SCContentFilter(desktopIndependentWindow:)`) returns that whole window, title bar included, even when another window covers it. Nothing is brought forward to do it.
- **Evidence:** Experiment. The fixture window sat at the back (index 1 of 2) behind a browser window. The capture came back at 800 by 604 pixels for a 400 by 302 point window, showing the full window with nothing of the browser in it. The front app and the stack index were unchanged afterwards.
- **How verified:** `VERIFIED (command)`: `scripts/probe-window-move.sh`, field `capture`, and the PNG written beside the JSON.
- **Verified on:** macOS 27.2, 2026-12-17.
- **Recheck when:** a macOS update.
- **Relied on by:** T4 tests that check what a window looks like. `Switcher` thumbnails.
- **Limits of the evidence:** One window, on the current Space, on one display. Not tried: a window on another Space, a minimised window, a full-screen window. How long a capture takes was not measured.

## A capture's pixels are in the display's colour space

- **Rule:** The image from a window capture is tagged with the colour space of the display the window is on: "Display P3" on the built-in screen, the display's own profile on a virtual one. The pixel numbers are in that space. The fixture draws sRGB (0.10, 0.60, 0.50), and the capture on the built-in screen holds (0.34, 0.65, 0.58).
- **Evidence:** The colour space name was read from each PNG. The same sRGB colour written in Display P3 has a much higher red value, which is the direction and rough size of the difference seen. The exact expected numbers were not worked out.
- **How verified:** `VERIFIED (command)` for the tags and the numbers: `scripts/probe-window-move.sh`, fields `centreRed`, `centreGreen`, `centreBlue`, and the colour profile of the PNG. `UNVERIFIED (inferred)` that the colour space fully explains the difference. The probe's own conversion to sRGB did not change the numbers, and why is not known.
- **Verified on:** macOS 27.2, 2026-12-17.
- **Relied on by:** any test that reads a capture. Do not compare a captured colour against a drawn colour. Compare shapes, sizes, or one capture against another from the same display.

## The Screen Recording grant arrived some minutes after it was asked for

- **Rule:** None yet. This is an observation. `scripts/probe-permissions.sh --request` asked for both grants and the app then quit. Accessibility was granted within a minute. Screen Recording was still missing nine minutes later and present a few minutes after that. Whether its prompt showed at once and waited, or only showed later, was not observed.
- **How verified:** `UNVERIFIED (inferred)`. One run.
- **Relied on by:** nothing. Open: whether an app must stay running for the Screen Recording prompt to show.

## Full screen takes over the display and the focus

- **Rule:** When a background process puts its window into native full screen, macOS creates a full-screen Space (type 4) on that window's display, makes it the current Space, and makes the process the front app. Killing the process undoes all three: the Space is removed, the previous Space is current again, and the previous app is in front.
- **Evidence:** Found by accident. The fixture window was meant to be on a virtual display and was on the real one. The owner's screen switched to the fixture for about five seconds.
- **How verified:** `VERIFIED (command)`: `scripts/probe-virtual-display.sh --full-screen` at a time when the window was on the main display. `full-screen.json` showed a fourth Space of type 4 as current and the fixture in front. `after.json` showed the original three Spaces, the original current Space and the original front app.
- **Verified on:** macOS 27.2, 2026-12-17.
- **Recheck when:** a macOS update.
- **Relied on by:** Test design. Full screen on a real display is a T5 action. Nothing may send the fixture the full-screen signal unless its window is confirmed to be on a virtual display, which `scripts/probe-virtual-display.sh` now checks.

## A window at the back is drawn as a background window

- **Rule:** A window ordered to the back by an app that is not active is drawn as any window behind the one in use: a switch that is on is grey, a default button has no accent colour, the title is dim and the close buttons are grey. So a capture of it shows the window's shape, sidebar and layout truthfully, and its control colours as the user rarely sees them. The offscreen renderer shows the front-window look instead: see `offscreen-rendering.md` "A window that says it has the key appearance draws active controls".
- **Evidence:** The captures of the settings window on 2026-12-19: on the Window Snapping sketch, four switches that are on are grey in the capture and blue in the offscreen render of the same page.
- **How verified:** `VERIFIED (command)`: `scripts/gallery.sh --captures`, then compare `build/gallery/window-windowSnapping-light.png` with `build/gallery/snapping-on-light.png`.
- **Verified on:** macOS 27.2, 2026-12-19.
- **Recheck when:** a macOS update.
- **Relied on by:** anyone reading a capture from `SettingsWindowProbe`. Judge colours from the gallery's renders or from the preview.

## A capture right after a change of page can show the old sidebar row in bold

- **Rule:** When the settings window's page is changed from code while the window is at the back, a capture 0.7 seconds later shows the new row highlighted and the row chosen before still in bold. A change of the window's appearance makes the whole window draw again, and a capture after that is right.
- **Evidence:** `window-windowSnapping-light.png` on 2026-12-19 showed "General" in bold with "Window Snapping" highlighted. The dark capture of the same page, taken after the appearance changed, showed "Window Snapping" in bold. After the probe was made to change the appearance once per page before capturing, every capture was right.
- **How verified:** `VERIFIED (command)` for the captures: `scripts/gallery.sh --captures` before and after that change to `SettingsWindowProbe`. `UNVERIFIED (inferred)` for the cause. Not known: whether a window the user can see does the same when "About Glazier" in the menu changes the page. A window that is covered may simply not be drawn again until something forces it.
- **Verified on:** macOS 27.2, 2026-12-19.
- **Relied on by:** `SettingsWindowProbe.captureEveryPage`.

## A capture of one window shows a material with nothing behind it

- **Rule:** A capture made with `SCContentFilter(desktopIndependentWindow:)` holds that window alone. A window whose background is a material (`NSVisualEffectView`) comes back as a flat fill in the material's tint, with no trace of the windows behind it. A window with alpha 1 at status-bar level is captured like any other.
- **Evidence:** The Space number box captured over a browser window: a flat dark grey rounded square with a white number, 280 by 280 pixels for 140 by 140 points, the same picture as the offscreen render in dark.
- **How verified:** `VERIFIED (command)`: `scripts/probe-space-number.sh`, then look at the capture it names.
- **Verified on:** macOS 27.2.1, 2026-12-20, system appearance dark.
- **Recheck when:** a macOS update.
- **Relied on by:** `SpaceNumberProbe`. How a material looks over real windows can only be judged by eye.

## A piece of the screen can be captured as it looks, with every window in it

- **Rule:** `SCScreenshotManager.captureImage` with a filter for a display (`SCContentFilter(display:excludingWindows:)`) and a `sourceRect` returns that piece of the screen as composited: a material shows blurred over whatever is behind it. The rect is in points from the display's top left. A capture takes about 20 ms once the shareable content has been fetched.
- **Evidence:** The Space number box captured this way shows the blurred, tinted backdrop that neither the offscreen render nor the capture of its window shows. Forty captures in a row came back 19 to 25 ms apart.
- **How verified:** `VERIFIED (command)`: `scripts/probe-space-number.sh`, the picture ending in `-on-screen.png` beside its result. The 20 ms figure came from a burst added to the probe for one run and is not repeated by any script.
- **Verified on:** macOS 27.2.1, 2026-12-20.
- **Recheck when:** a macOS update.
- **Relied on by:** `SpaceNumberProbe`. The picture holds whatever the owner has on screen around the box, so it stays in `build/`.

## The window server needs a moment to list a new window

- **Rule:** A window that has just been ordered in can be missing from ScreenCaptureKit's list of windows for a moment. A probe that captures its own new window waits or asks again until it is listed, and keeps a window that goes by itself on screen meanwhile.
- **Evidence:** `SpaceNumberProbe` waits 700 ms before its capture. `SettingsWindowProbe` asks every 120 ms, and in one run on 2026-12-23 it had its window listed and captured twice within 0.63 seconds. The time itself has not been measured.
- **How verified:** `UNVERIFIED (inferred)` that the list is what is late. To settle it, ask for `SCShareableContent` every 50 ms from the moment a window is ordered in.
- **Verified on:** not yet.
- **Recheck when:** a macOS update, or a probe that says ScreenCaptureKit does not list its window.
- **Relied on by:** `SpaceNumberProbe`, `SettingsWindowProbe`.

## Not yet known

- What a capture costs in time, and whether it works for a window on another Space.
- Whether any of this holds on a virtual display. See `virtual-display.md`.

## A probe becomes the active app by opening its own bundle again

- **Rule:** A process with the accessory activation policy that was started with `open -n` from a shell is not the active app after `NSApp.activate()` and `makeKeyAndOrderFront`: its window is in front and is drawn as a background window, and the app the shell runs in stays the front app. `NSRunningApplication.current.activate(options: [])` does not change that, and neither does switching to the regular policy and asking again. Running `/usr/bin/open` on the process's own bundle path does: within about a second the process is the active app and its window is key, still with the accessory policy. When Mission Control is then closed through `open -g -a "Mission Control"`, the app that was in front before becomes the front app again about 300 ms before the window manager's shield goes, so such a probe sees Mission Control open with its window key and close with it at the back.
- **Evidence:** Three runs of the settings focus probe on 2026-12-22, started from a shell inside Terminal. One tried the four ways in turn and wrote down `NSApp.isActive` and `isKeyWindow` after each: false after the first three, true after the fourth. The two that followed used only the fourth and report `becameActiveBy: opening the bundle again`. Both show `frontmost=com.apple.Terminal` and `active=false` in their timeline about 300 ms before `window manager gesture none`.
- **How verified:** `VERIFIED (command)` for the way that works: `scripts/probe-settings-focus.sh 3`, fields `isActiveAtStart`, `isKeyAtStart` and `becameActiveBy`. The three ways that do not work were tried once, in code that was not kept.
- **Verified on:** macOS 27.2.1, 2026-12-22.
- **Recheck when:** a macOS update, or the probe reports `becameActiveBy: nothing`.
- **Relied on by:** `AppShell` (`SettingsFocusProbe`).
