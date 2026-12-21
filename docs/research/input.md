# Input

Global hotkeys, event taps and the system's own shortcuts. All entries: **How verified:** `UNVERIFIED (read in source)` unless stated. **Verified on:** not yet. **Recheck when:** any macOS update.

## Carbon hotkeys share one ID space

- **Rule:** `RegisterEventHotKey` identifies a hotkey by a four-character signature plus a number. AltTab uses `"altt"`, ISS uses `'ISS '`. One process needs one signature and one numbering, owned by one registry.
- **Evidence:** `AltTab: src/events/KeyboardEvents.swift:160-180, 236-262`. `ISS: HotkeyManager.swift:30, 53-65`.
- **Relied on by:** `Input`.

## A Carbon hotkey can be registered exclusively

- **Rule:** ISS first tries an exclusive registration and falls back to a normal one. With exclusive registration, whichever app registers a combination first wins, and an app that registered the same keys normally no longer gets them. macOS holds its own shortcuts (such as Control Left Arrow) exclusively even when they are turned off in System Settings. An exclusive registration of one of those fails with `eventHotKeyExistsErr`, and a normal one still works.
- **Evidence:** `ISS: HotkeyManager.swift:93-99`, code and comment.
- **Relied on by:** `Input` (`HotkeyRegistry`, and `HotkeyTable` treating a system shortcut as a warning, not a refusal). While the three old apps still run, a dev build must not register a combination an old app holds.

## Carbon hotkey handlers run on the main thread

- **Rule:** A handler installed on `GetApplicationEventTarget()` for `kEventHotKeyPressed` is called on the main thread.
- **Evidence:** `ISS: HotkeyManager.swift:53-65` touches main-thread state from the handler with no hop. Not stated there.
- **How verified:** `VERIFIED (command)`. `HotkeyRegistry` asserts it with `MainActor.assumeIsolated`, which stops the app if it is false. The owner pressed the test shortcut five times with the dev build running. The log shows `test from hotkey: ran` each time and the app kept running. To repeat: start the dev build, press the test action's shortcut, read the log (command in `docs/testing.md`).
- **Verified on:** macOS 27.2.1, 2026-12-17.
- **Relied on by:** `Input` (`HotkeyRegistry`).

## macOS lists its own shortcuts through `CopySymbolicHotKeys`

- **Rule:** `CopySymbolicHotKeys` returns one dictionary per system shortcut with an enabled flag, a key code and a modifier mask. The mask uses Carbon's values. Arrow, function and navigation keys are reported with the Fn flag (`0x20000`) set as well, so Control Left Arrow is `0x21000`.
- **Evidence:** `ISS: HotkeyConfiguration.swift:62-83`. Called here through `SystemShortcuts.enabled()`: it returned 127 enabled entries. Many have no modifier at all (key codes 0, 1, 3 and others). What those stand for is not known. They cannot match a Glazier shortcut, which always has Command or Control or is a function key.
- **How verified:** `VERIFIED (command)` for the call working and returning enabled entries: a throwaway test printed the result of `SystemShortcuts.enabled()`. `UNVERIFIED (read in source)` for the Fn flag. `SystemShortcutsTests.theFnFlagIsDropped` checks our handling of `0x21000`, not that macOS reports it.
- **Verified on:** macOS 27.2, 2026-12-17.
- **Relied on by:** `Input` (`SystemShortcuts`, `HotkeyTable.Problem.usedBySystem`).

## Carbon hotkeys need no Input Monitoring permission

