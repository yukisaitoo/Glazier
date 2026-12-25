# Spaces

How macOS Spaces are read and switched, and how to tell that Mission Control is open.

Glazier switches in one way: it sends the Dock a faked swipe, for a shortcut, for a trackpad swipe, and for a pick of a window on another Space. A pick several Spaces away takes one swipe after another.

## An instant switch is a faked trackpad swipe sent to the Dock

The Dock switches Space when it sees a swipe of three phases (began, changed, ended) posted to the session event tap. Each phase is a DockControl event (type 30) with a companion Gesture event (type 29): without the companion the Dock ignores it.

The velocity on the ended phase commits the switch: 9999. The progress is the smallest the Dock accepts, 0.000016, which keeps the direction and leaves nothing to animate. With full progress the switch works too, but the Space that is left flashes first. All three phases are needed: with only two, "Mission Control doesn't work", as the source puts it.

The Dock ignores a faked swipe while any mouse button is held.

- **Checked:** By hand, 27.2.1, 2026-12-17: press the Space shortcuts. The owner did, fifteen times in five seconds, and saw no slide. Not checked: what each single value does. They come from the comments in `ISS: Sources/ISS/ISS.c:425-475` and from traces of another tool, FasterSwiper, in which only the ended event has a velocity. That a held button blocks the swipe was measured upstream on 27.0.1, commit `074de54`.
- **Used by:** `SpaceSwitchCore`, `SpaceSwitcher`.

## Each faked event needs a raw HID block appended to its bytes

The Dock ignores the swipe unless the serialized event carries a block of IOHID data under field ID 4205. The code accepts only version 2 of the serialized format and checks the sizes of its structs. This is the most fragile piece of the app: a new format breaks it without an error.

- **Checked:** By hand, 27.2.1, 2026-12-17, that events have format version 2: `scripts/doctor.sh`, check `serialized event format is the known one`. Not checked: that the Dock needs the block (`ISS: Sources/ISS/event_serialize.c:46-57, 113-146`).
- **Used by:** `event_serialize.c`, `ssc_event_format_is_known`.
- **Recheck when:** the Space shortcuts do nothing after a macOS update.

## A switch is only finished when the active-space notification arrives

A posted swipe counts as done when `NSWorkspace.activeSpaceDidChangeNotification` comes. Only then does the window server report the new Space, so a second swipe before that would be worked out from the old one and could overshoot. Until then another switch is refused, for at most 1 second. After that second the swipe is taken for dropped, and a later change of Space for the user's own.

The notification does not say which display changed. The landing is read from the display the pointer was on when the swipe was posted. And any Space change ends the wait, also one caused by focusing a window on another Space.

- **Checked:** Not checked, `ISS: ISS.c:39-47, 484-493`. Not known: with two displays, whether the Dock switches the one the pointer is on when the swipe is posted or when it handles it. How long the notification takes is under "The window server announces a Space change three times, as NSWorkspace does once".
- **Used by:** `SpaceSwitchCore`, `SpaceSwitcher`.

## A window that shows on every Space can break the instant switch

A window that shows on every Space still belongs to the one it was created on. FaceTime's call window is one. A switch to that home Space with the smallest progress leaves the window hidden until the next switch, so such a switch uses progress 0.25. More progress flickers more.

Also tried: any progress from 0.1 to 1.0 brings the window back. A slower fling does too, but the highest velocity that worked drifted from 166 to 120 between trials. Holding the ended event back by 16 to 33 ms made the call window flicker all the time, so all phases go out at once.

- **Checked:** Not checked, `ISS: ISS.c:271-280, 339-380`.
- **Used by:** `SpaceSwitchCore`.

## Swipe direction follows the natural scrolling setting

The Dock reads the sign of a posted swipe through the user's natural scrolling setting, which can change while the app runs. With natural scrolling on, right is negative. A real swipe seen by a tap does not depend on the setting: right is always positive.

- **Checked:** Not checked, `ISS: ISS.c:385-411`.
- **Used by:** `swipe_sign` and `fire_once` in `SpaceSwitchCore.c`, `SpaceSwitcher`, which hears of a change.

## A swallowed swipe still needs its ended event to reach the Dock

The Dock needs the real ended event of a trackpad swipe to close its gesture, also when the events before it were swallowed. With its progress and velocity set to zero it does not switch a second time.

- **Checked:** Not checked, `ISS: ISS.c`, the comment in `handle_dock_swipe`.
- **Used by:** `handle_dock_swipe` in `SpaceSwitchCore.c`.

## No private call takes an ordinary app to a Space

What is left to an app that is not Apple's is the faked swipe. These don't work:

