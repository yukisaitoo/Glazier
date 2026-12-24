# Architecture

Glazier is one menu bar app that does three jobs on one shared model of the desktop: window snapping, window switching and instant Space switching.

## Modules

All code lives in one Swift package. Dependencies point downward in this table.

| Module | Owns |
| --- | --- |
| `Glazier` (executable) | `main`. Nothing else. |
| `AppShell` | Start-up order (permissions first, then hotkeys), the menu bar item, a main menu that is never shown and only gives the windows their keys (`MainMenu`), quit handling, relaunch when Accessibility is lost, wiring hotkeys to the dispatcher (`HotkeyPlan` works out the table and the Shortcuts page's rows, `FeatureWiring.swift` starts Space switching, snapping, the switcher and the Dock previews, `SettingsWiring.swift` fills the settings window in and carries out its requests). The record of everyday use (`Outcomes/`): `OutcomeRecorder` hears from each feature how an action ended, through a closure the feature calls, looks again half a second later and writes one line to the log. In the test copy only, the `--probe` checks and the preview mode (`--preview`): the real windows on made-up data, driven by a `PreviewState` that no setting or macOS call stands behind. |
| `SettingsUI` | The SwiftUI settings window and its model, with a page per feature: Window Snapping, Window Switcher (with the app exceptions list) and Spaces. It reads and writes no setting itself: `AppShell` fills the model in and carries out what the window asks for. |
| `Switcher` | The window switcher: which windows it lists and in what order (`SwitcherListResolver`), the app exceptions and when one applies (`AppException`, `AppExceptionPolicy`), its settings (`SwitcherSettings`), what each key does (`SwitcherKeyPolicy`), and `WindowSwitcher`, which hears the keys and carries out what was decided: open, move, pick, close. `Panel/` is the panel: pure sizes and layouts (`SwitcherMetrics`, `TileLayout`, `TileGridLayout`, `TileRowResolver`), the selection (`SwitcherSelection`), which display (`SwitcherScreenResolver`), and the views (`SwitcherPanel`, `TileGridView`, tiles as layers), put together by `SwitcherPresenter`. `SwitcherDesktop` is what the switcher asks of the desktop, so a preview or a test can stand a made-up one in. It also owns macOS's switch for Command Tab (`SystemCommandTab`) and the handling of the signals that end the process (`ExitSignals`), which gives Command Tab back. `Pointer/` is the mouse while the panel is up, and `Dock/` is the Dock previews (`DockHoverPolicy` says when one shows and goes) with their panel: a feature of its own, which `AppShell` starts beside the switcher and which runs with the switcher off. They live here for the tiles, the settings and the app exceptions they share with it. Code derived from AltTab's switcher lives here. |
| `Snapping` | `Snapper` snaps a window to a layout through `Desktop.act(on:)`. Pure: the layouts as data, where a layout puts a window, what a repeated press does, and where a window that took another size goes. `SnapRequest` and `FrameWriter` are the one procedure that reads, decides and writes, against `SnapWindow`, which tests stand a made-up window in for. `Snapper.press` is what a shortcut does, and `SnapSettings` holds the feature's settings. Drag to snap: `DragTracker` reads the window server on the tap thread and `DragWatchPolicy` says from that whether a window is being dragged, `DragSnapPolicy` decides, and `DragSnapper` shows the preview and snaps on main. Code derived from Rectangle lives here. |
| `SpaceSwitching` | The Swift wrapper around the core and the gesture tap, and the Space number box: a pure policy and layout, and the panel that carries them out. It asks `DesktopModel` whether Mission Control or App Exposé is up, and tells it of each switch it posts. `SpaceSwitcher.jump` takes a display straight to a window's Space before the window is focused: `SpaceJumpResolver` decides whether and where to, `SpaceJumpPolicy` when it is over. `AppShell` puts it in front of the switcher's focus, so `Switcher` does not know of it. |
| `SpaceSwitchCore` | The C core that fakes the swipe, from InstantSpaceSwitcher. Its state is unlocked: every call that touches it is made on the tap thread, by `SpaceSwitching`. |
| `Actions` | The list of every user action and the one dispatcher. A hotkey and a menu item end in the same call. A trackpad swipe, a window drag and a Dock preview do not: they go straight to their feature. |
| `Input` | The only hotkey registry and the only event-tap service. A hotkey is one the user can change or a fixed one the app holds itself, and the registry reports a hotkey's key coming up as well as going down. `KeyMonitor` hears the keys that go to one of our own windows. |
| `DesktopModel` | `Desktop`: starts the tracking, answers with the windows and the Spaces as plain values and with the last focused window that is not ours, and tells listeners of changes. `Desktop.prepareToShow` is called before a list of windows is shown. Mission Control detection, from the AltTab fork. The displays as plain values, the one whose menu bar is lit, and each display's Spaces in order, read fresh from the window server (`DesktopSpaceRow`). `Desktop.act(on:)` runs a block off the main thread, on the tracking's scheduler, with the reads and writes it may make on one window (`WindowAccess`). The only module that imports `WindowTracking`. |
| `WindowTracking` | The window and Space tracking engine carried over from the AltTab fork, in Swift 5 mode, and Glazier's own code since: window state, Space state, window server notifications, Accessibility observers and the call schedulers. It checks itself against every full rescan and logs what it had wrong (`RescanAudit`). It knows no feature. What it has to say to one goes through the closures in `TrackingHooks`, which `TrackingEngine.start` turns into the changes `DesktopModel` listens for. |
| `ExceptionCatcher` | Objective-C. Runs a block and catches an Objective-C exception it raises, which Swift cannot. |
| `Permissions` | The permission flow, what to do when a permission changes, the one owner of permission state, and the onboarding window. Onboarding lives here and not in `SettingsUI` because it follows AltTab's. |
| `Settings` | Typed settings under prefixed keys, and the shortcut value type. |
| `PrivateAPI` | Every private symbol the app calls, declared once, in a C header. The few that are looked up by name at run time (the permission daemon's calls, the direct Space switch) are wrapped in its C file. |
| `TestSupport` | Offscreen renderer, throwaway settings for tests. Linked by tests and dev tools only. |
| `GlazierFixture` (executable) | A separate process with one plain window, for live tests to move and capture. Can create a virtual display. |
| `VirtualDisplayAPI` | Declarations of the private virtual display classes. Linked by `GlazierFixture` only, never by the app. |

## Two rules

1. **Decisions are pure. System calls are at the edge.** A feature works out what to do from plain values (rects, displays, settings, window lists) and returns effects. A thin shell runs the effects. Pure decision types end in `Layout`, `Policy` or `Resolver`.
2. **Shared things have one owner.** A feature asks `DesktopModel` for windows and Spaces and asks `Input` for keys and gestures. It never registers its own hotkey, creates its own tap, or asks the window server for notifications. The exception is code on the tap thread, which cannot ask the main-actor model: `DragTracker` and `SpaceSwitchCore` make their own one-off reads of the window server. They never subscribe to it.

The second rule is forced by macOS, not by taste. See the one-owner entries in `research/window-server.md`, `research/accessibility.md` and `research/input.md`.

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

New modules use Swift 6 mode with strict concurrency. The engine carried over from AltTab keeps Swift 5 mode in `WindowTracking`: its threading is hand-tuned and measured. `DesktopModel` stands between it and the features, so the compiler checks what crosses.

## Where code came from

See `docs/upstream.md`: it records each port, and its rule says which modules hold code from which project.