- **Rule:** None of the three apps asks for Input Monitoring. Hotkeys go through Carbon, and the keyboard tap AltTab adds is listen-only on the session tap.
- **Evidence:** `AltTab: KeyboardEvents.swift:203-210`. ISS has no keyboard tap.
- **How verified:** `VERIFIED (command)` for a listen-only session tap for key presses: `scripts/doctor.sh --key-tap` created one on 2026-12-17 in a build that holds Accessibility, and the owner then looked at System Settings, Privacy & Security, Input Monitoring and found Glazier Dev not listed. In the same run `CGPreflightListenEventAccess` answered true and `TCCAccessPreflight` for `kTCCServiceListenEvent` answered 0, so macOS counts listen access as held without an Input Monitoring entry when Accessibility is granted. Not checked: a build without Accessibility.
- **Verified on:** macOS 27.2.1, 2026-12-17.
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
- **Relied on by:** `Input` (`EventTapService`) runs taps on their own thread, never the main run loop, and its callback switches a disabled tap back on. See `main-thread.md`. The switch-back has never been seen to run here.

## Taps in use today

| Tap | App | Where | Can swallow events | Active when |
| --- | --- | --- | --- | --- |
| Gesture types 29 and 30 | ISS | session, head insert, main run loop | yes | always (`ISS.c:655-663, 680`) |
| Keyboard flags and key down | AltTab | session, own thread | no | always |
| Escape | AltTab | HID | yes | during a switcher session |
| Mouse | AltTab | session, main run loop | yes | while the switcher shows (`CursorEvents.swift:36-45`) |
| Clicks, type 13 | AltTab | annotated session | no | always |
| Left mouse down, dragged and up | Glazier (`DragSnapper`) | session, the `Input` thread | no | while drag to snap is on |
| Mouse drag | Rectangle | NSEvent global monitor by default. A session tap on its own thread only when the Mission Control drag clamp is on (`Utilities/EventMonitor.swift:12-47, 76-121`) | only the tap | always |

## Faked events carry a tag so taps can tell them apart