- **SkyLight's bridged operations** (`SLSBridgedShowSpacesOperation` and the like, run with `-performWithWMBridgeDelegate`). They go to the `WindowManager` process, which from macOS 27.3 on refuses every one from every app. The caller gets no error. The log has `Rejecting bridged window management operation`.
- **The plain calls** (`SLSShowSpaces`, `SLSHideSpaces`, `SLSManagedDisplaySetCurrentSpace`). The window server leaves an ordinary caller's Spaces out of the first two and reports success. The third alone changes the current Space and leaves the windows of the old one drawn.
- **Asking the Dock** over XPC (`com.apple.dock.spaces`). It wants an entitlement of Apple's, and slides.
- **macOS's own "Switch to Desktop N" shortcuts.** They slide, and are off until the user turns them on.
- **A shorter slide.** Its 0.25 seconds are a constant in the Dock, and `workspaces-swoosh-animation-off` is no longer read. `workspaces-auto-swoosh` set to false keeps the Dock from following a window at all, for every app.

- **Checked:** By hand, 27.3.1, 2026-12-25, for the first: a build that ran the three operations, two picks, three refusals each in `/usr/bin/log show --last 5m --predicate 'eventMessage CONTAINS "Rejecting bridged"'`, and macOS slid. Not checked: the others, read in the disassembly of SkyLight, `WindowManager` and the Dock on 27.3.1. That the old windows stay drawn is from issue 3931 of `KiwiCanopy/KiwiDesk`.
- **Used by:** `SpaceSwitcher.jump`, which makes do with the swipe.

## The Dock drops a faked swipe while it slides

While the Dock runs a switch of its own, it does not take a swipe, and focusing a window on another Space starts such a switch. So a jump swipes first and focuses the window once its Space shows.

One swipe moves one Space, whatever its progress or velocity. Several sent at once seem to add up, and one too many runs past the last Space, which shows a black screen until the Dock comes back. So each step waits for the one before to land and looks at the Spaces again.

- **Checked:** Not checked, read in the disassembly of the Dock on 27.3.1. By hand, 27.2.1 and 27.3.1, to 2026-12-25, that a swipe soon after a landing is taken: of the steps `scripts/report.py` keeps in `build/field`, 14 were posted within 250 ms of the landing before, the soonest after 63 ms, and all landed.
- **Used by:** `SpaceSwitcher.jump`, `SpaceJumpResolver`.
- **Recheck when:** the log has `jump to Space` lines that end in `notAnnounced`.

## A Space brings its own front app forward on arrival

macOS remembers the front app of each Space and activates it as a switch lands, about 15 ms before the notification of the Space change. An app fronted after that is the second to come forward, and the first counts as used just before it. `SLSSpaceSetFrontPSN` on the Space, before the swipe, names the app to bring forward. So a jump names the picked window's app, and no other comes forward. On a jump of several Spaces the ones in between still bring theirs.

- **Checked:** By hand, 27.3.1, 2026-12-25, with Code and Terminal on one Space and Firefox alone on another. From Firefox, Terminal was picked while Code was the last app used on its Space. `/usr/bin/log stream --level debug --predicate 'subsystem == "com.yukisaitoo.Glazier"'` had `appActivated | mru bump` for Code and then for Terminal, and with the call for Terminal alone. Then 48 picks back and forth, 24 of them with 0.3 seconds to the next look: all landed, in 48 ms at the median and 66 at worst, with the picked window in front. Not checked: a jump of several Spaces.
- **Used by:** `SpaceSwitcher.jump`.

## Fronting a window on another Space makes macOS run its own animated switch

`_SLPSSetFrontProcessWithOptions` on a window in another Space makes macOS slide there. Afterwards the Space that was left can show the wrong front app, which `SLSSpaceSetFrontPSN` repairs. Don't run the repair when no Space was left: AltTab saw it bring the previous app forward again and undo the focus. So a jump reads the Spaces afresh before it focuses the window.

- **Checked:** Not checked, `AltTab: src/window-model/Window.swift:343-398, 494-499` and commit `d56abaf4`. No measurement there tells the fronting call from the two steps after it.
- **Used by:** `Window.focus`, `OriginSpacePolicy`, `SpaceSwitcher.jump`.

## The window server announces a Space change three times, as NSWorkspace does once

One instant switch brings number 1329 (the current Space changed) twice and number 1401 (the active Space changed) once, all in the same millisecond. `NSWorkspace.activeSpaceDidChangeNotification` comes within a few milliseconds of them, 25 to 61 ms after the swipe is posted. After a faked swipe the first 1329 names the Space arrived on and the second the one left.

- **Checked:** By hand, 27.2.1, 2026-12-21, one display, 75 switches by shortcut: turn on the Space number, switch, then compare the times of the `WS` lines (category `windows`) with the `landed on Space` lines (category `spaces`) in `/usr/bin/log show --last 10m --info --predicate 'subsystem == "com.yukisaitoo.Glazier"' --style compact`.
- **Used by:** `SpaceTransitionPolicy`, for which one switch is one burst.

## Window events around a Space change are discounted for half a second

While macOS changes Space it creates, moves and orders throwaway windows. So for 0.5 seconds after each notification of a Space change (1329 and 1401), and from the moment Glazier posts a switch of its own, the reducer is told that a create, a move, an order-in, an order-out or a change of Space may be part of the change, and does not take it as news about a real window. A destroy always counts. Every window is asked about again once, 0.25 seconds after the last notification.

Glazier's own switches can follow each other within a tenth of a second. So every notification re-reads the current Space, not only the first of a burst, and a window created inside the 0.5 seconds is looked at when they end.

