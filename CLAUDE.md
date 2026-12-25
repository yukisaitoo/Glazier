# Glazier

One menu bar app for macOS 27 that snaps windows, switches windows and switches Spaces instantly. Built from AltTab, Rectangle and InstantSpaceSwitcher. GPL-3.0.

## Commands

- `scripts/check.sh`: build, lint, check the docs, test. Run before every commit. A failure in `ToolingTests` only warns, but fix it.
- `scripts/build.sh`: build and sign the app at `build/Glazier.app`. Start it with `open`, never by running the binary. `--test` builds the test copy, which only runs with `--probe` or `--preview`.
- `scripts/report.py`: how the installed app has done in everyday use. Starts nothing and shows nothing. Read it first in any investigation, before a probe.
- `scripts/render.sh <dir>` and `scripts/gallery.sh`: draw the UI offscreen, for review. A new state worth looking at is a new entry in `PreviewScenario.all`.
- `scripts/doctor.sh`: read-only report on permissions, private APIs, event taps and window tracking. Run it after a macOS update.
- `scripts/probe-*.sh`: live checks by the test copy, beside the app in use. `docs/testing.md` lists them. Read the comment at a script's top before running it.
- The app icon is `Resources/AppIcon.icon`: edit its SVG layers and `icon.json` by hand, and look at it with `scripts/icon.sh Resources`.
- There is no Xcode project: don't open Xcode to develop. It must be installed all the same, for the tools inside it.

### What may touch the owner's screen

- Never take over the keyboard, pointer or screen without saying so first and letting the owner start it. The owner also starts the preview, which brings windows forward, and the hands-on probe (`probe-switcher-keys.sh`).
- Two probes (`probe-snap.sh`, `probe-settings-window.sh`) and `gallery.sh --captures` put a window on screen only once nobody has used the Mac for 20 seconds, and stop when somebody comes back. They need no go-ahead, but say in chat which one will run, what will show and for how long, before it runs, and say when it is over.
- Never without the owner's go-ahead for that run: `probe-command-tab.sh` and `probe-switcher-keys.sh`, which switch macOS's Command Tab off while they run, and `doctor.sh --key-tap`, which may bring up a permission prompt.
- A probe may read the app's settings and never writes them.

## Where things are

- `docs/architecture.md`: the modules and the two rules (pure decisions, one owner for shared things).
- `docs/testing.md`: the test tiers, what a failure means, and every script. Use the lowest tier that proves the claim.
- `docs/window-tracking/`: how the engine tells windows, focus and Spaces apart. Read the topic's file before you change `WindowTracking`.
- `docs/research/`: facts about macOS the code depends on. Read the relevant file before touching a private API, Accessibility or an event tap.
- `docs/decisions.md`: the choices that are not obvious from the code, each with its reason.
- `docs/design.md`: how the UI should look and read.
- `docs/parity.md`: which features of the three source apps are in Glazier and which are not.
- `docs/upstream.md`: the commits Glazier started from, and which modules hold code from which project.

## Code

- All code here is Glazier's own, whichever project it came from. Rename, move, restructure or delete it freely. Never keep a name, a shape or a file to stay close to AltTab, Rectangle or InstantSpaceSwitcher, and never count drifting from them as a cost. What is still owed to them is credit: see "Identity".
- Swift 6 mode, strict concurrency, warnings are errors. 4-space indent. `WindowTracking` is the exception, in Swift 5 mode and not linted. The comment rules hold there as everywhere. Only `DesktopModel` imports it.
- SwiftUI for Settings and onboarding. AppKit for everything else. No Interface Builder.
- Put decision logic in pure code that takes plain values and returns a result or a list of effects. Test it in a sibling test file. System calls go in a thin shell around it.
- Shared things have one owner. Ask `DesktopModel` for windows and Spaces, and `Input` for hotkeys and event taps. A feature never registers a hotkey, creates a tap or subscribes to window events itself. Private symbols are declared only in `PrivateAPI`. One exception: code on the event tap's thread may read the window server directly, because waiting for the main thread would make input lag. See `docs/architecture.md`.
- Favour low latency. Reuse objects. Use observer APIs, don't poll. Nothing on the main thread waits on another app.
- Handle a rare case only once `scripts/report.py` or the owner has seen it. A fault found only by review or simulation is told to the owner and not fixed, unless it can lose the user's work or leave the keyboard or the pointer stuck.
- Aim for compact code. Use guard clauses to keep the happy path unindented. Don't separate groups of statements inside a method with blank lines: if a block needs a comment to be followable, make it a named method. Don't wrap a single call in a one-caller helper.
- Folders group files that change together.

## Naming

- A file is named for the main type in it. Its tests are `<Type>Tests.swift`.
- A type is named for what it is or decides, never for how it is built or tested. No project prefix.
- Pure decision code ends in `Layout` (sizes and positions), `Policy` (whether, when or how often) or `Resolver` (works out an answer from facts), unless a more exact noun exists.
- Apple's types keep Apple's spelling (`AXUIElement`, `CGSSpaceID`). Our own types write the abbreviation as a word: `Ax`, `Ws`, `Cgs`.
- "Focus" means bringing a window forward. The highlighted tile is "selected". "Space" with a capital is Apple's virtual desktop.

## Comments and docs

The general comment rules are in the user-level instructions. In this repo each rule has one home:

- **About one function:** a comment there, however long it has to be. No doc repeats it.
- **Across functions, a measurement, or something that was tried and does not work:** a doc. The code has one line that states the rule and names the section, as `docs/research/input.md "Carbon hotkeys share one ID space"`. The line must make sense alone. `scripts/check-docs.py` checks that the section exists.

A fact about macOS goes in `docs/research/`, in the same commit as the code that needs it and in the form `docs/research/README.md` gives. Be exact about how it was checked: `By test` only when that test fails once the fact stops being true, `By hand` only with the command or the steps. Prefer measured evidence over recollection.

## Tests

- New tests use Swift Testing. Tests carried over from AltTab stay XCTest.
- A new test must fail when the rule it is named for is broken. Break the rule once to see it.
- Tests of the probes, the preview and the renders go in `Tests/ToolingTests`.
- A UI change comes with an offscreen render, and the renders are looked at before and after.
- Tests never read or write real settings.

## Identity

- Bundle ID `com.yukisaitoo.Glazier`. Signed with the `Local Self-Signed` certificate, hardened runtime, no sandbox, not notarized.
- Code carried over from another project stays in the modules `docs/upstream.md` names for it. Update that list when a port adds a module, and keep `NOTICES.md` current. Don't record single files or commits.
- No file in the repo holds an absolute path.
