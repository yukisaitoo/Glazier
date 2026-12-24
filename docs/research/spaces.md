# Spaces

How macOS Spaces are read and switched. All entries: **Verified on:** not yet. **Recheck when:** any macOS update.

## An instant switch is a faked trackpad swipe sent to the Dock

- **Rule:** The shortcuts and the trackpad swipe switch Space by faking a swipe. A pick in the switcher goes another way: see "A Space can be made current with three SkyLight operations". The switch is made by posting a three-phase swipe (began, changed, ended) as DockControl events (type 30), each with a companion Gesture event (type 29), to the session event tap. Progress is set to the smallest value the Dock accepts (0.000016) and fling velocity to 9999, so the Dock commits the switch with nothing left to animate. The velocity on the ended phase is what commits it. With full progress the switch works too, but the Space that is left flashes first. All three phases are needed: with only two, "Mission Control doesn't work", as the source puts it. The Dock ignores a DockControl event with no companion.
- **Evidence:** `ISS: Sources/ISS/ISS.c:425-475`. Field values were copied from traces of another tool, FasterSwiper (`ISS.c:433`), in which only the ended event carries a velocity. The flash, the three phases and the companion are from the comments beside the code.
- **How verified:** `VERIFIED (command)` that the method works as carried over: on 2026-12-17, with InstantSpaceSwitcher quit, the owner pressed Control Command Left and Right in the dev build and reported that Spaces switched instantly. The log shows fifteen `nextSpace` and `previousSpace` dispatches in five seconds and the app kept running. The individual values (the progress, the velocity, three phases, the companion) are `UNVERIFIED (read in source)`: nothing here varied them. To repeat: quit InstantSpaceSwitcher, turn `spaces.enabled` on, start the dev build, press the shortcuts.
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

- **Rule:** After posting the swipe, the switch counts as done only when `NSWorkspace.activeSpaceDidChangeNotification` fires. Until then a new switch request is refused, for up to 1 second. After that second the switch is taken for dropped, and a Space change that comes later is counted as the user's own. The notification does not say which display changed: a landing is read from the display the pointer was on when the swipe was posted.
- **Evidence:** `ISS: ISS.c:39-47, 484-493`.
- **How verified:** `UNVERIFIED (read in source)`.
- **Not known:** with two displays, whether the Dock switches the one the pointer is on when the swipe is posted, or when it handles it.
- **Relied on by:** `SpaceSwitching`. Hazard: any Space change clears the pending switch, including one caused by the switcher focusing a window on another Space, or by the direct switch (`ssc_space_did_change` in `SpaceSwitchCore.c`). The time from swipe to notification is measured in "The window server announces a Space change three times, as NSWorkspace does once".

## A window that shows on every Space can break the instant switch

- **Rule:** When a window that appears on all Spaces "belongs" to the target Space (FaceTime does this), the switch must use progress 0.25 instead of the minimum. With the minimum the window stays hidden until the next switch. More progress flickers more.
- **Evidence:** `ISS: ISS.c:271-280, 339-380`. The fork's comments hold its trials: any progress from 0.1 to 1.0 worked. A slower fling also worked, but the highest one that did drifted from 166 to 120 between trials. Holding the ended event back by 16 to 33 ms, with progress 0.01 to 0.05, made FaceTime's call window flicker all the time. Its guess at the cause is that a Space's surfaces are built as the progress advances.
- **How verified:** `UNVERIFIED (read in source)`.
- **Relied on by:** `SpaceSwitching`.

## Swipe direction follows the natural scrolling setting

- **Rule:** The sign of the faked swipe depends on the user's natural scrolling setting, which can change while the app runs. With natural scrolling on, right is negative on macOS 27. A real swipe's sign, as a tap sees it, does not depend on the setting: right is always positive.
- **Evidence:** `ISS: ISS.c:385-411`.
- **How verified:** `UNVERIFIED (read in source)`.
- **Relied on by:** `SpaceSwitching`.

## A swallowed swipe still needs its ended event to reach the Dock

- **Rule:** On macOS 27 the Dock needs the real ended event of a trackpad swipe to close its gesture state, also when the events before it were swallowed. With its progress and velocity set to zero it does not switch a second time.
- **Evidence:** `ISS: ISS.c`, the comment in `handle_dock_swipe`.
- **How verified:** `UNVERIFIED (read in source)`.
- **Relied on by:** `SpaceSwitchCore` (`handle_dock_swipe`).

## The Space list is only correct when displays have separate Spaces

