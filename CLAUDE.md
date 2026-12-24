# Glazier

One menu bar app for macOS 27 that snaps windows, switches windows and switches Spaces instantly. Built from AltTab, Rectangle and InstantSpaceSwitcher. GPL-3.0.

## Commands

- `scripts/check.sh`: build, lint, test. Run before every commit.
- `scripts/build.sh`: build and sign the app at `build/Glazier.app`. Start it with `open`, never by running the binary. With `--test` it builds the test copy at `build/test/Glazier.app`: the app with the probes and the preview compiled in, under the app's bundle ID, settings and permissions. The test copy only runs with `--probe` or `--preview`, and the scripts that need it build it.
- `scripts/report.py`: how the installed app has done in everyday use: each snap, switcher opening, Space switch and Dock preview with how it ended, stalls, what window tracking had wrong, warnings, crashes. Starts nothing and shows nothing. Read it first in any investigation, before a probe.
- `scripts/render.sh <dir>`: write offscreen UI renders as PNGs for review.
- `scripts/gallery.sh`: draw every preview scenario offscreen and write `build/gallery/index.html`. With `--captures` it also captures the real settings window, which sits behind the other windows: the rule for probes that show a window holds.
- `scripts/build.sh --test`, then `open -n "build/test/Glazier.app" --args --preview`: the real windows on made-up data, with a scenario picker. It brings windows forward, so the owner starts it. A new state worth looking at is a new entry in `PreviewScenario.all`.
- `scripts/icon.sh Resources`: draw the app icon to PNGs in `build/icon` as macOS shows it. The icon is `Resources/AppIcon.icon`: edit its SVG layers and `icon.json` by hand.
- `scripts/doctor.sh`: read-only report on permissions, private APIs, event taps and whether window tracking agrees with macOS. Run it after a macOS update. Never add `--key-tap` without the owner's go-ahead: macOS may show a permission prompt.
- `scripts/probe-*.sh`: live checks run by the test copy (`--probe`), beside the app in use. A probe may read the app's settings and never writes them. Every result says which commit and macOS it is from and what changed on the desktop meanwhile. A probe that puts a window on screen waits until nobody has used the Mac for 20 seconds and stops when somebody comes back. It needs no go-ahead, but say in chat which one will run, what will show and for how long, before it runs, and say when it is over. `probe-virtual-display.sh` changes the screen resolution while it runs: never run it without the owner's go-ahead for that run. The same holds for `probe-command-tab.sh` and `probe-switcher-keys.sh`, which switch macOS's Command Tab off while they run.
- Don't open Xcode to develop. There is no Xcode project. Xcode must be installed all the same: `scripts/build.sh` and `scripts/icon.sh` use tools that ship inside it.

## Where things are

- `docs/architecture.md`: modules and the two rules (pure decisions, one owner for shared things).
- `docs/testing.md`: the test tiers. Use the lowest tier that proves the claim. Never take over the keyboard, pointer or screen without saying so first and letting the owner start it.
- `docs/research/`: facts about macOS the code depends on. Read the relevant file before touching a private API, Accessibility or an event tap.
- `docs/design.md`: how the UI should look and read.
- `docs/upstream.md`: where code came from.
- `docs/parity.md`: which features of the three source apps are in Glazier and which are not.
- `docs/decisions.md`: the choices that are not obvious from the code, each with its reason.

## Code

- Swift 6 mode, strict concurrency, warnings are errors. 4-space indent. `WindowTracking` is the exception: it came from AltTab and is Glazier's own code now, in Swift 5 mode and not linted. The comment rules hold there as everywhere. A later AltTab fix is ported by hand. Only `DesktopModel` imports it.
- SwiftUI for Settings and onboarding. AppKit for everything else. No Interface Builder.
- Put decision logic in pure code that takes plain values and returns a result or a list of effects. Test it in a sibling test file. System calls go in a thin shell around it.
- Shared things have one owner. Ask `DesktopModel` for windows and Spaces, and `Input` for hotkeys and event taps. A feature never registers a hotkey, creates a tap or subscribes to window events itself. Private symbols are declared only in `PrivateAPI`. One exception: code on the event tap's thread may read the window server directly, because waiting for the main thread would make input lag. See `docs/architecture.md`.
- Favour low latency. Reuse objects. Use observer APIs, don't poll. Nothing on the main thread waits on another app.
- Aim for compact code. Use guard clauses to keep the happy path unindented. Don't separate groups of statements inside a method with blank lines: if a block needs a comment to be followable, make it a named method. Don't wrap a single call in a one-caller helper.
- Folders group files that change together.

## Naming

- A file is named for the main type in it. Its tests are `<Type>Tests.swift`.
- A type is named for what it is or decides, never for how it is built or tested. No project prefix.
- Pure decision code ends in `Layout` (sizes and positions), `Policy` (whether, when or how often) or `Resolver` (works out an answer from facts), unless a more exact noun exists.
- Apple's types keep Apple's spelling (`AXUIElement`, `CGSSpaceID`). Our own types write the abbreviation as a word: `Ax`, `Ws`, `Cgs`.
- "Focus" means bringing a window forward. The highlighted tile is "selected". "Space" with a capital is Apple's virtual desktop.

## Comments and research notes

The general comment rules are in the user-level instructions. In this repo:

- A fact about macOS gets a one-line comment stating the rule, plus the name of its entry in `docs/research/`. The comment must make sense alone. The entry holds the evidence and how it was verified.
- When you learn such a fact, write the entry in the same commit. Use the template in `docs/research/README.md`. Be exact about its status: do not write `VERIFIED` unless a named test or a stated command showed it.
- Prefer measured evidence over recollection.

## Tests

- New tests use Swift Testing. Tests carried over from AltTab stay XCTest.
- A UI change comes with an offscreen render test, and the renders are looked at before and after.
- Tests never read or write real settings.

## Identity

- Bundle ID `com.yukisaitoo.Glazier`. Signed with the `Local Self-Signed` certificate, hardened runtime, no sandbox, not notarized.
- Code carried over from AltTab stays inside `WindowTracking`, `ExceptionCatcher`, `DesktopModel`, `Switcher` and `Permissions`. Code carried over from Rectangle stays inside `Snapping`. Code written fresh after an upstream's behaviour may sit in another module, and code from InstantSpaceSwitcher has no one home: the rule under the table in `docs/upstream.md` names the modules. Record every port in `docs/upstream.md` and keep `NOTICES.md` current.
- No file in the repo holds an absolute path.
