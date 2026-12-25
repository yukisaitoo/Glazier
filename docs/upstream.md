# Where the code came from

Glazier is built from three projects. This file records which code came from which of them, and from which commit, because their licences ask for the credit. It is no reason to keep the code close to theirs: see `decisions.md`.

## Base commits

| Project | Repo | Base commit | Licence |
| --- | --- | --- | --- |
| AltTab, the owner's fork | `yukisaitoo/alt-tab-macos` | `31ebe155` | GPL-3.0 |
| AltTab, upstream of that fork | `lwouis/alt-tab-macos` | `950c1a4e` (11.10.2). The fork is 53 commits past it and no longer merges upstream. | GPL-3.0 |
| InstantSpaceSwitcher, the owner's fork | `yukisaitoo/InstantSpaceSwitcher` | `e911ae9` | MIT |
| InstantSpaceSwitcher, upstream | `jurplel/InstantSpaceSwitcher` | `2b883a9`. The fork is 21 commits ahead, 0 behind. | MIT |
| InstantSpaceSwitcher, upstream branch `window-hold-switch-staging` | `jurplel/InstantSpaceSwitcher` | `31764b8`, the branch's head when the direct Space switch was carried | MIT |
| Rectangle | `rxhanson/Rectangle` | `634b790` (after 2.0.5) | MIT |

## Which code came from where

A file or module not listed is original to Glazier. The commit is the one that made the port: its diff and the code show what was changed. An earlier version of this file lists every difference: `git show 947f4b5:docs/upstream.md`.

### From the AltTab fork

Paths are under `src/`.

| In Glazier | Source | Commit |
| --- | --- | --- |
| `WindowTracking`: window server queries and notifications, `BatchCoalescer`, the scheduling of calls, `ProcessLiveness` | `windowserver/`, `util/`, `macos/api-wrappers/ProcessLiveness.swift` | `21ce13e` |
| `WindowTracking`: the pure half (the reducer, focus and attention, admission, phantoms). Its tab groups and its simulator are not kept: `tabs.md` | `window-model/`, `accessibility/`, `attention/`, `macos/api-wrappers/WindowFocusEvent.swift` | `636676c` |
| `WindowTracking`: call schedulers, Accessibility and window server wrappers, `Spaces`, `Screens` | `util/`, `macos/`, `accessibility/WindowElementAcquisition.swift`, `window-model/` | `4bb159d` |
| `WindowTracking`: the live half (`Window`, `Windows`, `Application`, the observers and events) | `window-model/`, `accessibility/`, `attention/AttentionEngine.swift`, `events/` | `3ecbd19` |
| `WindowTracking`: `SpaceTransitionPolicy` | `events/WindowServerEvents.swift` | `c7190f2` |
| `WindowTracking`: `TrackingEngine` (its start order), with `Desktop` in `DesktopModel` | `App.swift` | `b72b253` |
| `WindowTracking`: pictures of windows (`WindowCapture/`), with their use in `Switcher` | `window-capture/`, `kit/LightImageView.swift`, `switcher/Switcher.swift` | `0399fee` |
| `WindowTracking`: close, minimise, full screen. `Switcher`: `QuitPolicy`, `AppQuitter`, `WindowButtonImage` | `window-model/Window.swift`, `switcher/QuitPolicy.swift`, `ShortcutActions.swift`, `kit/TrafficLightButton.swift` | `faf249a` |
| `WindowTracking`: `DockEvents` and unread counts. `Switcher`: `DockBadgeLayout`, `DockBadgeImage` | `events/DockEvents.swift`, `dock-previews/DockPreviews.swift`, `window-model/Applications.swift`, `switcher/main-window/DockBadgeView.swift` | `6c5ee60` |
| `DesktopModel`: `MissionControl`, `MissionControlResolver` | `macos/MissionControl.swift`, `MissionControlOverlay.swift` | `d0a930a` |
| `Switcher`: `SwitcherListResolver`, `AppException`, `AppExceptionPolicy`, `LossyDecodableArray` | `window-model/WindowFilterResolver.swift`, `WindowOrderResolver.swift`, `ExceptionMatcher.swift`, `preferences/ExceptionEntry.swift`, `LossyDecodableArray.swift` | `70ce44f` |
| `Switcher`: `SwitcherKeyPolicy`, `SystemCommandTab`, `ExitSignals`, `WindowSwitcher`. `Input`: a hotkey's key coming up | `switcher/ShortcutDispatch.swift`, `ShortcutBinding.swift`, `events/KeyboardEvents.swift`, `main.swift` | `5dbc0dd` |
| `Switcher`: the panel (`Panel/`) and its tiles (`Tiles/`). `Input`: `KeyMonitor` | `switcher/main-window/`, `switcher/`, `kit/NativeLook.swift`, `EffectView.swift` | `ac3988f`, `e576e6a` |
| `Switcher`: the mouse (`Pointer/`) | `events/CursorEvents.swift` | `a910ba6` |
| `Switcher`: Command Tab left to a listed app | `window-model/ExceptionMatcher.swift`, `App.swift` | `b54cc83` |
| `Switcher`: Dock previews (`Dock/`) | `dock-previews/`, `app-windows-panel/` | `827a94c` |
| `Permissions`: `PermissionFlow`, `PermissionCheckRetry` | `secondary-windows/permission-window/PermissionFlow.swift`, `macos/PermissionCheckRetry.swift` | `7fcc08d` |
| `Permissions`: `PermissionReader`, `PermissionTracker` | `macos/SystemPermissions.swift` | `a46786d` |
| `Permissions`: `Onboarding/`, written fresh after it | `secondary-windows/permission-window/PermissionsWindow.swift`, `PermissionView.swift` | `7333acd` |
| `SettingsUI`: the app exceptions list, written fresh after it | `preferences/settings-window/pages/ExceptionsPage.swift`, `ExceptionRowSummary.swift` | `a724e25` |
| `PrivateAPI`: the private calls the code above needs, declared in C | `macos/api-wrappers/SkyLight.framework.swift`, `ApplicationServices.HIServices.framework.swift` | `21ce13e`, `4bb159d` |
| `ExceptionCatcher` | `objc/ObjCExceptionCatcher.m` | `21ce13e` |