- **Rule:** `CGSCopyManagedDisplaySpaces` returns a correct per-display list only when "Displays have separate Spaces" is on in System Settings.
- **Evidence:** `AltTab: src/macos/api-wrappers/SkyLight.framework.swift:40-42`.
- **How verified:** `UNVERIFIED (read in source)`. The setting is on for this Mac (`defaults read com.apple.spaces spans-displays` prints 0).
- **Relied on by:** `DesktopModel`, `SpaceSwitching`.

## Asking for the windows of a Space that is gone answers NULL

- **Rule:** `CGSCopyWindowsWithOptionsAndTags` returns NULL when none of the Space IDs it is given exists, and an array when at least one does or the list is empty. So a Space that goes away between the read that listed it and this call must not be force-cast.
- **Evidence:** Called read-only with options 2 and 7: the active Space gave an array, an unknown ID gave NULL, both together gave an array, and an empty list gave an array.
- **How verified:** `VERIFIED (command)`: a program that makes the call with option values 2 and 7 for the active Space, for ID 999999, for both and for none, and prints NULL or the array's count.
- **Verified on:** macOS 27.2, 2026-12-23.
- **Recheck when:** any macOS update.
- **Relied on by:** `WindowTracking` (`CgsCallScheduler.windowsInSpaces`).

## The Space list is an array of per-display dictionaries

- **Rule:** `CGSCopyManagedDisplaySpaces` returns one dictionary per display. `"Display Identifier"` is a UUID string. `"Spaces"` is an array of Space dictionaries. `"Current Space"` is one Space dictionary. In a Space dictionary, `"id64"` and `"ManagedSpaceID"` both hold its number and `"type"` is 0 for an ordinary desktop and 4 for a full-screen Space. A full-screen Space appears in the list of the display its window is on, after the ordinary ones.
- **Evidence:** Read through `DesktopSnapshotProbe`. This Mac reported three type 0 Spaces for the built-in display, and a fourth of type 4 while a window was in full screen.
- **How verified:** `VERIFIED (command)`: `open -n -g -W "build/test/Glazier.app" --args --probe desktop-snapshot --out <file>`, field `displaySpaces`. Compare with the number of desktops shown in Mission Control. That the two keys hold the same number: a program that prints both for every Space and for the current one, run on macOS 27.2.1 on 2026-12-23 with two ordinary Spaces.
- **Verified on:** macOS 27.2, 2026-12-17.
- **Recheck when:** any macOS update.
- **Relied on by:** `DesktopModel` (`DesktopSpaceRow`, and through it the jump in `SpaceSwitching`), `WindowTracking` (`Spaces`) and `SpaceSwitchCore`, which read `"id64"`, and the doctor, which checks that it is there. The desktop snapshot reads `"ManagedSpaceID"`. The other keys of a Space dictionary, `"uuid"` and `"Display Identifier"`, are not used.

## Fronting a window on another Space makes macOS run its own animated switch

- **Rule:** `_SLPSSetFrontProcessWithOptions` on a window in another Space makes macOS slide to that Space. Afterwards the Space that was left can show the wrong front app, which `SLSSpaceSetFrontPSN` repairs.
- **Evidence:** `AltTab: src/window-model/Window.swift:343-398, 494-499`, here `Sources/WindowTracking/WindowModel/Window.swift`, `focus`, `applyFocus` and `restoreOriginSpaceFront`. AltTab's comment says the fronting call is what makes macOS switch, and no measurement there isolates it from the two steps after it. The repair must not run when no Space was left: AltTab's commit `d56abaf4` saw it "re-fronted the previous app and undid the focus while the window stayed key". It is decided from the current Space the tracking holds when `focus` is called.
- **How verified:** `UNVERIFIED (read in source)`.
- **Relied on by:** `Switcher`, and `SpaceSwitching`: a jump goes to the window's Space first, so that this slide never starts, and reads the Spaces again before the focus, so that the repair is not run by mistake. See "A Space can be made current with three SkyLight operations".

## Window events around a Space change are discounted for half a second

