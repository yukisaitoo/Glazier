# Spaces

How macOS Spaces are read and switched. All entries: **Verified on:** not yet. **Recheck when:** any macOS update.

## An instant switch is a faked trackpad swipe sent to the Dock

- **Rule:** There is no call that switches Space. The switch is made by posting a three-phase swipe (began, changed, ended) as DockControl events (type 30), each with a companion Gesture event (type 29), to the session event tap. Progress is set to the smallest value the Dock accepts (0.000016) and fling velocity to 9999, so the Dock commits the switch with nothing left to animate.
- **Evidence:** `ISS: Sources/ISS/ISS.c:425-475`. Field values were copied from traces of another tool (`ISS.c:433`).
- **How verified:** `VERIFIED (command)` that the method works as carried over: on 2026-12-17, with InstantSpaceSwitcher quit, the owner pressed Control Command Left and Right in the dev build and reported that Spaces switched instantly. The log shows fifteen `nextSpace` and `previousSpace` dispatches in five seconds and the app kept running. The individual values (the progress, the velocity, three phases) are `UNVERIFIED (read in source)`: nothing here varied them. To repeat: quit InstantSpaceSwitcher, turn `spaces.enabled` on, start the dev build, press the shortcuts.
- **Verified on:** macOS 27.2.1, 2026-12-17.
- **Relied on by:** `SpaceSwitchCore`, `SpaceSwitching`.

## Each faked event needs a raw HID block appended to its bytes

- **Rule:** The Dock ignores the swipe unless the serialized event carries an IOHID data block under field ID 4205. The code only accepts serialized event format version 2 and checks struct sizes exactly.
- **Evidence:** `ISS: Sources/ISS/event_serialize.c:46-57, 113-146`.
- **How verified:** `UNVERIFIED (read in source)` that the Dock needs the block. `VERIFIED (command)` that a serialized event on this Mac starts with format version 2: `scripts/doctor.sh`, check `serialized event format is the known one`.
- **Verified on:** macOS 27.2.1, 2026-12-17, format version only.
- **Recheck when:** any macOS update. This is the most fragile piece in the app. A format change breaks it silently, so run `scripts/doctor.sh` after an update.
- **Relied on by:** `SpaceSwitchCore` (`event_serialize.c`, and `ssc_event_format_is_known` for the check).

## A switch is only finished when the active-space notification arrives

- **Rule:** After posting the swipe, the switch counts as done only when `NSWorkspace.activeSpaceDidChangeNotification` fires. Until then a new switch request is refused, for up to 1 second.
- **Evidence:** `ISS: ISS.c:39-47, 484-493`.
- **How verified:** `UNVERIFIED (read in source)`.
- **Relied on by:** `SpaceSwitching`. Hazard: any Space change clears the pending switch, including one caused by the switcher focusing a window on another Space (`ISS.c:707-718`). The shared model must tell these apart.

## A window that shows on every Space can break the instant switch

- **Rule:** When a window that appears on all Spaces "belongs" to the target Space (FaceTime does this), the switch must use progress 0.25 instead of the minimum.
- **Evidence:** `ISS: ISS.c:271-280, 339-380`.
- **How verified:** `UNVERIFIED (read in source)`.
- **Relied on by:** `SpaceSwitching`.

## Swipe direction follows the natural scrolling setting

- **Rule:** The sign of the faked swipe depends on the user's natural scrolling setting, which can change while the app runs.
- **Evidence:** `ISS: ISS.c:385-411`.
- **How verified:** `UNVERIFIED (read in source)`.
- **Relied on by:** `SpaceSwitching`.

## The Space list is only correct when displays have separate Spaces

- **Rule:** `CGSCopyManagedDisplaySpaces` returns a correct per-display list only when "Displays have separate Spaces" is on in System Settings.
- **Evidence:** `AltTab: src/macos/api-wrappers/SkyLight.framework.swift:40-42`.
- **How verified:** `UNVERIFIED (read in source)`. The setting is on for this Mac (`defaults read com.apple.spaces spans-displays` prints 0).
- **Relied on by:** `DesktopModel`, `SpaceSwitching`.

## The Space list is an array of per-display dictionaries

- **Rule:** `CGSCopyManagedDisplaySpaces` returns one dictionary per display. `"Display Identifier"` is a UUID string. `"Spaces"` is an array of Space dictionaries. `"Current Space"` is one Space dictionary. In a Space dictionary, `"ManagedSpaceID"` is its number and `"type"` is 0 for an ordinary desktop and 4 for a full-screen Space. A full-screen Space appears in the list of the display its window is on, after the ordinary ones.
- **Evidence:** Read through `DesktopSnapshotProbe`. This Mac reported three type 0 Spaces for the built-in display, and a fourth of type 4 while a window was in full screen.
- **How verified:** `VERIFIED (command)`: `open -n -g -W "build/Glazier Dev.app" --args --probe desktop-snapshot --out <file>`, field `displaySpaces`. Compare with the number of desktops shown in Mission Control.
- **Verified on:** macOS 27.2, 2026-12-17.
- **Recheck when:** any macOS update.
- **Relied on by:** `DesktopSnapshotProbe` now. `DesktopModel` and `SpaceSwitching` later. Other keys in these dictionaries have not been looked at.

## Fronting a window on another Space makes macOS run its own animated switch

- **Rule:** `_SLPSSetFrontProcessWithOptions` on a window in another Space makes macOS slide to that Space. Afterwards the Space that was left can show the wrong front app, which `SLSSpaceSetFrontPSN` repairs.
- **Evidence:** `AltTab: src/window-model/Window.swift:343-398, 494-499`.
- **How verified:** `UNVERIFIED (read in source)`.
- **Relied on by:** `Switcher`. Phase 6 replaces the slide with an instant switch followed by the focus.

