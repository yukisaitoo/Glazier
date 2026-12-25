# Where the code came from

Glazier is built from three projects. This file records the commits it started from and which modules hold code from which project. The credit their licences ask for is in `NOTICES.md`.

## Base commits

| Project | Repo | Base commit | Licence |
| --- | --- | --- | --- |
| AltTab, the owner's fork | `yukisaitoo/alt-tab-macos` | `31ebe155` | GPL-3.0 |
| AltTab, upstream of that fork | `lwouis/alt-tab-macos` | `950c1a4e` (11.10.2). The fork is 53 commits past it and no longer merges upstream. | GPL-3.0 |
| InstantSpaceSwitcher, the owner's fork | `yukisaitoo/InstantSpaceSwitcher` | `e911ae9` | MIT |
| InstantSpaceSwitcher, upstream | `jurplel/InstantSpaceSwitcher` | `2b883a9`. The fork is 21 commits ahead, 0 behind. | MIT |
| InstantSpaceSwitcher, upstream branch `window-hold-switch-staging` | `jurplel/InstantSpaceSwitcher` | `31764b8`, the branch's head when the direct Space switch was carried | MIT |
| Rectangle | `rxhanson/Rectangle` | `634b790` (after 2.0.5) | MIT |

## Which modules hold their code

Each project's licence covers the code that came from it, so it stays where it can be found. A module not listed is original to Glazier.

- **AltTab** (GPL-3.0): `WindowTracking`, `ExceptionCatcher`, `DesktopModel`, `Switcher`, `Permissions`, `PrivateAPI` (the calls those modules need), `Input` (`KeyMonitor`, and a hotkey's key coming up) and `SettingsUI` (the app exceptions list).
- **Rectangle** (MIT): `Snapping`, `Actions` (the default snapping shortcuts) and `AppShell` (`SnapProbe`).
- **InstantSpaceSwitcher** (MIT): `SpaceSwitchCore`, `SpaceSwitching`, `Settings`, `Input`, `SettingsUI`, `AppShell` and `PrivateAPI`.

Code written fresh after what an upstream does may be anywhere. The source file and the commit of each port up to December 2026 are in an earlier version of this file: `git show d65f788:docs/upstream.md`.
