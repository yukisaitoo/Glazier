# Virtual display

A display with no hardware behind it, made with private CoreGraphics classes. The hope: put test windows and test Spaces there, so live tests never touch the real screen.

**Where this stands (2026-12-17): not yet usable for polite tests.** It can be created and it gets its own Spaces, but attaching it changes the built-in screen's resolution on this Mac, and no test window has been placed on it yet.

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

## A window aimed at the new display can land on the main one

- **Rule:** A window created with global coordinates inside the new screen's frame (the screen reported x from -1280 to 0, and the window asked for x = -1040) came up on the main display at x = 80, with the right y. Both runs. The screen's frame was the same when first seen and one second later, so this is not the arrangement still settling.
- **How verified:** `VERIFIED (command)` for the observation, two runs of `scripts/probe-virtual-display.sh` with a fixture that created its window without naming a screen. `UNVERIFIED` for the cause, which is not known.
- **Relied on by:** `GlazierFixture` now passes the screen to the window initialiser, falls back to `setFrameOrigin`, and prints which worked. **That fix has not been run with a virtual display yet.** The script stops if the window is not on the virtual display.

## Not yet known

- Whether the fixed placement works.
- Whether Accessibility can move a window on the virtual display, and whether it can be captured there.
- Whether a full-screen window there gets a second Space on that display only.
- Whether a Space switch can be aimed at the virtual display. InstantSpaceSwitcher switches the display under the pointer (`ISS: ISS.c:162-196`), so it may need the pointer moved there, which would make it a hands-off test anyway.