## Window create and destroy events during a Space transition are noise

- **Rule:** While a Space transition is in progress, the window server reports creates and destroys that are not real. The reducer ignores them. Its timing assumes the animated switch.
- **Evidence:** `AltTab: src/window-model/WindowEventReducer.swift:41-46`.
- **How verified:** `UNVERIFIED (read in source)`.
- **Relied on by:** `DesktopModel`. Open question for Phase 3: an instant switch makes the transition far shorter. `UNVERIFIED (inferred)` that the timing then needs retuning.

## Mission Control cannot be detected from the Dock on macOS 27

- **Rule:** On macOS 27 the Dock's `AXExpose*` notifications no longer fire, and the Dock no longer puts windows at layers 18 and 20 while Mission Control or App Exposé is up. Both older ways of telling report "nothing is up", with no error.
- **Evidence:** `AltTab: src/macos/MissionControl.swift:5-20`, measured there on macOS 27.0 (26A428) on 2026-09-16. ISS counts Dock windows at layers 18 and 20 (`ISS: OverlayDetectionTests.swift:5-7`, data from macOS 26.2). Seen here on 2026-12-20: with the number box asking the core's Dock-layer check, the owner switched Space inside Mission Control and the box was shown. `scripts/doctor.sh` lists no Dock window at those layers with nothing up, which says nothing about Mission Control itself.
- **How verified:** `UNVERIFIED (read in source)` for the Dock's windows during Mission Control: nobody has listed them here with it open. The owner's report fits and does not prove it.
- **Verified on:** not yet.
- **Recheck when:** any macOS update.
- **Relied on by:** `SpaceSwitching` no longer asks the core for Mission Control. **Open:** the core still uses the Dock-layer count to tell App Exposé at the start of a trackpad swipe (`ssc_is_expose_detected_in_window_list`), so on macOS 27 it never sees App Exposé and a swipe made there is turned into an instant switch like any other. Phase 3 gives the core the answer from `DesktopModel`.

## Mission Control and App Exposé are read from the window manager's overlay windows

- **Rule:** For as long as one of its gestures is up, the `WindowManager` process has overlay windows on screen: a shield at level 19 that covers each screen during Mission Control and App Exposé, a bar of Spaces at level 14 during Mission Control only, and an overlay at level 18 during Show Desktop. Owner name, level and bounds can be read from `CGWindowListCopyWindowInfo` without Screen Recording. Window names cannot. A shield only counts when it is at least as large as a screen: with Stage Manager, some Macs list a 66 by 82 surface at level 19 while nothing is up. With Stage Manager on there is no Show Desktop overlay at all.
- **Evidence:** `AltTab: src/macos/MissionControlOverlay.swift`, `MissionControlOverlaySpecs.md`, measured there on macOS 27.0 (26A428) on 2026-09-17 and 2026-09-26. The read costs a median of about 0.25 ms there, and 0.16 ms here (see `main-thread.md`).
- **How verified:** `VERIFIED (test: MissionControlOverlayTests)` for the rule as code, on made-up surfaces. `UNVERIFIED (read in source)` that macOS 27.2.1 draws those overlays at those levels. `scripts/doctor.sh`, check `window manager gesture`, shows the resting state here: no gesture, and the window manager's own windows at two desktop levels only.
- **Verified on:** macOS 27.2.1, 2026-12-20, the resting state only.
- **Recheck when:** any macOS update. If the number box shows after a switch made inside Mission Control, this is the first thing to check: run `scripts/doctor.sh` while Mission Control is open and read the levels.
- **Relied on by:** `DesktopModel` (`MissionControlOverlay`, `MissionControl`), and through it the Space number box.

## A switch lands before the Dock's slide is over

- **Rule:** With the quick slide, `NSWorkspace.activeSpaceDidChangeNotification` arrives while the new Space is still sliding in. macOS announces neither the start nor the end of the slide. `CGSManagedDisplayIsAnimating(connection, displayUUID)` answers whether a display is in a Space transition, so the end is found by asking again and again. The call takes about 30 microseconds.
- **Evidence:** The owner, 2026-12-20: with the slide on, the number's half second seemed to start at the switch and not when the Space had come to rest. InstantSpaceSwitcher starts its timer at the same moment (`ISS: Sources/InstantSpaceSwitcher/UI/OSDWindow.swift:108`, `Core/AppDelegate.swift:35-39`). The call is declared as yabai declares it. Timed here: 1000 calls in 32 ms, answering false with no switch under way.
- **How verified:** `VERIFIED (command)` that the call exists and answers false at rest: `scripts/doctor.sh`, check `space transition call`. `UNVERIFIED (inferred)` for everything else: that it answers true during the Dock's sped-up slide, and that the notification comes before the slide ends. The app logs `slide over ... after the switch landed, animation seen: ...` for each number shown with the slide on. A wait of about 100 ms with no animation seen means the call does not see the slide.
- **Verified on:** macOS 27.2.1, 2026-12-20, existence and the resting answer only.
- **Recheck when:** any macOS update, or the number fades too early after a slide.
- **Relied on by:** `SpaceSwitching` (`SlideEndPolicy`, `SpaceNumberPanel.watchSlide`). If the call is missing or never answers true, the number's time starts about 100 ms after the switch lands.

## Not carried over yet

- ISS upstream has a branch `window-hold-switch-staging` (9 commits) that carries a held or dragged window across an instant switch. Worth reading for Phase 6.
- ISS upstream has jump to Space N and last-used Space. The fork removed them. The switch mechanism is one step at a time.