- **Rule:** ISS marks its own synthetic events with `0x495353` in the event source user data field and lets them pass its tap. Real hardware swipes have source process 0.
- **Evidence:** `ISS: ISS.c:622`.
- **Relied on by:** `Input` (`SyntheticEvent.tag`, Glazier's one tag, `0x474C5A52`), `SpaceSwitchCore`, which writes it into the swipes it posts and lets events that carry it through. Every later tap checks the same tag.

## Invalidate a tap's port before releasing it

- **Rule:** Rectangle's `ActiveEventMonitor` calls `CFMachPortInvalidate` when stopping a tap. Without it the tap can linger.
- **Evidence:** `Rectangle: Utilities/EventMonitor.swift`.
- **Relied on by:** `Input`.

## An ignore list must only pause what it is meant to pause

- **Rule:** Not an OS fact. Rectangle unbinds every hotkey when an ignored app is frontmost (`General/ApplicationToggle.swift:31-48`). AltTab's exceptions switch off only AltTab's own hotkeys. In one app, each ignore list is scoped to its own feature's actions.
- **Relied on by:** `Input`, `Actions`.

## A distributed notification is held back from an inactive app

- **Rule:** `DistributedNotificationCenter` holds notifications back from an app that is not the active app and hands them over when it becomes active. A menu-bar-only app is rarely active. Posting with `deliverImmediately: true` delivers at once whatever the receiver's state.
- **Evidence:** Apple's documentation of the centre's suspended state and of `postNotificationName(_:object:userInfo:deliverImmediately:)`, from memory, not re-read for this entry. Experiment here: the control channel posts both its request and its reply this way. A copy started with `open -n -g` (never active) and the running menu-bar-only copy exchanged a request and a reply, with a dictionary of strings and a number as user info.
- **How verified:** `VERIFIED (command)` for delivery with the flag: start the dev build with `open -g "build/Glazier Dev.app"`, then `scripts/action.sh test` prints `"outcome" : "ran"`. `UNVERIFIED (inferred)` for the held-back half: posting without the flag was not tried.
- **Verified on:** macOS 27.2, 2026-12-17.
- **Recheck when:** any macOS update.
- **Relied on by:** `AppShell` (`ControlChannel`, dev builds only).

## Keyboard layout lookups are main-thread only

- **Rule:** `TISGetInputSourceProperty`, used to find what a key prints in the current keyboard layout, crashes when called off the main thread.
- **Evidence:** `ISS: HotkeyConfiguration.swift:86`, comment.
- **How verified:** `UNVERIFIED (read in source)`. `ShortcutLabelTests` call it on the main actor only.
- **Relied on by:** `Input` (`ShortcutLabel`, whose layout lookups are main-actor only).

## macOS has its own snapping of dragged windows, set in com.apple.WindowManager

- **Rule:** macOS 15 and later tile a window dragged to a screen edge. Three keys in the `com.apple.WindowManager` domain turn it on and off: `EnableTilingByEdgeDrag` (the side edges), `EnableTopTilingByEdgeDrag` (the top edge) and `EnableTilingOptionAccelerator` (holding Option). A missing key counts as on. With one on, macOS and a snapping app both place the window when it is let go. Dragging a window to the top edge can also open Mission Control: `com.apple.dock`, `enterMissionControlByTopWindowDrag`.
- **Evidence:** `Rectangle: Utilities/MacTilingDefaults.swift:6-33`, which offers to write the three keys to false. That both place the window is inferred, not read.
- **How verified:** `VERIFIED (command)` only that the keys exist on this Mac and are all 0, as is the Dock's: `defaults read com.apple.WindowManager`, `defaults read com.apple.dock enterMissionControlByTopWindowDrag`. `UNVERIFIED (read in source)` for what they do, and `UNVERIFIED (inferred)` for the clash.
- **Verified on:** macOS 27.2.1, 2026-12-21.
- **Recheck when:** a dragged window is placed twice, or macOS shows its own outline during a drag.
- **Relied on by:** `Snapping` (planned: drag to snap assumes macOS's tiling is off, and neither reads nor writes these keys).

## A mouse event names its window only at the annotated session tap

- **Rule:** A left mouse down, drag or up seen by a listen-only tap at `.cgSessionEventTap` has 0 in both of its window fields, `mouseEventWindowUnderMousePointer` and `mouseEventWindowUnderMousePointerThatCanHandleThisEvent`. The window server fills them in later, on the way to the app, which is where `.cgAnnotatedSessionEventTap` sits. Rectangle reads the second field at mouse down, from an `NSEvent` global monitor.
- **Evidence:** `Rectangle: Snapping/SnappingManager.swift:383-388`. Run here: the owner dragged and resized windows for 20 seconds with a listen-only tap at the plain session tap. All 8 drags and their 302 drag events arrived, and both fields were 0 in every one.
- **How verified:** `VERIFIED (command)` for the zeros at the session tap: `scripts/probe-drag-watch.sh` as it was at `2256275`, fields `windowUnderPointer` and `windowThatCanHandleTheEvent`. `UNVERIFIED (inferred)` that the annotated tap has them: Apple's description of that tap, not yet a run.
- **Verified on:** macOS 27.2.1, 2026-12-21.
- **Recheck when:** a macOS update.
- **Relied on by:** `Snapping` (`DragTracker`, which for that reason finds the window by listing the windows on screen).

## A listen-only tap for mouse buttons and drags is created with the Accessibility grant alone

- **Rule:** macOS creates a listen-only tap for left mouse down, dragged and up for a process that holds Accessibility. Drag events come at about 45 a second.
- **Evidence:** The same run: `tapCreated` true, and 302 drag events over 7.3 seconds of dragging, between 40 and 47 a second in each drag of a second or more.
- **How verified:** `VERIFIED (command)`: `scripts/probe-drag-watch.sh`, fields `tapCreated`, `dragEvents` and `seconds`. The owner did not say whether macOS showed a prompt.
- **Verified on:** macOS 27.2.1, 2026-12-21, on the built-in trackpad or a mouse: not known which.
- **Recheck when:** a macOS update.
- **Relied on by:** `Snapping` (`DragSnapper`'s tap).
