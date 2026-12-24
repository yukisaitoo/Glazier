# How Glazier is verified

The aim: prove that Glazier works without taking over the keyboard, the pointer or the screen of the person using the Mac.

That is mostly a matter of design. Decisions live in pure code that takes plain values and returns effects, and system calls sit in a thin shell around it. So most behaviour can be proven with no live desktop.

## Before every commit

`scripts/check.sh` builds with warnings as errors (once for the tests and once as the app ships), lints, checks that every doc, section and test named in the code and docs exists, and runs the tests. It takes about 20 seconds, or a minute or two after a large change.

To run some of the tests: `swift test --disable-sandbox --filter <Name>`. The flag is there because SwiftPM's own sandbox cannot run inside an already sandboxed shell.

## What a failing test means

| Where | A failure means | `check.sh` |
| --- | --- | --- |
| `Tests/<Module>Tests` | The app is wrong, or a rule was changed on purpose and its test was not. | stops |
| `ProcessLivenessTests`, `AXUIElementTests` | The same, but macOS may have changed and not our code: these two ask the real system. | stops |
| `Tests/ToolingTests` | A probe, the preview or a render is wrong. None of them is in the shipped app. | warns and goes on |

A test of the app earns its place by failing for a reason no other test has. To see that it does, break the rule it names and run it. Delete a test that stays green, or fix it.

The galleries in `ToolingTests` (`*RenderGallery`) are tools that run as tests, because only the test build can reach the views. They are skipped unless `scripts/render.sh` or `scripts/gallery.sh` gives them a folder to write to.

## Tiers

Use the lowest tier that can prove the claim, and name the tier when you say that something works.

| Tier | What it proves | Touches the live session? |
| --- | --- | --- |
| **T0 Compiler** | Strict concurrency, lint, warnings as errors. | No |
| **T1 Pure logic** | Every decision: where a snap goes, what a key does, which windows are listed, which shortcuts clash. Plain values in, a result out. | No |
| **T2 Simulated desktop** | A made-up desktop plays events to the window tracking in many orders: a window appears, an app hangs, the Space changes halfway. | No |
| **T3 Offscreen render** | How a view looks, drawn to a picture with no window on screen, light and dark. `AppWindowsPresenterTests` is the one exception: its panel is on screen, far outside every display. | No |
| **T4 Live but polite** | Real macOS, touching only a window of our own: moved by the calls a feature makes, and read back through Accessibility and the window server. | A window may show while nobody is using the Mac. Keyboard and pointer are left alone. |
| **T5 Hands-on** | Real keys, real changes of focus, Mission Control, trackpad swipes, the pointer on the Dock. | Yes |

Rules for T4 and T5:

- **T5 needs a reason.** Use it only for what T1 to T4 cannot show. The script says why.
- **T5 is started by the owner,** who is first told what will happen and how long it takes. Gather what needs it into one short run.
- **No faked key presses below T5.** Split "this key does that" in two: which action a key means is a pure function (T1), and what the action does is shown by a probe that makes the same calls (T4).
- **Start the app with `open`,** never by its binary: macOS judges a permission by the process that did the launching. See `research/permissions.md`.
- **Automated tests never read or write real settings.** A probe may read the app's settings and never writes them.

What has no test below T5: that a key press reaches the app, that a Space really switches, the swipe on a real trackpad, and a hover on the Dock. A display with no hardware is no way around it so far: see `research/testing-facts.md` "A virtual display".

## Start with the record of everyday use

`scripts/report.py [--since 24h] [--lines]` tells how the installed app has been doing. Read it before any probe: it answers from hundreds of real presses, drags and picks, and it disturbs nobody.

The app writes one line to the log for each snap, opening of the switcher, Space switch and Dock preview, once it is over: what was asked, what came of it, how long it took (`AppShell`, `Outcomes/`). Event taps that macOS switched off and stalls of the main thread over 100 ms are gathered into a line every ten seconds. A line holds bundle IDs, window numbers, frames and times, and never a window title or a typed key. A press that a newer one replaced before it began writes no line, and neither does a pointer that only passed over the Dock.

Window tracking checks itself too. Each full rescan (when the switcher opens, on wake and on unlock) compares what the model holds with what the window server says (`RescanAudit`). A fault is `missed` (a window the rescan had to add, and that no earlier one had asked for), `gone`, `frame`, `onScreen` or `space`, and its line lists the events that led up to it.

