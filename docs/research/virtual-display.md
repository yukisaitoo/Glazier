# Virtual display

A display with no hardware behind it, made with private CoreGraphics classes. The hope: put test windows and test Spaces there, so live tests never touch the real screen.

**Where this stands (2026-12-17): it works as a place for windows, but it is not polite and not yet safe.** A test window can be put there, moved and captured. But attaching the display changes the built-in screen's resolution on this Mac, a full-screen window there takes keyboard focus, and killing the fixture while it is in full screen there left a stray Space on the real display.

The tools: `GlazierFixture --virtual-display` creates one. `scripts/probe-virtual-display.sh` snapshots the desktop before, during and after. Declarations are in `Sources/VirtualDisplayAPI`.

All entries: **Verified on:** macOS 27.2, 2026-12-17, a MacBook with only its built-in display. **Recheck when:** a macOS update.

## The private classes exist and need no permission

- **Rule:** `CGVirtualDisplayDescriptor`, `CGVirtualDisplayMode`, `CGVirtualDisplaySettings` and `CGVirtualDisplay` are in CoreGraphics. A plain command-line process with no Accessibility or Screen Recording grant and no entitlement can create a display with them. The mode initialiser takes `unsigned int` width and height and a `double` refresh rate.
- **Evidence:** Property and method lists read from the Objective-C runtime. `GlazierFixture` compiles against the header and creates a 1280 by 800 display.
- **How verified:** `VERIFIED (command)`: `scripts/probe-virtual-display.sh`. `during.json` lists a second display.
- **Relied on by:** `GlazierFixture`.

## The display goes away when its process exits

- **Rule:** The display exists only while the `CGVirtualDisplay` object does. Killing the process with a terminate signal removed it: the next snapshot showed one display.
- **How verified:** `VERIFIED (command)`: `scripts/probe-virtual-display.sh`, `after.json`.
- **Relied on by:** Cleanup. Nothing has to remove the display by hand, even if a test crashes. Not tried: a kill signal that cannot be caught, though the reasoning is the same.

## It is added to the left of the main display, and the main display stays main

- **Rule:** Both runs put the new display at x = -1280, to the left of the built-in one. The built-in display stayed the main display. The front app did not change.
- **How verified:** `VERIFIED (command)`: `during.json`, fields `displays` and `frontmost`.
- **Relied on by:** Nothing yet. The pointer can cross the left edge of the real screen onto it.

## It gets its own Space list

- **Rule:** With "Displays have separate Spaces" on, `CGSCopyManagedDisplaySpaces` reports the new display under its own identifier with one ordinary Space. The built-in display's Space list and current Space are untouched.
- **How verified:** `VERIFIED (command)`: `during.json`, field `displaySpaces`. Two entries, the second with one Space of type 0.
- **Relied on by:** The plan to test Space switching there.

## Its identifier is stable across runs, its numbers are not

- **Rule:** The display identifier string (a UUID, `41EE489C…`) was the same in both runs. The display ID was 4, then 5. Its Space ID was 70, then 73. The fixture sets the same vendor, product and serial numbers every time, which is the likely reason the identifier is stable.
- **How verified:** `VERIFIED (command)` for the observation, two runs. `UNVERIFIED (inferred)` for the reason.
- **Relied on by:** Tests must find the display by the ID the fixture prints, never a fixed number.

## Attaching it changes the built-in display's resolution

- **Rule:** On this Mac the built-in display went from 1680 by 1050 to 1440 by 900 the moment the virtual display was attached, and back when it was removed. Both runs. While attached, 47 windows had different frames and 27 new ones existed. After removal, in the second run every window was back where it had been. In the first run one Terminal window was not, which may have been the owner using it.
- **Evidence:** `during.json` and `after.json`, fields `displays` and `differences`.
- **How verified:** `VERIFIED (command)` for the change: `scripts/probe-virtual-display.sh`. `UNVERIFIED (inferred)` for the cause: 1440 by 900 is this panel's default and 1680 by 1050 is a setting the owner chose. macOS keeps resolution per set of connected displays, so a set it has never seen starts at the default.
- **Relied on by:** The verdict above. A whole-screen resolution change is the opposite of polite.
- **Possible way out, not tried:** with the display attached, set the built-in display back to the owner's resolution and save it permanently. If the cause is right, macOS would remember it for this pair of displays, because the identifier is stable. That writes a display preference, so it needs the owner's say-so.

## A window must be created for the screen, not just at coordinates on it