Two gaps remain. When macOS or another app changes the Space, windows may be ordered before the notification and so go unmarked. And an order-in or a move of a window that is not tracked yet is dropped for good inside the 0.5 seconds.

- **Checked:** Our code only: `SpaceTransitionPolicyTests` for the times, `WindowEventReducerInstantSwitchTests` for a window born inside them. Not checked: what macOS sends during a switch, and in which order (`AltTab: src/events/WindowServerEvents.swift:24-30, 124-131, 204-212`).
- **Used by:** `SpaceTransitionPolicy`, `WindowEventReducer`.

## The Space list is an array of per-display dictionaries

`CGSCopyManagedDisplaySpaces` returns one dictionary per display:

- `"Display Identifier"`: the display's UUID as text
- `"Spaces"`: an array of Space dictionaries, full screen Spaces after the ordinary ones, in the list of the display the window is on
- `"Current Space"`: one Space dictionary

In a Space dictionary `"id64"` and `"ManagedSpaceID"` hold the same number, and `"type"` is 0 for an ordinary desktop and 4 for a full screen Space.

- **Checked:** By hand, 27.2, 2026-12-17: `open -n -g -W "build/test/Glazier.app" --args --probe desktop-snapshot --out <file>` at `55c0ff3`, field `displaySpaces`, with a window in full screen. That the two numbers are the same: 27.2.1, 2026-12-23, a program that printed both. `scripts/doctor.sh` checks that `"id64"` is there.
- **Used by:** `DesktopSpaceRow`, `Spaces`, `SpaceSwitchCore`.

## The Space list is only correct when displays have separate Spaces

`CGSCopyManagedDisplaySpaces` gives a correct list for each display only with "Displays have separate Spaces" on in System Settings.

- **Checked:** Not checked, `AltTab: src/macos/api-wrappers/SkyLight.framework.swift:40-42`. The setting is on for this Mac: `defaults read com.apple.spaces spans-displays` prints 0.
- **Used by:** everything that reads the Space list.

## Asking for the windows of a Space that is gone answers NULL

`CGSCopyWindowsWithOptionsAndTags` returns NULL when none of the Space IDs it is given exists, and an array when at least one does or when the list is empty. A Space can go away between the read that listed it and this call, so don't force-cast the answer.

- **Checked:** By hand, 27.2, 2026-12-23: a small program that made the call with options 2 and 7 for the active Space, for ID 999999, for both and for none.
- **Used by:** `CgsCallScheduler.windowsInSpaces`.

## Mission Control and App Exposé are read from the window manager's overlay windows

While one of its gestures is up, the `WindowManager` process has overlay windows on screen:

| Level | What | Up during |
| --- | --- | --- |
| 19 | a shield that covers each screen | Mission Control, App Exposé |
| 14 | the bar of Spaces | Mission Control |
| 18 | an overlay | Show Desktop, but not with Stage Manager on |

Tell them by owner, level and size, which `CGWindowListCopyWindowInfo` gives without Screen Recording. Names need it. Count a shield only when it is at least as large as a screen: with Stage Manager, some Macs list a surface of 66 by 82 at level 19 while nothing is up.

- **Checked:** By hand, 27.2.1, 2026-12-20, for Mission Control and for nothing up, one display, Stage Manager off: turn on the Space number, switch inside Mission Control and read the `landed on Space` lines in the log, which list the window manager's windows. `scripts/doctor.sh` has the check `window manager gesture`. Our code only: `MissionControlResolverTests`. Not checked: App Exposé, Show Desktop and Stage Manager (`AltTab: src/macos/MissionControlOverlay.swift`, measured on 27.0).
- **Used by:** `MissionControlResolver`, `MissionControl`.
- **Recheck when:** the Space number shows after a switch made inside Mission Control.

## The shield is off screen when a switch made inside Mission Control lands

During a Space switch made inside Mission Control the level 19 shield is gone, though Mission Control stays open. `NSWorkspace.activeSpaceDidChangeNotification` arrives in that gap, so asking then gives a wrong "nothing is up". Ask when the swipe is posted as well. The bar of Spaces at level 14 stays up throughout and may be the better sign: not tried.

- **Checked:** By hand, 27.2.1, 2026-12-20, about forty switches, all with a slide Glazier no longer has: turn on the Space number, switch inside Mission Control and compare "At the swipe" with "Now" in the `landed on Space` lines of the log. Not checked with instant switches.
- **Used by:** `SpaceSwitcher`: a switch counts as made in Mission Control if either look says so.

## Mission Control cannot be detected from the Dock on macOS 27

Two older ways of telling both answer "nothing is up", with no error. The Dock's `AXExpose*` notifications can be subscribed to and never come. And the Dock no longer has windows at layers 18 and 20 while Mission Control or App Exposé is up. Use the window manager's overlays instead.

- **Checked:** Not checked, `AltTab: src/macos/MissionControl.swift:5-20`, measured on 27.0. One sign fits: with the old check, the number box came up inside Mission Control here on 2026-12-20.
- **Used by:** `MissionControl`, `DoctorProbe`, which lists the Dock's layers.