A probe is for what the record cannot show: a window that resists in a certain way, a new version of macOS, a feature that is not in the installed app yet.

To read the log itself, give the full path, because `log` is also a zsh builtin:

```
/usr/bin/log show --last 5m --info --predicate 'subsystem == "com.yukisaitoo.Glazier"' --style compact
```

Nearly all lines of the window tracking (category `windows`) are debug lines, which macOS keeps only while something listens. Start `/usr/bin/log stream --level debug` with the same predicate before the run.

## Scripts

What a script shows, needs and asks of the person is in the comment at its top. Read that before running it.

| Script | What it is for | Shows or disturbs |
| --- | --- | --- |
| `build.sh` | Build and sign the app at `build/Glazier.app`. With `--test`, the test copy at `build/test/Glazier.app`: the app with the probes and the preview compiled in. | nothing |
| `render.sh <dir>` | Write every offscreen render as a PNG. | nothing |
| `gallery.sh` | Draw every preview scenario on one page, `build/gallery/index.html`. | nothing. With `--captures`, the settings window for 8 seconds |
| `icon.sh Resources` | Draw the app icon as macOS shows it. | nothing |
| `doctor.sh` | T4. Permissions, every private API, event taps, and whether window tracking agrees with macOS. For after a macOS update. | macOS's recording indicator. `--key-tap` may bring a permission prompt: ask first |
| `probe-permissions.sh` | T4. Which permissions the app holds. | nothing. `--request` shows macOS's prompts |
| `probe-desktop-model.sh` | T4. What is tracked beside what macOS lists. | nothing |
| `probe-switcher-list.sh` | T4. The list the switcher would show, and what it leaves out. | nothing |
| `probe-picture-times.sh` | T4. How long pictures of windows take to land. | macOS's recording indicator |
| `probe-window-watch.sh` | T4. A picture each time a window's contents change, while the owner does something to it. | macOS's recording indicator |
| `probe-snap.sh` | T4. Snap a made-up window to every layout, also one that resists. | one window, 2 seconds |
| `probe-window-move.sh` | T4. Move, resize and capture a made-up window. | one window, 1 second |
| `probe-settings-window.sh` | T4. Capture the real settings window and its layers. | one window, 1 second |
| `probe-space-number.sh` | T4. Show and capture the Space number. | the number, 2 seconds |
| `probe-command-tab.sh` | T4. That macOS gets Command Tab back however Glazier ends. | **ask first:** switches macOS's Command Tab off |
| `probe-switcher-keys.sh` | T5. The real switcher on real keys. | **ask first:** the same, for 30 seconds |
| `probe-dock-hover.sh` | T5. What the Dock says of a hover. | nothing. The owner moves the pointer |
| `probe-settings-focus.sh` | T5. The settings window as the active window, through Mission Control. | **the owner starts it:** a window in front that takes the keyboard, 20 seconds |
| `probe-virtual-display.sh` | A display with no hardware. | **ask first:** changes the screen's resolution |

Two more have no script. Run `scripts/build.sh --test` first, or an old test copy answers:

- **The preview,** T5: `open -n "build/test/Glazier.app" --args --preview`. The app's real windows and menu on made-up data, with a picker of scenarios. It starts no hotkeys or taps and saves nothing. It brings windows forward, so the owner starts it.
- **The outline of another app's window,** T4, read-only, for measuring how a system app is laid out: `open -n -g -W "build/test/Glazier.app" --args --probe accessibility-outline --pid <pid> --depth 5 --out <file>`. It writes the role and frame of each element of the app's first window, which must be on screen. It reads the first 12 children of an element, and `omittedChildren` says how many more there are.

### The test copy and its results

The test copy has the app's bundle ID, so that it sees the app's settings and permissions, and runs beside the app in use. It refuses to start without `--probe` or `--preview`.

`probe-snap.sh`, `probe-window-move.sh`, `probe-settings-window.sh`, `probe-space-number.sh` and `gallery.sh --captures` show their window only once there has been no input for 20 seconds, no app is in full screen and the screen is not locked (`AwayPolicy`). The other scripts that show something do not wait: the owner starts them or has agreed to that run. It gives up after ten minutes. At the first input its window goes and the run counts for nothing.

Each run writes `build/probe/<probe>/<date and time>.json`, and the last ten are kept. `run` in it holds the commit (`-dirty` with uncommitted changes), the macOS version, the arguments and what else changed on the desktop meanwhile, the owner's own doings included. With `run.inconclusive` the run answers nothing.