- **Rule:** While macOS changes Space it creates, moves and orders throwaway windows. For 0.5 seconds after each Space-change notification from the window server (numbers 1329 and 1401), a create, a move, an order-in, an order-out and a change of Space membership reach the reducer marked as part of a transition, and it does not take them as news about real windows. A destroy is never discounted. The 0.5 seconds counts from the notification, not from the slide, so a shorter slide changes nothing. One switch sends several notifications, so the full re-sync of every window runs once, 0.25 seconds after the last.
- **Evidence:** `AltTab: src/events/WindowServerEvents.swift:24-30, 124-131, 204-212`, `src/window-model/WindowEventReducer.swift:42-57`, and `WindowEventReducerSpaceSpecs.md`, which says what each half fixed.
- **How verified:** `UNVERIFIED (read in source)` for what macOS sends during a switch. `VERIFIED (test: SpaceTransitionPolicyTests)` for the times, and `VERIFIED (test: WindowEventReducerInstantSwitchTests)` for what the reducer does with a window born inside them.
- **Relied on by:** `WindowTracking` (`SpaceTransitionPolicy`, `WindowEventReducer`). Glazier differs from AltTab in two ways, because its switches follow each other within a tenth of a second and a window should not wait for the switcher's next opening, which rescans everything, to be found: every notification re-reads the current Space, not only the first of a burst, and a window created inside the 0.5 seconds is looked at when they end. **Open:** with an instant switch the old Space's windows may be ordered out and the new Space's ordered in before the notification, and so unmarked. `UNVERIFIED (inferred)`: nobody has watched the order live. And an order-in or a move of a window the model does not track yet is still dropped for good when it falls inside the 0.5 seconds.

## The window server announces a Space change three times, as NSWorkspace does once

- **Rule:** For one instant Space switch the window server sends three notifications in the same millisecond: number 1329 (the current Space changed) twice and number 1401 (the active Space changed) once. They arrive within a millisecond of `NSWorkspace.activeSpaceDidChangeNotification`, 25 to 61 ms after the swipe is posted.
- **Evidence:** The release build at `10d2713`, 2026-12-21, five minutes of the owner's use: 61 Space changes, each logged as three `WS` lines with one timestamp (122 of 1329, 61 of 1401). For the 52 switches made while the Space number was on, the nearest `WS` line is at most 1 ms from the `landed on Space` line, which is written when the `NSWorkspace` notification has reached the tap thread. The release build at `827a94c`, the same evening, 14 more switches: each landed 35 to 53 ms after the swipe, the `WS` lines were written 0 to 4 ms before the `landed on Space` line every time, and of the two 1329 lines the first named the Space arrived on and the second the Space left.
- **How verified:** `VERIFIED (command)`: turn on the Space number, switch Spaces, then `/usr/bin/log show --last 10m --info --predicate 'subsystem == "com.yukisaitoo.Glazier"' --style compact` and compare the times of the `WS` lines (category `windows`) with the `landed on Space` lines (category `spaces`).
- **Verified on:** macOS 27.2.1, 2026-12-21, switches by shortcut with no transition, one display.
- **Recheck when:** any macOS update.
- **Limits of the evidence:** Not looked at with the quick slide, where the landing comes about 0.4 seconds after the swipe. Whether the window server's notifications come at the start of that slide or at its end is what would settle when a slide is over, and is still not known.
- **Relied on by:** `WindowTracking` (`SpaceTransitionPolicy`: one switch is one burst).

## Mission Control cannot be detected from the Dock on macOS 27

- **Rule:** On macOS 27 the Dock's `AXExpose*` notifications no longer fire, and the Dock no longer puts windows at layers 18 and 20 while Mission Control or App Exposé is up. Both older ways of telling report "nothing is up", with no error.
- **Evidence:** `AltTab: src/macos/MissionControl.swift:5-20`, measured there on macOS 27.0 (26A428) on 2026-09-16. ISS counts Dock windows at layers 18 and 20 (`ISS: OverlayDetectionTests.swift:5-7`, data from macOS 26.2). Seen here on 2026-12-20: with the number box asking the core's Dock-layer check, the owner switched Space inside Mission Control and the box was shown. `scripts/doctor.sh` lists no Dock window at those layers with nothing up, which says nothing about Mission Control itself.
- **How verified:** `UNVERIFIED (read in source)` for the Dock's windows during Mission Control: nobody has listed them here with it open. The owner's report fits and does not prove it.
- **Verified on:** not yet.
- **Recheck when:** any macOS update.
- **Relied on by:** `SpaceSwitchCore` has no Dock-layer count any more. For Mission Control `SpaceSwitching` asks `DesktopModel`, and for App Exposé at the start of a trackpad swipe the core asks `SpaceSwitching` (`ssc_set_expose_query`), which asks `DesktopModel` too. See the next entry.

## Mission Control and App Exposé are read from the window manager's overlay windows

