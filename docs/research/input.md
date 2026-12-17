# Input

Global hotkeys, event taps and the system's own shortcuts. All entries: **How verified:** `UNVERIFIED (read in source)` unless stated. **Verified on:** not yet. **Recheck when:** any macOS update.

## Carbon hotkeys share one ID space

- **Rule:** `RegisterEventHotKey` identifies a hotkey by a four-character signature plus a number. AltTab uses `"altt"`, ISS uses `'ISS '`. One process needs one signature and one numbering, owned by one registry.
- **Evidence:** `AltTab: src/events/KeyboardEvents.swift:160-180, 236-262`. `ISS: HotkeyManager.swift:30, 53-65`.
- **Relied on by:** `Input`.

## A Carbon hotkey can be registered exclusively

- **Rule:** ISS first tries an exclusive registration and falls back to a normal one. With exclusive registration, whichever app registers a combination first wins.
- **Evidence:** `ISS: HotkeyManager.swift:93-99`.
- **Relied on by:** `Input`. While the three old apps still run, a dev build must not register a combination an old app holds.

## Carbon hotkeys need no Input Monitoring permission

- **Rule:** None of the three apps asks for Input Monitoring. Hotkeys go through Carbon, and the keyboard tap AltTab adds is listen-only on the session tap.
- **Evidence:** `AltTab: KeyboardEvents.swift:203-210`. ISS has no keyboard tap.
- **How verified:** `UNVERIFIED (inferred)` for the claim that a listen-only session tap for keys never needs Input Monitoring on macOS 27.
- **Relied on by:** `Permissions` onboarding asks for Accessibility and, optionally, Screen Recording only.

## The default shortcuts of ISS and Rectangle collide

- **Rule:** ISS defaults to Control Option Command Left and Right for previous and next Space. Rectangle uses the same keys for previous and next display.
- **Evidence:** `ISS: HotkeyConfiguration.swift:41-42, 137`. `Rectangle: Rectangle/WindowAction/WindowAction.swift:707-761`. The ISS report inferred the clash, and the Rectangle report confirmed Control Option Command arrows are among its defaults.
- **Relied on by:** `Input` conflict detection. Glazier's default for Spaces is Control Command with Left and Right, which avoids the clash.

## Recording a shortcut must pause every hotkey

- **Rule:** While the user records a new shortcut, existing hotkeys must be unregistered, or pressing a taken combination fires it instead of recording it.
- **Evidence:** `ISS: ShortcutRecorderControl.swift:137-150`. `Rectangle: ShortcutManager.swift` rebinds while recording.
- **Relied on by:** `Input`, `SettingsUI`.

## Turning off a system shortcut outlives the app

- **Rule:** `CGSSetSymbolicHotKeyEnabled` switches a system shortcut (such as Command Tab) off for the whole login session. It stays off after the app quits or crashes unless the app turns it back on.
- **Evidence:** `AltTab: SkyLight.framework.swift:82-92`. The fork restores it on exit, including from signal handlers (`src/main.swift`).
- **Relied on by:** `Input` owns this, with restore on every exit path.

## An active event tap is disabled by macOS if its callback is slow

- **Rule:** A tap that can swallow events stops every matching event system-wide while its callback runs. If the callback takes too long, macOS disables the tap and sends a "disabled by timeout" event. The tap must re-enable itself.
- **Evidence:** `ISS: ISS.c:610-620`.
- **Relied on by:** `Input` runs taps on their own thread, never the main run loop. See `main-thread.md`.

## Taps in use today

| Tap | App | Where | Can swallow events | Active when |
| --- | --- | --- | --- | --- |
| Gesture types 29 and 30 | ISS | session, head insert, main run loop | yes | always (`ISS.c:655-663, 680`) |
| Keyboard flags and key down | AltTab | session, own thread | no | always |
| Escape | AltTab | HID | yes | during a switcher session |
| Mouse | AltTab | session, main run loop | yes | while the switcher shows (`CursorEvents.swift:36-45`) |
| Clicks, type 13 | AltTab | annotated session | no | always |
| Mouse drag | Rectangle | NSEvent global monitor by default. A session tap on its own thread only when the Mission Control drag clamp is on (`Utilities/EventMonitor.swift:12-47, 76-121`) | only the tap | always |

## Faked events carry a tag so taps can tell them apart

- **Rule:** ISS marks its own synthetic events with `0x495353` in the event source user data field and lets them pass its tap. Real hardware swipes have source process 0.
- **Evidence:** `ISS: ISS.c:622`.
- **Relied on by:** `Input`, `SpaceSwitching`. One tag for the whole app, checked by every tap.

## Invalidate a tap's port before releasing it

- **Rule:** Rectangle's `ActiveEventMonitor` calls `CFMachPortInvalidate` when stopping a tap. Without it the tap can linger.
- **Evidence:** `Rectangle: Utilities/EventMonitor.swift`.
- **Relied on by:** `Input`.

## An ignore list must only pause what it is meant to pause

- **Rule:** Not an OS fact. Rectangle unbinds every hotkey when an ignored app is frontmost (`General/ApplicationToggle.swift:31-48`). AltTab's exceptions switch off only AltTab's own hotkeys. In one app, each ignore list is scoped to its own feature's actions.
- **Relied on by:** `Input`, `Actions`.
