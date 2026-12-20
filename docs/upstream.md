# Where the code came from

Glazier is built from three projects. This file records the exact commit each port started from, so a later upstream fix can be compared against it. Fixes that follow a macOS update are the main reason to keep watching.

## Base commits

| Project | Repo | Base commit | Licence |
| --- | --- | --- | --- |
| AltTab, the owner's fork | `yukisaitoo/alt-tab-macos` | `31ebe155` | GPL-3.0 |
| AltTab, upstream of that fork | `lwouis/alt-tab-macos` | `950c1a4e` (11.10.2). The fork is 53 commits past it and no longer merges upstream. | GPL-3.0 |
| InstantSpaceSwitcher, the owner's fork | `yukisaitoo/InstantSpaceSwitcher` | `e911ae9` | MIT |
| InstantSpaceSwitcher, upstream | `jurplel/InstantSpaceSwitcher` | `2b883a9`. The fork is 21 commits ahead, 0 behind. | MIT |
| Rectangle | `rxhanson/Rectangle` | `634b790` (after 2.0.5) | MIT |

To see what upstream changed since a base, in a checkout of that project:

```
git fetch origin && git log --oneline <base commit>..origin/HEAD -- <path>
```

## Which module came from where

Filled in as each module lands. A module not listed is original to Glazier.

| Glazier module | Came from | Source paths | Ported in commit |
| --- | --- | --- | --- |
| `Settings` (`Shortcut`, and the rule that a reset removes the stored value) | InstantSpaceSwitcher | `Sources/InstantSpaceSwitcher/Hotkeys/HotkeyConfiguration.swift` (`HotkeyCombination`, `HotkeyStore`) | `89e9c7c` |
| `Permissions` (`PermissionFlow`, `PermissionCheckRetry` and their tests, carried over nearly as they are. `PermissionFlow` is without the fork's `primaryAction` and `offersGrantAfterSkip`: Glazier's onboarding window has no finished state) | AltTab fork | `src/secondary-windows/permission-window/PermissionFlow.swift`, `PermissionFlowTests.swift`, `PermissionFlowSpecs.md`, `src/macos/PermissionCheckRetry.swift`, `PermissionCheckRetryTests.swift`, `PermissionCheckRetrySpecs.md` | `7fcc08d` |
| `Permissions` (`PermissionReader`, `PermissionTracker`: the fork's detection method, rewritten for Swift 6) and `PrivateAPI` (the two TCC calls) | AltTab fork | `src/macos/SystemPermissions.swift` | `a46786d` |
| `Permissions` (`Onboarding/`: SwiftUI, written fresh. The steps, their wording and the rule not to raise the window on a check follow the fork's AppKit window) | AltTab fork | `src/secondary-windows/permission-window/PermissionsWindow.swift`, `PermissionView.swift` | `7333acd` |
| `SettingsUI` (`ShortcutRecorder`, and the Open at Login handling now in `AppShell`) | InstantSpaceSwitcher | `Sources/InstantSpaceSwitcher/UI/ShortcutRecorderControl.swift`, `GeneralSettingsView.swift` | `55d6958` |
| `SpaceSwitchCore` (the C core, carried over. `iss_` became `ssc_` and `ISS` in type names became `SSC`. Apply the same renames to upstream's `ISS.c` and it diffs against `SpaceSwitchCore.c` in about 80 lines: no tap creation, the tag and log name passed in, `spaces.` preference keys, the natural scrolling observer moved out) and its tests | InstantSpaceSwitcher | `Sources/ISS/ISS.c`, `event_serialize.c`, `event_serialize.h`, `cgs_private.h` (now in `PrivateAPI.h`), `include/ISS.h`, `Tests/ISSTests/SpacePositionTests.swift`, `OverlayDetectionTests.swift` | `fddde69` |
| `SpaceSwitching` (`SpaceNumberPanel`, `SpaceNumberView`, `SpaceNumberPolicy`, `SpaceNumberLayout`: the fork's number box. Its look and its window handling are carried over. What it does when is now the pure `SpaceNumberPolicy`. The duration setting and "Show in Mission Control" are not carried over) | InstantSpaceSwitcher | `Sources/InstantSpaceSwitcher/UI/OSDWindow.swift`, and the two callbacks in `Core/AppDelegate.swift` | `6abee0b` |
| `DesktopModel` (`MissionControlOverlay` and its tests, carried over with shorter comments. `MissionControl` here is only the read of the window list, without the fork's cache and its Dock notifications) | AltTab fork | `src/macos/MissionControlOverlay.swift`, `MissionControlOverlayTests.swift`, `MissionControlOverlaySpecs.md`, `MissionControl.swift` (`overlayState`, `displaySizes`) | `d0a930a` |
| `Input` (`HotkeyRegistry`, `HotkeyTable`, `SystemShortcuts`, `ShortcutLabel`) | InstantSpaceSwitcher | `Sources/InstantSpaceSwitcher/Hotkeys/HotkeyManager.swift`, `HotkeyConfiguration.swift`, `Tests/ISSTests/HotkeyCombinationTests.swift` | `b915290` |

Rule: code derived from AltTab stays inside `DesktopModel`, `Switcher` and `Permissions`. That keeps it clear which modules are GPL by origin and which are original or MIT by origin.

## Upstream work worth a look later

- InstantSpaceSwitcher upstream, branch `window-hold-switch-staging`: carries a held or dragged window across an instant switch.
- InstantSpaceSwitcher upstream: jump to Space N and last-used Space, both removed in the fork.