- **Rule:** For as long as one of its gestures is up, the `WindowManager` process has overlay windows on screen: a shield at level 19 that covers each screen during Mission Control and App Exposé, a bar of Spaces at level 14 during Mission Control only, and an overlay at level 18 during Show Desktop. Owner name, level and bounds can be read from `CGWindowListCopyWindowInfo` without Screen Recording. Window names cannot. A shield only counts when it is at least as large as a screen: with Stage Manager, some Macs list a 66 by 82 surface at level 19 while nothing is up. With Stage Manager on there is no Show Desktop overlay at all.
- **Evidence:** `AltTab: src/macos/MissionControlOverlay.swift`, `MissionControlOverlaySpecs.md`, measured there on macOS 27.0 (26A428) on 2026-09-17 and 2026-09-26. The read costs a median of about 0.25 ms there, and 0.16 ms here (see `main-thread.md`).
- **How verified:** `VERIFIED (test: MissionControlOverlayTests)` for the rule as code, on made-up surfaces. `VERIFIED (command)` for Mission Control on macOS 27.2.1: the owner switched Space inside Mission Control about forty times, and every `landed on Space N` line in the app's log reads `At the swipe: missionControl`, with a window manager window at level 19 of the screen's size (1680 by 1050) and one at level 14 as wide as the screen (96 or 202 high). With nothing up the log and `scripts/doctor.sh` (check `window manager gesture`) read `none`, with windows at two desktop levels only. App Exposé and Show Desktop are `UNVERIFIED (read in source)` here.
- **Verified on:** macOS 27.2.1, 2026-12-20, Mission Control and the resting state, one display, Stage Manager off.
- **Recheck when:** any macOS update. If the number box shows after a switch made inside Mission Control, read the app's log: each landed switch writes `landed on Space N ...` with the window manager's windows (level and size) at the swipe and at the landing.
- **Relied on by:** `DesktopModel` (`MissionControlOverlay`, `MissionControl`), and through it the Space number box.

## The shield is off screen when a switch made inside Mission Control lands

- **Rule:** While a Space switch made inside Mission Control is under way, the level 19 shield is not on screen, though Mission Control stays open and its bar of Spaces at level 14 stays up. `NSWorkspace.activeSpaceDidChangeNotification` arrives in that gap. So the overlay rule reads "nothing is up" at the moment a switch lands, and reads Mission Control correctly at the moment the swipe is posted.
- **Evidence:** About forty switches by the owner inside Mission Control on 2026-12-20, with the quick slide on. Every log line reads `At the swipe: missionControl` with windows `19 1680x1050` and `14 1680x96`, and `Now: none` with the level 14 window still listed and no level 19 window. Before the swipe was looked at too, the number box asked only at the landing and was shown under Mission Control: the owner saw it fade as Mission Control closed.
- **How verified:** `VERIFIED (command)`: turn on the Space number, switch Space inside Mission Control, then `/usr/bin/log show --last 5m --info --predicate 'subsystem == "com.yukisaitoo.Glazier.dev" AND eventMessage CONTAINS "landed"'`.
- **Verified on:** macOS 27.2.1, 2026-12-20, quick slide on. Not tried with no transition.
- **Recheck when:** any macOS update.
- **Relied on by:** `SpaceSwitching` (`SpaceSwitcher`: a switch counts as made in Mission Control if either look says so). Anything that asks "is Mission Control open" right after a Space change gets a wrong no. The bar at level 14 without the shield may be the better sign there: not tried.

## The end of the Dock's quick slide cannot be read from CGSManagedDisplayIsAnimating

- **Rule:** With the quick slide on, asking `CGSManagedDisplayIsAnimating(connection, displayUUID)` from the moment `NSWorkspace.activeSpaceDidChangeNotification` arrives never answers true. So that call does not tell when the slide is over. Nothing else known here does either: macOS announces neither end of the slide.
- **Evidence:** A build of 2026-12-20 asked about every 8 ms for 100 ms after each landed switch, on the display the number box was on. The owner made 13 switches with the slide on, by trackpad: all 13 logged `animation seen: false`. The call exists, takes about 30 microseconds and answers false at rest. It was declared as yabai declares it. That build's code is gone: the commit after `d0a930a` removed it.
- **How verified:** `VERIFIED (command)` on that build only: `/usr/bin/log show --info --predicate 'subsystem == "com.yukisaitoo.Glazier.dev"'` after the switches, lines `slide over ... animation seen: false`. No script repeats it.
- **Verified on:** macOS 27.2.1, 2026-12-20.
- **Limits of the evidence:** It does not say why. Either the call does not cover a slide the Dock plays, or the notification only arrives once the slide is over. Measured since: with the slide on, the notification arrives 393 to 415 ms after the swipe is posted (about forty switches, log lines `landed on Space N, ... after the swipe`). How long the slide itself is on screen has not been measured, and neither has the same time with no transition, so it is still not known which comes first. One more hint: at rest the window manager has a screen-sized window at the desktop icon level (-2147483603), and at every landing that window is not listed.
- **Relied on by:** nothing. Glazier has no quick slide: every switch is instant. The slide was the core's smooth mode, a swipe posted with a fling velocity of 15 where the instant switch posts 9999 (`ISS: Sources/ISS/ISS.c`).