- **Rule:** A window created with global coordinates inside the new screen's frame came up on the main display instead (asked for x = -1040, got x = 80, right y). Passing the screen to the initialiser, `NSWindow(contentRect:styleMask:backing:defer:screen:)` with a rect relative to that screen, put it on the virtual display at x = -1040.
- **Evidence:** Two runs without the screen argument landed on the main display. One run with it landed on the virtual display: the fixture printed `note placed by the initialiser` and reported the same display ID for the window and the virtual display. The screen's frame was identical when first seen and a second later, so the first failure was not the arrangement still settling. Why global coordinates fail is not known.
- **How verified:** `VERIFIED (command)`: `scripts/probe-virtual-display.sh`, first lines of output.
- **Relied on by:** `GlazierFixture`. The script stops if the two display IDs differ.

## Accessibility moves a window on the virtual display exactly as on a real one

- **Rule:** The fixture window on the virtual display was moved and resized through Accessibility. The frames read back through Accessibility and from the window server matched the request (x went from -1040 to -980). The front app on the real screen did not change.
- **How verified:** `VERIFIED (command)`: `scripts/probe-virtual-display.sh`, `move.json`. One run.
- **Relied on by:** T4 snapping tests, if the display becomes usable.

## A window on the virtual display can be captured, at that display's scale

- **Rule:** Capture by window ID works there. The virtual display is created at one pixel per point, so a 400 by 302 point window is 400 by 302 pixels. The image is tagged with the virtual display's own colour space.
- **Evidence:** The capture showed the whole fixture window. The probe at the time asked for twice the point size, so the window filled the top-left quarter of the image and the rest was empty. The probe now sizes the image with `SCContentFilter.pointPixelScale`.
- **How verified:** `VERIFIED (command)` for capture working: `move.json.png` looked at. `UNVERIFIED` for the corrected sizing on a virtual display: it was checked on the real screen only, where the scale is 2.
- **Relied on by:** T4 tests that look at a window, if the display becomes usable.

## A full-screen window there gets a Space on that display only, but takes focus

- **Rule:** Putting the fixture window into full screen on the virtual display added a full-screen Space (type 4) to the virtual display's list and made it current there. The real display's Space list and current Space did not change. But the fixture became the front app, so the keyboard was pointing at a window nobody could see until the fixture exited.
- **How verified:** `VERIFIED (command)`: `scripts/probe-virtual-display.sh --full-screen`, `full-screen.json`, fields `displaySpaces` and `frontmost`. One run.
- **Relied on by:** The plan to test Space switching there. Two Spaces on a display nobody looks at is what that needs. Taking focus makes it a hands-off step all the same.

## Killing a full-screen fixture on a virtual display leaves its Space behind

- **Rule:** The fixture was killed while its window was in full screen on the virtual display. The display vanished with it, and the full-screen Space moved to the real display's list and stayed there, with no window in it. On a real display the same kill removed the Space cleanly (see `live-testing.md`), so it is the display disappearing at the same moment that strands it.
- **Evidence:** `after.json` and a further snapshot some seconds later both listed a fourth Space of type 4 on the built-in display, with the ID the virtual display's full-screen Space had.
- **How verified:** `VERIFIED (command)` for the stray Space: `scripts/probe-virtual-display.sh --full-screen` as the script was on that run. `UNVERIFIED (inferred)` for the cause.
- **Relied on by:** `GlazierFixture` now leaves full screen before exiting on a terminate or interrupt signal, and the script waits for it. **That has not been run on a virtual display.** A kill signal that cannot be caught would still strand the Space.
- **How to clear a stray Space:** open Mission Control, move the pointer over the Space's thumbnail and click the exit-full-screen button at its top-left corner. The Space is removed from the live list and from the saved `com.apple.spaces` preferences. `VERIFIED (command)`: the owner did this on 2026-12-17, and afterwards the desktop snapshot probe listed three Spaces and `defaults export com.apple.spaces - | grep -c GlazierFixture` printed 0.
- **What does not clear it:** restarting the Dock (`killall Dock`). The Space is saved in `com.apple.spaces`, under the main monitor's `Spaces`, as a tile with `appName = GlazierFixture`, `TileType = Unknown` and no window, so the Dock reads it back in when it starts. `VERIFIED (command)`: `killall Dock`, then the desktop snapshot probe still listed it.

## Not yet known

- Whether leaving full screen before exit avoids the stray Space.
- Whether the resolution change can be avoided. See the possible way out above.
- Whether a Space switch can be aimed at the virtual display. InstantSpaceSwitcher switches the display under the pointer (`ISS: ISS.c:162-196`), so it may need the pointer moved there.
- What happens to the pointer and to window focus if the owner moves the pointer onto the invisible display.
