# How Glazier is verified

The aim: prove behaviour without taking over the keyboard, the pointer or the screen of the person using the Mac. Hands-on runs are a last resort.

The lever is design, not tooling. Decisions live in pure code that takes plain values and returns effects. System calls sit at a thin edge. So most behaviour can be proven with no live desktop.

## Commands

| Command | What it does | Time |
| --- | --- | --- |
| `scripts/check.sh` | Build with warnings as errors, once for the tests and once as the app ships, lint, check that what the docs and comments name exists, run the tests. A failing test of the tooling (`Tests/ToolingTests`) only warns. Run before every commit. | about 20 seconds, a minute or two after a large change |
| `swift test --disable-sandbox` | Tests only. | seconds |
| `swift test --disable-sandbox --filter <Name>` | One test or suite. | seconds |
| `scripts/build.sh` | Build, bundle and sign the app at `build/Glazier.app`. With `--test`, the test copy at `build/test/Glazier.app`: the same app, same bundle ID, with the probes and the preview compiled in. It only runs with `--probe` or `--preview`. The scripts below build it themselves. | under a minute |
| `scripts/report.py [--since 24h] [--lines]` | Reads what the installed app wrote about everyday use: one line for each snap, opening of the switcher, Space switch and Dock preview, with times and how it ended, then event taps macOS switched off, stalls of the main thread, what window tracking had wrong, warnings, errors and crashes. It builds, starts and shows nothing, and keeps the lines in `build/field` for 30 days or 20 MB. Lines of the test copy are left out. | seconds |
| `scripts/render.sh <dir>` | Write the offscreen UI renders as PNGs into a folder, for visual review. With `GLAZIER_RENDER_CONTRAST=1`, the settings pages and onboarding are drawn with increased contrast. | seconds |
| `scripts/gallery.sh` | T3. Draw every preview scenario offscreen, light and dark, and write `build/gallery/index.html`. Shows no windows. With `--captures`, also T4: the test copy of the app shows the real settings window behind every other window and captures each page in both appearances. | under a minute. With `--captures`, the window is up for about 8 seconds |
| `open -n "build/test/Glazier.app" --args --preview` | T5, by the owner. The test copy of the app shows the app's real windows and menu on made-up data, with a picker that puts them into each scenario. It starts no hotkeys, taps or permission tracking and saves nothing. It brings windows forward, so the owner starts it. Close the picker to quit. | until quit |
| `scripts/icon.sh Resources` | Draw the app icon to PNGs in `build/icon` as macOS shows it, light and dark. Shows no windows. | seconds |
| `scripts/probe-permissions.sh` | Print which permissions the app holds. `--request` makes macOS show its prompts. | seconds and the build |
| `scripts/probe-virtual-display.sh` | **Disruptive.** Adds a virtual display for about 10 seconds. The built-in screen's resolution changes while it is attached. Ask first. | about 20 seconds |
| `scripts/doctor.sh` | T4. The test copy of the app reads its permissions, calls the private APIs that only read and checks that the ones that change something exist, creates and removes one event tap that sees no keyboard or pointer input, reads the Dock's row of icons through Accessibility, reads whether macOS answers Command Tab, starts window tracking and compares it with macOS, checks the list the switcher would show, takes a picture of each window twice to see how long that takes, and prints a report. A check is `passed`, `failed`, `inconclusive` when there was nothing to try it on, or `information`. Changes nothing, shows nothing. With `--key-tap` it also listens to the keyboard for a moment, which may make macOS show a permission prompt: ask first. | about 10 seconds |
| `open -n -g -W "build/test/Glazier.app" --args --probe accessibility-outline --pid <pid> --depth 5 --out <file>` | T4, read-only. Writes the role and frame of each element in another app's first window, read through Accessibility. For measuring how a system app lays its window out. Of an element's children it reads the first 12, and `omittedChildren` says how many more there are. The other app's window must be on screen: one that is closed or hidden is not listed. | seconds |
| `scripts/probe-settings-window.sh [page]` | T4. The test copy of the app shows the real settings window behind every other window for about a second, captures it, writes its layers out as text (how each is composited) and quits. It does not become the front app. | about 5 seconds |
| `scripts/probe-space-number.sh` | T4. The test copy of the app shows the real Space number box for about two seconds, captures it and reports its frame, level and whether focus changed. The box is in front of every window, in the middle of the screen the pointer is on. No Space is switched. | about 4 seconds |
| `scripts/probe-window-watch.sh [bundle id] [seconds]` | T4. The test copy of the app watches the largest window of a running app (by default the running app's) and keeps a picture each time what the window draws changes, beside its result. It shows nothing. For a fault that only shows while the owner does something to the window, such as opening Mission Control: they do it while the watch runs. | as long as asked, 12 seconds by default |
| `scripts/probe-settings-focus.sh [seconds]` | T5, by the owner. The test copy of the app shows the real settings window in front, on made-up data, and takes focus. For 20 seconds it writes down when the app is active and the window key, when Mission Control is up, every change to the window's layers, and a picture of the screen where the sidebar is each time that piece of the screen changes, beside its result. The owner opens and closes Mission Control between its two beeps. It is the only check that sees the window's active look. | 20 seconds and the build |
| `scripts/probe-desktop-model.sh` | T4. The test copy of the app starts window tracking, waits for its first inventory, and writes what it tracks next to what macOS lists, with a verdict. It moves nothing and shows nothing. It reads other apps through Accessibility. `scripts/doctor.sh` runs the same comparison as its last check. | about 5 seconds |
| `scripts/probe-switcher-list.sh` | T4. The test copy of the app starts window tracking and writes the list the window switcher would show now, in its order, with the window the selection would start on, what the list leaves out and why, and any ordinary window on screen that it misses. It shows nothing and moves nothing. The file it writes holds the titles of the open windows. | about 10 seconds |
| `scripts/probe-picture-times.sh` | T4. The test copy of the app starts window tracking, asks for fresh pictures of each app's windows as a Dock preview does, three times over, and writes how long each took to land and which never did. It shows nothing and moves nothing. | a few seconds for each app |
| `scripts/probe-window-move.sh` | T4. The test copy of the app moves, resizes and captures a fixture window and reports whether focus changed. One small window opens at the back for about a second. | a few seconds |
| `scripts/probe-dock-hover.sh [seconds]` | T5, by the owner. The test copy of the app watches the Dock's row of icons through Accessibility for 25 seconds. The owner rests the pointer on Dock icons between its two beeps. It writes each hover the Dock reported with the icon it named, what two other ways of reading a hover saw, and a verdict. It shows nothing and clicks nothing. | 25 seconds and the build |
| `scripts/probe-command-tab.sh` | T4, and only with the owner's go-ahead for that run: it switches macOS's Command Tab off for about a second, three times. Short-lived test copies of the app take Command Tab and end the ordinary way and by SIGTERM, and with `--with-crash` by a crash on purpose, which may bring up macOS's crash window. After each it reads whether macOS answers Command Tab again, and switches it back on at the end if a step left it off. It refuses to start while Command Tab is already off. | about 15 seconds |
| `scripts/probe-switcher-keys.sh [seconds]` | T5, by the owner. The test copy of the app runs the real window switcher for 30 seconds, with Command Tab taken from macOS, and writes out what its keys heard and decided: the first half with the panel set to stay open, the second, after a double beep, with letting go set to pick. The panel comes up over everything with the real windows, and picking one brings it forward. macOS's own app switcher must not appear. Command Tab is given back at the end. | 30 seconds and the build |
| `scripts/probe-snap.sh` | T4. The test copy of the app starts window tracking and writes a plain frame to a fixture window through `Desktop.act(on:)`: once, then five times at once. Then it snaps the window to each layout as the feature does, the left half four times over. It reports where the window ended according to Accessibility, the window server and the model, whether the front app or the window's place in the stack changed, and how many of the engine's log lines each step caused. Its arguments go to the fixture: `--min-size 900x300`, `--fixed-size` or `--cell-size 9x17` make the window one that resists. One window opens at the back for about two seconds and ends as large as the screen. The log is kept beside the result. | about 7 seconds |

Window tracking logs under the category `windows`. Its debug lines, which are nearly all of them, are only kept while something is listening: start `/usr/bin/log stream --level debug --predicate 'subsystem == "com.yukisaitoo.Glazier" AND category == "windows"'` before the run.

The app and its test copy log under the one bundle ID. To read the last few minutes: `/usr/bin/log show --last 5m --info --predicate 'subsystem == "com.yukisaitoo.Glazier"' --style compact`. Give the full path, because `log` is also a zsh builtin.

`--disable-sandbox` is there because SwiftPM's own sandbox cannot nest inside an already sandboxed shell.

## The record of everyday use

The installed app writes one line to the log for each thing the user did, once it is over and, for a snap or a pick, half a second after: what was asked, what came of it, how long it took (`AppShell`, `Outcomes/`). Read it with `scripts/report.py` before anything else. It answers from hundreds of real presses, drags and picks what a probe answers from a few staged ones, and it disturbs nobody.

A line holds app bundle IDs, window numbers, frames and times. It never holds a window title or which key was typed. A press that a newer one for the same window replaced before it began writes no line, and neither does a pointer that only passed over the Dock. Event taps that macOS switched off and turns of the main thread longer than 100 ms are gathered into one line per ten seconds.

Window tracking checks itself as well. Each full rescan, which runs at every opening of the switcher, on wake and on unlock, compares what the model holds with what the window server answers (`RescanAudit`), and a window the model had wrong gets a line with the events that led up to it. The report lists them. A fault is `missed` (a window the rescan had to add, and that no earlier one had asked for), `gone`, `frame`, `onScreen` or `space`. It corrects nothing by itself.

A probe is for what the record cannot show: a window that resists in a certain way, a new version of macOS, a feature that is not in the installed app yet.

## Results of a probe

Each run writes `build/probe/<probe>/<date and time>.json`, and the last ten of each probe are kept. Beside the probe's own fields, `run` holds the commit (`-dirty` with uncommitted changes), the macOS version, the arguments, how long the probe's window was up, and what changed on the desktop during the run, the owner's own doings included. When `run.inconclusive` is there the run answers nothing.

A probe that shows a window (`probe-snap`, `probe-window-move`, `probe-settings-window`, `probe-space-number`, `gallery --captures`) waits until there has been no input for 20 seconds, no app is in full screen and the screen is not locked (`AwayPolicy`). It gives up after ten minutes. At the first input its window goes and the run is inconclusive.

## Tiers

Use the lowest tier that can prove the claim.

| Tier | What it proves | Touches the live session? |
| --- | --- | --- |
| **T0 Compiler** | Strict concurrency, lint, warnings as errors. | No |
| **T1 Pure logic** | Snap geometry on fake displays, repeat-press cycling, switcher ordering and filtering, space index maths, hotkey matching and conflict detection, settings saved and read back, with a value of the wrong type reading as the default, permission flow. | No |
| **T2 Simulated desktop** | A fake desktop replays scripted and recorded event traces in every ordering: a window appears, an app hangs, the Space changes mid-action. Proves the trackers and coordinators. | No |
| **T3 Offscreen render** | Settings panes, switcher panel, snap preview and space number box drawn to PNG with no window on screen. Light and dark. `AppWindowsPresenterTests` puts its panel on screen for real, far outside every display. The settings pages and onboarding also with increased contrast. | No |
| **T4 Live but polite** | Real window server, touching only what the test owns: a fixture app with its own windows, moved by a probe through the same calls a feature makes. Results are read back through Accessibility and capture by window ID. Includes `doctor`, which checks every private API and changes nothing. | Windows may appear, while nobody is using the Mac. Keyboard and pointer are untouched. |
| **T5 Hands-on** | Real key presses through the tap, real focus changes, Mission Control, trackpad gestures, Dock hover. | Yes |

## Rules

1. **Every claim names its tier.** Whoever says a thing works says what was verified and at which tier.
2. **T5 needs a reason.** A behaviour may only be verified at T5 when T1 to T4 cannot cover it, and the script that does it says why.
3. **T5 is batched and announced.** One short scripted run at a milestone. The person is told first what it will do and how long it takes, and starts it themselves.
4. **No fake keystrokes below T5.** "Key press leads to action" is split in two: key to action is a pure function (T1), and action to effect is shown by a probe that makes the same calls (T4). T5 only proves that macOS delivers the key to the tap.
5. **The test copy shares the app's identity.** `scripts/build.sh --test` builds it with the app's bundle ID, so a probe sees the app's settings and permissions and runs beside the app in use. A probe may read the settings and never writes them. The test copy refuses to start without `--probe` or `--preview`. Automated tests never read or write the app's settings or those of the three source apps.
6. **Launch through `open`.** A permission grant is judged on the launching process (see `research/permissions.md`).
7. **A research entry is only `VERIFIED` when it names the test or command.**

## How each kind of thing is tested

| Thing | Tier | How |
| --- | --- | --- |
| Frame maths for a snap | T1 | Plain rects and value-type displays in, rect out. Settings passed in as a struct. |
| What a repeated shortcut does | T1 | Last action and count in, next layout out. |
| Which window the switcher shows and in what order | T1, T2 | AltTab's reducer tests and simulator, carried over. |
| Hotkey conflicts | T1 | Registry is a pure table. |
| A settings pane's look | T3 | `OffscreenRenderer` in `TestSupport`. Each state worth seeing is a `PreviewScenario`, and `ScenarioRenderGallery` draws them all. |
| What a click does in a state that is hard to reach for real | T1 for the decision (`PreviewStateTests`), T5 in the preview for the look. |
| The switcher panel's look and layout | T1 for layout numbers, T3 for the picture. |
| A snap actually moves a real window | T4 | Fixture window, `scripts/probe-snap.sh`, read the frame back. |
| A Space switch actually happens | T5 for now. T4 only if the virtual display becomes usable. |
| A key press reaches the app | T5 | |
| Trackpad swipe override | T5 | A faked swipe is exactly what the tap is built to ignore. |
| Dock hover previews | T5 | Needs the real pointer over the Dock. |

## What came with the source apps

- **AltTab:** about 1,160 pure tests and a scenario simulator (`TestInteractionModel`, `TestScenarioSimulator`, `RealWorldScenariosTests`) that replays event orderings, including traces captured from a real Mac. None touch the session. The ones for the code Glazier carries are in `Tests/WindowTrackingTests` and, for the panels' layout, Dock previews and quitting, in `Tests/SwitcherTests`. Its snapshot mode is the hands-off tool this project replaces with T3.
- **Rectangle:** about 817 tests, but they run inside the app and read real settings and real screens. The maths Glazier has is ported so it takes settings and displays as values, with tests written against that.
- **ISS:** four small pure suites. What Glazier carries of them is in `Tests/SpaceSwitchCoreTests`.

## Questions about the tiers

Each is answered in a research entry.

| # | Question | Decides |
| --- | --- | --- |
| 1 | Can a virtual display host the fixture windows and its own Spaces? | Yes, but not politely, see `research/testing-facts.md`. Windows can be placed, moved and captured there, and it gets its own Spaces. But attaching it changes the built-in screen's resolution, and full screen there takes keyboard focus. Until the resolution change is solved it is not a T4 tool, and a Space switch is T5. |
| 2 | Can Accessibility move a window, and can it be captured by ID, without it taking focus? | Yes to both, see `research/testing-facts.md`. A capture's pixels are in the display's colour space, so tests must not compare a captured colour with a drawn one. |
| 3 | Do offscreen renders match what appears on screen? | Answered for SwiftUI and plain AppKit views, and for the switcher's panel: its tiles, which are plain layers, draw, and its glass draws as a flat fill. See `research/testing-facts.md`. |
| 4 | Only if 1 fails: can a macOS virtual machine host T5 on this Mac? | Whether T5 ever touches the real session. |