## A Space can be made current with three SkyLight operations

- **Rule:** SkyLight has Objective-C classes that each stand for one window management operation: an object is made from plain values and run with `-performWithWMBridgeDelegate`. Three of them, run in this order, make a Space the one its display shows, with no swipe and no animation: `SLSBridgedShowSpacesOperation` (`initWithSpaces:`, the target), `SLSBridgedHideSpacesOperation` (`initWithSpaces:`, the display's other Spaces), `SLSBridgedManagedDisplaySetCurrentSpaceOperation` (`initWithDisplayIdentifier:spaceID:`). The display identifier and the Space IDs are those of `CGSCopyManagedDisplaySpaces`. The change reaches the screen after the calls have returned. Afterwards the Space's own front app is the active one.
- **Evidence:** InstantSpaceSwitcher upstream, branch `window-hold-switch-staging` at `31764b8`: `Sources/ISS/bridged_ops.c`, and the messages of `074de54`, `7826b80` and `6a744d7`. Measured there on macOS 27.0.1 (26A434), one display, between neighbouring Spaces only: "activate without drag (1->2, 2->1) <= 54 ms / <= 134 ms, correct windows on screen, no slide", and later "the bridged switch landed within one 16 ms sample". That branch never waits for a notification: it raises its window 20 ms and again 120 ms after the calls. It keeps full screen Spaces on the swipe and does not say why. The same commit says the Dock ignores a faked swipe while a mouse button is held.
- **Measured here:** the release build at `327c7fb`, 2026-12-21, five picks by Return in the switcher within ten seconds, between three desktops on one display. Every one logged `there ... announced`: the display showed the Space, and `NSWorkspace.activeSpaceDidChangeNotification` came 17 to 30 ms after the calls (23, 18, 17, 30 and 17 ms). Two of the five went two Spaces away, with nothing different. The window server sent its usual three lines once per jump, within 6 ms of the notification, and no Space line followed the focus: focusing the window on the Space just arrived on starts no slide. The next switch by faked swipe, a minute later, logged `landed on Space 2` from Space 1, so the Dock had the Space the jump went to. The owner, having used it: "i think things look good". Of the window server's two 1329 lines, which names the Space arrived on is not fixed after a direct switch.
- **How verified:** `VERIFIED (command)` that the three classes exist with those methods and argument types: `scripts/doctor.sh`, check `direct Space switch calls exist`. `VERIFIED (command)` for what is under "Measured here": pick a window on another Space in the switcher, then `/usr/bin/log show --last 30m --info --predicate 'subsystem == "com.yukisaitoo.Glazier" AND (category == "spaces" OR category == "windows")' --style compact` and read the `jump to Space N` lines with the `WS` lines around them.
- **Verified on:** macOS 27.2.1 (26B131), 2026-12-21, one display, three desktops, no transition.
- **Recheck when:** any macOS update. A class or method that has gone or changed its arguments switches the jump off, and a pick slides again as macOS does it.
- **Not known:** whether Mission Control highlights the right Space after a jump (nobody has said). A pick by click, and a pick in a Dock preview: both go through the same call, and neither is in the log. A second display, a full screen Space, and what a jump does to a window that shows on every Space (see "A window that shows on every Space can break the instant switch").
- **Relied on by:** `PrivateAPI` (`DirectSpaceSwitchCallsAreAvailable`, `MakeSpaceCurrent`), `SpaceSwitching` (`SpaceSwitcher.jump`, `SpaceJumpResolver`, `SpaceJumpPolicy`).

## Not carried over yet

- ISS upstream's branch `window-hold-switch-staging` carries a held or dragged window across an instant switch. Its direct switch is carried (the entry above). The carrying is not: the owner dropped it on 2026-12-21.
- ISS upstream has jump to Space N and last-used Space. The fork removed them as a cut in scope: its README lists them under Removed. Upstream's jump posts all its swipes at once and counts ahead. The fork's rule of one switch in flight came two days later and was about single steps: key taps, held keys, swipes made while Mission Control closes.