### From InstantSpaceSwitcher

| In Glazier | Source | Commit |
| --- | --- | --- |
| `SpaceSwitchCore` | `Sources/ISS/ISS.c`, `event_serialize.c`, `cgs_private.h` (now in `PrivateAPI.h`) | `fddde69`, then `392cea9`, `1244a24`, `c957065` |
| `SpaceSwitching`: `SpaceSwitcher`, `SpaceSettings` | `Sources/ISS/ISS.c`, `Sources/InstantSpaceSwitcher/Core/` | `bc6a5ab` |
| `SpaceSwitching`: the Space number | `Sources/InstantSpaceSwitcher/UI/OSDWindow.swift` | `83d8254`, `6abee0b` |
| `PrivateAPI`: the direct Space switch | `Sources/ISS/bridged_ops.c`, on the upstream branch | `b2d8757` |
| `Settings`: `Shortcut` | `Sources/InstantSpaceSwitcher/Hotkeys/HotkeyConfiguration.swift` | `89e9c7c` |
| `Input`: `HotkeyRegistry`, `HotkeyTable`, `SystemShortcuts`, `ShortcutLabel` | `Sources/InstantSpaceSwitcher/Hotkeys/` | `b915290`, `9b25210` |
| `SettingsUI`: `ShortcutRecorder`. `AppShell`: Open at Login, Show in menu bar | `Sources/InstantSpaceSwitcher/UI/ShortcutRecorderControl.swift`, `GeneralSettingsView.swift` | `55d6958` |

### From Rectangle

Paths are under `Rectangle/`. Most of it is rewritten as pure functions, and all of it has the origin at the top left, where Rectangle has it at the bottom left.

| In Glazier's `Snapping` | Source | Commit |
| --- | --- | --- |
| `SnapLayout`, `SnapFrameResolver`, `SnapRepeatPolicy`, `SnapHistory` | `WindowCalculation/`, `General/ScreenDetection.swift`, `WindowAction/WindowHistory.swift` | `94c0ffb` |
| `FrameWriter`, `SnapRequest`, `FramePlacement`, `FrameWriteOrder`, `EdgeAlignment`, `OnScreenBounds`, `SnapEdges`, `EnhancedUserInterfacePolicy` | `General/AccessibilityElement.swift`, `WindowMover/`, `Managers/WindowManager.swift` | `6c4d4e6` |
| `SnapAreaResolver`, `DragMotion`, `DragRestorePlacement` | `Snapping/SnapEdgeDetection.swift`, `SnapAreaModel.swift`, `SnappingManager.swift` | `2256275` |
| `DragSnapPolicy`, `DragWatchPolicy`, `DragTracker`, `DragSnapper`, the preview | `Snapping/SnappingManager.swift`, `FootprintWindow.swift`, `PreviewTransition.swift` | `c6fd87d` |
| `Snapper.press`, and the default shortcuts in `Actions` | `WindowAction/WindowAction.swift`, `Managers/ShortcutManager.swift` | `6c8d347` |
| `SnapProbe` in `AppShell`: the order of the writes | `General/AccessibilityElement.swift` | `ade68ec` |

## Where such code may be

Each project's licence covers the code that came from it, so it stays where it can be found.

- **AltTab** (GPL-3.0): `WindowTracking`, `ExceptionCatcher`, `DesktopModel`, `Switcher` and `Permissions`.
- **Rectangle** (MIT): `Snapping`.
- **InstantSpaceSwitcher** (MIT): `SpaceSwitchCore`, `SpaceSwitching`, `Settings`, `Input`, `SettingsUI`, `AppShell` and `PrivateAPI`.

Code written fresh after what an upstream does may be anywhere, and gets a row in its table. The whole is distributed under GPL-3.0. Keep `NOTICES.md` current.
