# Architecture

Glazier is one menu bar app that does three jobs on one shared model of the desktop: window snapping, window switching and instant Space switching.

## Modules

All code lives in one Swift package. Of the app's own modules, each may use the ones below it in this list and none above. `Package.swift` has the exact dependencies.

**The app**

| Module | What it owns |
| --- | --- |
| `Glazier` | `main`, and nothing else. |
| `AppShell` | Start-up (permissions first, then the features), the menu bar item, quitting, and the wiring between features. Also the record of everyday use (`Outcomes/`) and, in debug builds only, the probes and the preview. |
| `SettingsUI` | The settings window, in SwiftUI. It reads and writes no setting itself: `AppShell` fills its model and carries out what it asks for. |

**The features**

| Module | What it owns |
| --- | --- |
| `Switcher` | The window switcher: its list, its keys, its panel (`Panel/`) and the mouse on it (`Pointer/`). It also takes Command Tab from macOS and gives it back. The Dock previews (`Dock/`) are a feature of their own that runs with the switcher off: they live here for the tiles, the settings and the app exceptions they share. |
| `Snapping` | Snapping by shortcut and by dragging. `SnapRequest` and `FrameWriter` are the one procedure that reads, decides and writes. |
| `SpaceSwitching` | Instant Space switches, by key and by swipe, the jump to a picked window's Space, and the Space number. |
| `SpaceSwitchCore` | The C code that fakes the swipe. Its state has no lock: call it on the tap thread only. |

**What the features share**

| Module | What it owns |
| --- | --- |
| `Actions` | The list of user actions and the one dispatcher. A hotkey and a menu item end in the same call. A swipe, a window drag and a Dock preview go straight to their feature. |
| `Input` | The only hotkey registry and the only event taps. |
| `DesktopModel` | `Desktop`: the windows, Spaces and displays as plain values, changes to them, and `Desktop.act(on:)` to read and write one window. Also whether Mission Control is up. The only module that imports `WindowTracking`. |
| `WindowTracking` | The engine that knows every window and Space. It knows no feature: it speaks through the closures in `TrackingHooks`. See `docs/window-tracking/README.md`. |
| `Permissions` | The state of the two permissions, what follows when one changes, and the onboarding window. |
| `Settings` | Typed settings, and the shortcut value. |
| `PrivateAPI` | Every private symbol the app calls, declared once, in C. |
| `ExceptionCatcher` | Catches an Objective-C exception, which Swift cannot. |

**Tools, never linked into the app**

| Module | What it owns |
| --- | --- |
| `TestSupport` | The offscreen renderer and throwaway settings for tests. |
| `GlazierFixture` | A program with one plain window, for probes to move and capture. |
| `VirtualDisplayAPI` | Declarations for a display with no hardware. Used by `GlazierFixture`. |

## Two rules

1. **Decisions are pure. System calls are at the edge.** A feature works out what to do from plain values (rects, displays, settings, window lists) and returns effects. A thin shell runs them. Pure decision types end in `Layout`, `Policy` or `Resolver`. Where a feature needs the desktop, a small stand-in type (`SnapWindow`, `SwitcherDesktop`) lets a test stand a made-up one in.
2. **Shared things have one owner.** A feature asks `DesktopModel` for windows and Spaces and asks `Input` for keys and gestures. It never registers its own hotkey, creates its own tap, or asks the window server for notifications. The exception is code on the tap thread, which cannot ask the main-actor model: `DragTracker` and `SpaceSwitchCore` make their own one-off reads of the window server. They never subscribe to it.

The second rule is forced by macOS, not by taste. A second subscription to window events, for example, replaces the first one's without a word. See `research/windows.md` and `research/input.md`.

## One key press, end to end

```
key press
  -> Input: Carbon hotkey fires, registry reports its ID
  -> AppShell: turns the ID into an Action
  -> Actions: dispatcher logs the action and runs its handler
  -> feature module: pure code turns (action, desktop snapshot, settings) into effects
  -> feature shell: runs the effects through DesktopModel's schedulers
  -> DesktopModel: sees the result arrive as window server events
```

The dispatcher decides nothing. `AppShell` registers only the hotkeys of features that are on, and leaves Command Tab out while an app the exceptions name is in front. Each feature checks Mission Control itself, because the answer differs: snapping stops for every gesture, the switcher works under Show Desktop, and the Space shortcuts work inside Mission Control. A new action needs its own check.

## Threads

| Thread | Runs | Rule |
| --- | --- | --- |
| Main | AppKit, SwiftUI, model state | Nothing that waits on another app. |
| Input | Every event tap | Callbacks decide fast and hand work elsewhere. |
| Accessibility observers | One observer per app | Carried over from AltTab. |
| Schedulers | Accessibility and window server calls | Fixed lanes, a cap per app. Features reuse them and add no queues. |

A closure handed to an API that runs it on another thread is marked `@Sendable`. Without the mark, a closure written inside main-actor code counts as main-actor code, and Swift stops the app the moment another thread runs it. The compiler does not warn when the API takes a plain block.

Every module is in Swift 6 mode with strict concurrency but `WindowTracking`, which keeps Swift 5 mode: its threading is tuned by hand and measured. `DesktopModel` stands between it and the features, so the compiler checks what crosses.

Which project a module's code came from is in `upstream.md`.
