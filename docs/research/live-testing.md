# Live testing without taking over the session

What a test can do to a real window on the real desktop without disturbing whoever is using the Mac. These are the facts tier T4 in `docs/testing.md` rests on.

The tools: `GlazierFixture` opens one plain window in a separate process. A dev build started with `--probe` runs one check and writes its result as JSON. `scripts/probe-window-move.sh` ties them together.

## Moving and resizing a window through Accessibility does not bring it forward

- **Rule:** Setting another process's window size and position through Accessibility changes its frame and nothing else. The app in front stays in front, and the window keeps its place in the stack of windows.
- **Evidence:** Experiment. The fixture window was moved by (60, 40) and grown by (80, 50). The frame read back through Accessibility and the frame reported by the window server both matched the request exactly. The frontmost app was the same before and 0.5 seconds after. The window's index in the on-screen list was unchanged, both when it started at the back (index 1 of 2) and when it started at the front (index 0 of 2).
- **How verified:** `VERIFIED (command)`: `scripts/probe-window-move.sh` and `scripts/probe-window-move.sh --front`. Compare `frontmostBefore` with `frontmostAfter`, `stackIndexBefore` with `stackIndexAfter`, and `frameRequested` with the two `frameAfter` values.
- **Verified on:** macOS 27.2, 2026-12-17.
- **Recheck when:** a macOS update.
- **Relied on by:** every T4 snapping test. `Snapping` itself: a snap must not change focus.
- **Limits of the evidence:** One fixture window from an app with no Dock icon, on a Space with only one other normal window, on one display. Not tried: a regular app with a Dock icon, a minimised or hidden window, a window on another Space or another display, a full-screen window.

## A window opened at the back by a background process stays out of the way

- **Rule:** A process with the accessory activation policy that opens a window with `orderBack` never becomes the front app, and its window appears behind the other windows on the Space. `orderFrontRegardless` puts the window in front, still without making the app active.
- **Evidence:** Same experiment. The frontmost app did not change in either run. Stack index was 1 of 2 with `orderBack` and 0 of 2 with `--front`.
- **How verified:** `VERIFIED (command)`: as above.
- **Verified on:** macOS 27.2, 2026-12-17.
- **Relied on by:** `GlazierFixture`, which defaults to the back.
- **Limits of the evidence:** "Behind" was behind a single window. If the desktop is showing, the fixture window is visible on it.

## Starting the dev build with `open -g` does not bring it forward

- **Rule:** `open -n -g -W <app> --args ...` starts a new copy in the background and waits for it to quit. The probe recorded the front app after it had started, and it was the app the owner was using, not Glazier.
- **How verified:** `VERIFIED (command)`: `scripts/probe-window-move.sh`, field `frontmostBefore`.
- **Verified on:** macOS 27.2, 2026-12-17.
- **Relied on by:** every script that starts the dev build for a test.

## The window list is readable without Screen Recording

- **Rule:** `CGWindowListCopyWindowInfo` returns each window's owner process, layer and bounds without the Screen Recording grant. That was enough to find the fixture window and read its frame and stack position.
- **How verified:** `VERIFIED (command)`: the probe run above reported `"screenRecording" : false` and still filled in `frameAfterWindowServer` and both stack indexes.
- **Verified on:** macOS 27.2, 2026-12-17.
- **Relied on by:** T4 checks that only need geometry. They work on a build that has Accessibility alone.

## Capturing a window by ID needs Screen Recording

- **Rule:** Without the grant, `SCShareableContent` fails with error -3801, "The user declined TCCs for application, window, display capture".
- **How verified:** `VERIFIED (command)`: the probe run above, field `errors`.
- **Verified on:** macOS 27.2, 2026-12-17.
- **Relied on by:** `Switcher` thumbnails, and any T4 test that checks a picture of a window.

## Asking for Screen Recording from an app that quits at once does not get it granted

- **Rule:** `CGRequestScreenCaptureAccess()` followed straight away by the app quitting did not lead to a grant. The same launch's Accessibility request did. Whether the Screen Recording prompt never showed, or showed and was not acted on, is not known.
- **Evidence:** `scripts/probe-permissions.sh --request` on 2026-12-17: Accessibility became true within a minute, Screen Recording stayed false for nine more.
- **How verified:** `UNVERIFIED (inferred)`. One run, and the owner's side of it was not observed.
- **Relied on by:** `Permissions` in Phase 1. The onboarding window stays open while it waits, so this may not arise there.

## Not yet known

- Whether a capture by window ID works while the window is behind others, and what it costs. Blocked on the Screen Recording grant.
- Whether any of this holds on a virtual display (spike 1).
