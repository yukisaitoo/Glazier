# Known issues

Glazier is a personal app. Much of it is proven only by its tests and its offscreen renders. This file lists what has not been watched working on a real desktop, the faults that are known, and the way out when something goes wrong.

## Ways out

| What you see | What to do |
| --- | --- |
| Command Tab does nothing, and Glazier is not running | Start Glazier again: at launch it gives Command Tab back to macOS if an earlier run died holding it. |
| The switcher's panel is up and keys or clicks go nowhere | Escape or Return closes it. Quitting Glazier from its menu, or with `kill`, gives Command Tab back to macOS. |
| The screen looks wrong after picking a window on another Space | Control Command with an arrow, or Mission Control, puts it right. If not, `killall Dock`. |
| The jump to a picked window's Space keeps going wrong | `defaults write com.yukisaitoo.Glazier spaces.jumpsToPickedWindow -bool false`, then start Glazier again. A pick then leaves the Space change to macOS. |

## Not seen working

Each of these is covered by tests on plain values or by renders, and nobody has watched it on a real window.

**Anything with two displays.** Every rule that depends on a second display is tested on made-up displays and has never met one.

**Window tracking.**

- A full day's run: stalls, memory and battery use over hours.
- Whether it keeps up with Space switches a tenth of a second apart, and with a window opened right after one.
- What App Nap does to its timers.
- The live half has no tests of its own. `scripts/doctor.sh` compares what it tracks with what macOS lists.

**Spaces.**

- A sideways swipe made in App Exposé, which is to be left to macOS.

**Snapping.**

- Which apps land well. Windows of a fixed size and windows that resist a size are only tried on the fixture.
- A snap just after switching apps: the last focused window can still be the one of the app before.
- A hung app: the snap is to give up after one second.
- A drag inside a window, such as a selection or a slider, which is never to snap.
- An app that keeps an invisible window at the normal level over others: drag to snap takes the frontmost window at the pointer, so nothing would snap.
- Whether window tracking leaves the snap preview out of its list of windows.

**Window switcher.**

- A click on a tile, a click outside the panel, and the highlight under the pointer. While the panel is up a tap swallows the mouse buttons.
- W, M, F and Q on a real window, and a click on a tile's window buttons.
- How the pictures look, and whether the menu bar shows the screen recording indicator while windows are captured.
- More windows than fit, the tooltips, the unread count taken from the Dock.
- A crash or a SIGTERM while Command Tab is taken.
- Command Tab left to an app on the exceptions list.

**Dock previews.**

- Where the preview sits, a click in it, the pointer leaving it, and a Dock on a side of the screen.

**The jump to a picked window's Space.**

- A pick by click and a pick in a Dock preview: only picks by key were watched.
- Whether Mission Control highlights the right Space afterwards.
- FaceTime's call window after a jump.
- Whether a full screen Space can be made current this way. Such a pick is left to macOS on purpose.

**Settings and onboarding.**

- The onboarding window in its present shape, on a Mac that lacks a permission.
- Skipping Screen Recording in onboarding.
- Open at Login.
- A press of the "Shortcuts…" button: no test presses it.
- The app with Increase Contrast switched on in System Settings.

**The live checks.** Only `scripts/probe-permissions.sh` and `scripts/doctor.sh` have been run as the test copy, which shares the app's bundle ID and runs beside the app. For the others, two things are open: whether the app's own drag to snap and Dock previews spoil what `probe-drag-watch.sh` and `probe-dock-hover.sh` measure, and whether the captures `probe-window-watch.sh` makes in the app's name bring macOS's Screen Recording reminder sooner.

## Known faults

- A capture of a window fails now and then with `SCStreamError` -3811, seen for Terminal windows. The tile keeps the picture it has. See `docs/research/window-server.md`.
- Asking whether Mission Control is open just as a Space switch lands gets a wrong no. See `docs/research/spaces.md` "The shield is off screen when a switch made inside Mission Control lands".
- Windows are captured while the switcher is closed too: on a focus change, for a new window and after a Space switch. If that costs too much, the capture after a Space switch is the first to drop.

## If the direct Space switch stops working

The jump to a picked window's Space uses three private SkyLight operations: `docs/research/spaces.md` "A Space can be made current with three SkyLight operations". If a macOS update takes them away, the other way is faked swipes, one Space at a time, which is not built:

- One step is `ssc_switch` in `SpaceSwitchCore`. It refuses a second switch while one is in flight, and steps on the display under the pointer.
- Ask again after each landing, so that nothing counts ahead. Give up after a quarter of a second without a landing and focus the window, which lets macOS slide the rest.
- The Space number box must only show for the last landing.
- Nothing in the source apps says which display a faked swipe acts on, or whether one lands on or crosses a full screen Space.

## When working on it

- Never put a build into Applications while a live check runs: quitting the app by its bundle ID may reach the test copy instead.
- `scripts/probe-virtual-display.sh` changes the built-in screen's resolution while it runs, and its full-screen step takes focus.
- A render or a capture draws a material as a flat fill, and a capture draws the window as one behind others, with its switches grey. Judge a material by eye and colours from the renders. See `docs/research/offscreen-rendering.md` and `docs/research/live-testing.md`.
- In Swift Testing, `#expect(someCGFloat == 37 + 56)` fails though both sides print 93: the sum is taken as an `Int`. Write the number.
