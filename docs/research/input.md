# Input

Global hotkeys, event taps and the system's own shortcuts. All entries: **How verified:** `UNVERIFIED (read in source)` unless stated. **Verified on:** not yet. **Recheck when:** any macOS update.

## Carbon hotkeys share one ID space

- **Rule:** `RegisterEventHotKey` identifies a hotkey by a four-character signature plus a number. AltTab uses `"altt"`, ISS uses `'ISS '`. One process needs one signature and one numbering, owned by one registry.
- **Evidence:** `AltTab: src/events/KeyboardEvents.swift:160-180, 236-262`. `ISS: HotkeyManager.swift:30, 53-65`.
- **Relied on by:** `Input`.

## A Carbon hotkey can be registered exclusively

- **Rule:** ISS first tries an exclusive registration and falls back to a normal one. With exclusive registration, whichever app registers a combination first wins, and an app that registered the same keys normally no longer gets them. macOS holds its own shortcuts (such as Control Left Arrow) exclusively even when they are turned off in System Settings. An exclusive registration of one of those fails with `eventHotKeyExistsErr`, and a normal one still works.
- **Evidence:** `ISS: HotkeyManager.swift:93-99`, code and comment.
- **Relied on by:** `Input` (`HotkeyRegistry`, and `HotkeyTable` treating a system shortcut as a warning, not a refusal).

## Carbon hotkey handlers run on the main thread

- **Rule:** A handler installed on `GetApplicationEventTarget()` for `kEventHotKeyPressed` is called on the main thread.
- **Evidence:** `ISS: HotkeyManager.swift:53-65` touches main-thread state from the handler with no hop. Not stated there.
- **How verified:** `VERIFIED (command)`. `HotkeyRegistry` asserts it with `MainActor.assumeIsolated`, which stops the app if it is false. The owner pressed the test shortcut five times with the dev build running. The log shows `test from hotkey: ran` each time and the app kept running. To repeat: start the dev build, press the test action's shortcut, read the log (command in `docs/testing.md`).
- **Verified on:** macOS 27.2.1, 2026-12-17.
- **Relied on by:** `Input` (`HotkeyRegistry`).

## macOS lists its own shortcuts through `CopySymbolicHotKeys`

- **Rule:** `CopySymbolicHotKeys` returns one dictionary per system shortcut with an enabled flag, a key code and a modifier mask. The mask uses Carbon's values. Arrow, function and navigation keys are reported with the Fn flag (`0x20000`) set as well, so Control Left Arrow is `0x21000`. On a key one types with, the same flag stands for the Globe key, held as part of the shortcut. For an arrow key the two cannot be told apart.
- **Evidence:** `ISS: HotkeyConfiguration.swift:62-83`. Called here through `SystemShortcuts.enabled()`: it returned 127 enabled entries. Many have no modifier at all (key codes 0, 1, 3 and others). What those stand for is not known. They cannot match a Glazier shortcut, which always has Command or Control or is a function key. macOS's own table of defaults (`DefaultShortcutsTable.xml` in `KeyboardSettings.appex`) has Fill, Center and Return to Previous Size on F, C and R with Globe and Control.
- **How verified:** `VERIFIED (command)` for the call working and returning enabled entries: a throwaway test printed the result of `SystemShortcuts.enabled()`. `UNVERIFIED (read in source)` for the Fn flag. `SystemShortcutsTests.theFnFlagIsDropped` checks our handling of `0x21000`, not that macOS reports it. That the three window shortcuts come back as `0x21000` is inferred from the table and has not been read.
- **Not known:** whether pressing Globe Control F also fires a Carbon hotkey registered on Control F.
- **Verified on:** macOS 27.2, 2026-12-17.
- **Relied on by:** `Input` (`SystemShortcuts`, `HotkeyTable.Problem.usedBySystem`).

## Carbon hotkeys need no Input Monitoring permission

- **Rule:** None of the three apps asks for Input Monitoring. Hotkeys go through Carbon, and the keyboard tap AltTab adds is listen-only on the session tap.
- **Evidence:** `AltTab: KeyboardEvents.swift:203-210`. ISS has no keyboard tap.
- **How verified:** `VERIFIED (command)` for a listen-only session tap for key presses: `scripts/doctor.sh --key-tap` created one on 2026-12-17 in a build that holds Accessibility, and the owner then looked at System Settings, Privacy & Security, Input Monitoring and found Glazier Dev not listed. In the same run `CGPreflightListenEventAccess` answered true and `TCCAccessPreflight` for `kTCCServiceListenEvent` answered 0, so macOS counts listen access as held without an Input Monitoring entry when Accessibility is granted. Not checked: a build without Accessibility.
- **Verified on:** macOS 27.2.1, 2026-12-17.
- **Relied on by:** `Permissions` onboarding asks for Accessibility and Screen Recording only.

## The default shortcuts of ISS and Rectangle collide

- **Rule:** ISS defaults to Control Option Command Left and Right for previous and next Space. Rectangle uses the same keys for previous and next display.
- **Evidence:** `ISS: HotkeyConfiguration.swift:41-42, 137`. `Rectangle: Rectangle/WindowAction/WindowAction.swift:707-761`. The ISS report inferred the clash, and the Rectangle report confirmed Control Option Command arrows are among its defaults.
- **Relied on by:** `Input` conflict detection. Glazier's default for Spaces is Control Command with Left and Right, which avoids the clash.

## Recording a shortcut must pause every hotkey

- **Rule:** While the user records a new shortcut, existing hotkeys must be unregistered, or pressing a taken combination fires it instead of recording it. The pause must end when the recorder's window stops being the key window: a local event monitor hears nothing once the user is in another app, and until the pause ends every hotkey is dead, Command Tab included, since macOS's own is switched off.
- **Evidence:** `ISS: ShortcutRecorderControl.swift:137-150`. `Rectangle: ShortcutManager.swift` rebinds while recording.
- **How verified:** `VERIFIED (test: recordingEndsWhenItsWindowLosesTheKeyboard)` that recording ends on `NSWindow.didResignKeyNotification`. `UNVERIFIED (inferred)`: that macOS posts it for the settings window when another app is clicked, which is AppKit's documented behaviour.
- **Relied on by:** `Input`, `SettingsUI`.

## Turning off a system shortcut outlives the app

- **Rule:** `CGSSetSymbolicHotKeyEnabled` switches a system shortcut off for the whole login session. It stays off after the app quits or crashes unless something turns it back on. `CGSIsSymbolicHotKeyEnabled` reads the switch. Command Tab is number 1 and Command Shift Tab is number 2.
- **Evidence:** `AltTab: SkyLight.framework.swift:82-92`, `src/macos/api-wrappers/CGSSymbolicHotKey.swift`. The fork restores it on exit, including from signal handlers (`src/main.swift`).
- **How verified:** `VERIFIED (command)` for the two calls being there, for the read and for the switch: `scripts/doctor.sh`, check `system command tab calls exist`, reports "macOS answers Command Tab: yes" with no switcher running, and `CGSIsSymbolicHotKeyEnabled(1)` read false while the release build ran with the window switcher on (2026-12-21), and true two seconds after that build was asked to quit, which is `SystemCommandTab.giveBack` in `applicationWillTerminate`. `UNVERIFIED (read in source)` for its outliving a process that dies without giving it back: `scripts/probe-command-tab.sh` ends a copy by SIGTERM and by a crash and reads the switch after each. Not yet run: it needs the owner's go-ahead.
- **Verified on:** macOS 27.2.1, 2026-12-21, for the read, the switch and the give-back on quit.
- **Recheck when:** macOS is updated.
- **Relied on by:** `Switcher` (`SystemCommandTab`, the one owner of the switch: it gives it back on quit, on relaunch and through `ExitSignals`, and `AppShell` repairs it at every launch).

## The Dock answers Command Tab before any app's hotkey

- **Rule:** While macOS's own Command Tab is on, the Dock takes the keys inside the window server, ahead of any Carbon hotkey. An app's hotkey on Command Tab registers and is never called. So an app that wants Command Tab must switch macOS's off. Command with the key above Tab is different: macOS delivers that to the front app, after hotkeys, so nothing has to be switched off for it.
- **Evidence:** `AltTab: src/switcher/NativeHotkeyResolverSpecs.md`, `src/macos/api-wrappers/CGSSymbolicHotKey.swift`.
- **How verified:** `VERIFIED (command)` for the half that matters here: with macOS's Command Tab off, a Carbon hotkey on Command Tab is called. The release build's log on 2026-12-21 has a `triggerPressed` line for each of ten Command Tabs the owner pressed (`/usr/bin/log show --last 2h --info --predicate 'subsystem == "com.yukisaitoo.Glazier" AND category == "switcher"'`). `UNVERIFIED (read in source)` that the hotkey is never called while macOS's is on: nobody tried.
- **Verified on:** macOS 27.2.1, 2026-12-21.
- **Recheck when:** macOS is updated.
- **Relied on by:** `Switcher`, `AppShell` (`matchSystemCommandTab`).

## Carbon reports a hotkey's key coming up

- **Rule:** A handler for `kEventHotKeyReleased` on the application event target is called when the key of a registered hotkey comes up, on the main thread, with the same hotkey ID as the press. A key that is held down is reported once: Carbon does not repeat it.
- **Evidence:** `AltTab: src/events/KeyboardEvents.swift`, `src/switcher/KeyRepeatTimer.swift` (the fork runs its own timer because of the second half).
- **How verified:** `UNVERIFIED (read in source)`. `scripts/probe-switcher-keys.sh` writes out each `triggerReleased` it hears.
- **Verified on:** not yet.
- **Recheck when:** macOS is updated.
- **Relied on by:** `Input` (`HotkeyRegistry.onRelease`), `Switcher` (`SwitcherKeyPolicy`).

## A modifier's release can come late, out of order, or not at all

- **Rule:** The hotkey, the tap that sees modifier keys and the key monitor are three sources. Events keep their order within one source and not between them: a Command release can be handled before the Command Tab it followed, and macOS can drop a release. The state of the modifiers read at the moment of handling (`CGEventSource.flagsState`) is the one thing that is current.
- **Evidence:** `AltTab: src/switcher/ShortcutDispatchSpecs.md`, `ShortcutBinding.swift` (`settleLostRelease`). The fork measured on 2026-10-18 that a release reached its tap on time and then waited 400 ms for the main thread. The fork also keeps a log of physical presses (`ModifierReleaseLog`) for two whole gestures made during one stall. Glazier does not carry that.
- **How verified:** `UNVERIFIED (read in source)`. The decisions are `VERIFIED (test: SwitcherKeyPolicyTests)`.
- **Verified on:** not yet.
- **Recheck when:** a stuck or skipped switch is seen: `WindowSwitcher` logs each `pick(lostRelease)`.
- **Relied on by:** `Switcher` (`SwitcherKeyPolicy`).

## A process can run code on its way out for some signals and not for others

- **Rule:** SIGTERM (Activity Monitor's Quit, `kill`, a logout that times out), SIGINT and SIGHUP end a process by default with no code run: `applicationWillTerminate` is not called. A dispatch source for the signal, with the signal itself set to be ignored, gets a turn. A Swift runtime trap arrives as SIGTRAP on the thread that trapped, stopped on the trapping instruction: a handler runs at once, and if it then restores the default action and returns, the instruction traps again and macOS writes its crash report. SIGKILL, and a crash in native code (SIGSEGV, SIGBUS, SIGABRT), give no such turn. A process starts with the signal mask of the thread that spawned it, so the signals have to be unblocked or neither a handler nor a source ever sees them.
- **Evidence:** `AltTab: src/main.swift`, which records the mask as measured on 2026-09-01 and the reason the three signals are taken on a queue and not in a handler (one quit in 76 died re-entering a lock). The fork's SIGTRAP handler exits. Restoring the default action and returning is Glazier's own, so that a crash still leaves a report.
- **How verified:** `UNVERIFIED (read in source)`, and `UNVERIFIED (inferred)` for the crash report after the handler. `scripts/probe-command-tab.sh` covers SIGTERM, and with `--with-crash` the trap. Not yet run.
- **Verified on:** not yet.
- **Recheck when:** macOS is updated.
- **Relied on by:** `Switcher` (`ExitSignals`).

## An active event tap is disabled by macOS if its callback is slow

- **Rule:** A tap that can swallow events stops every matching event system-wide while its callback runs. If the callback takes too long, macOS disables the tap and sends a "disabled by timeout" event. The tap must re-enable itself.
- **Evidence:** `ISS: ISS.c:610-620`.
- **Relied on by:** `Input` (`EventTapService`) runs taps on their own thread, never the main run loop, and its callback switches a disabled tap back on. See `main-thread.md`. The switch-back has never been seen to run here.

## Taps in use today

The taps of the running app. A probe in the test copy may make its own.

| Tap | Made by | Where | Can swallow events | Active when |
| --- | --- | --- | --- | --- |
| Gesture types 29 and 30 | `SpaceSwitcher` | session, the `Input` thread | yes | while Space switching is on. It holds events back only when the trackpad swipe setting is on |
| Clicks, type 13 | `AppShell`, for `Desktop` | annotated session, the `Input` thread | no | from the start of window tracking |
| Left mouse down, dragged and up | `DragSnapper` | session, the `Input` thread | no | while drag to snap is on |
| Modifier keys going down and coming up | `WindowSwitcher` | session, the `Input` thread | no | while the window switcher is on. The main thread is only woken for a change of Command while the switcher is open |
| Mouse buttons going down and coming up: left, right and other | `WindowSwitcher` | session, the `Input` thread | yes | only while the switcher's panel is up. Made switched off, switched on at each opening and off on every way out |

## Taps the source apps use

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
- **Relied on by:** `Input` (`SyntheticEvent.tag`, Glazier's one tag, `0x474C5A52`), `SpaceSwitchCore`, which writes it into the swipes it posts and lets events that carry it through. The core's own swipes come back to its tap with source process 0 on macOS 27, as a trackpad's do (`ISS: ISS.c`, comment, `UNVERIFIED (read in source)`), so the tag is the only thing that tells them apart. Every later tap checks the same tag.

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
- **How verified:** `VERIFIED (command)` for delivery with the flag, on 2026-12-17, with a control channel and a script the repo no longer has: a request posted by one copy of the app ran an action in another and its reply came back. `UNVERIFIED (inferred)` for the held-back half: posting without the flag was not tried.
- **Verified on:** macOS 27.2, 2026-12-17.
- **Recheck when:** any macOS update.
- **Relied on by:** `SpaceSwitching` (`SpaceSwitcher`, the natural scrolling setting) and `WindowTracking` (`ScreenLockEvents`), which both register with `suspensionBehavior: .deliverImmediately`.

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
- **Relied on by:** `Snapping` (`SystemTiling`, which reads the first two keys and never writes them. The Window Snapping page then says that macOS tiles windows too. Drag to snap itself does nothing different).

## A mouse event names its window only at the annotated session tap

- **Rule:** A left mouse down, drag or up seen by a listen-only tap at `.cgSessionEventTap` has 0 in both of its window fields, `mouseEventWindowUnderMousePointer` and `mouseEventWindowUnderMousePointerThatCanHandleThisEvent`. The window server fills them in later, on the way to the app, which is where `.cgAnnotatedSessionEventTap` sits. Rectangle reads the second field at mouse down, from an `NSEvent` global monitor.
- **Evidence:** `Rectangle: Snapping/SnappingManager.swift:383-388`. Run here: the owner dragged and resized windows for 20 seconds with a listen-only tap at the plain session tap. All 8 drags and their 302 drag events arrived, and both fields were 0 in every one.
- **How verified:** `VERIFIED (command)` for the zeros at the session tap: `scripts/probe-drag-watch.sh` as it was at `2256275`, a probe that is gone, fields `windowUnderPointer` and `windowThatCanHandleTheEvent`. `UNVERIFIED (inferred)` that the annotated tap has them: Apple's description of that tap, not yet a run.
- **Verified on:** macOS 27.2.1, 2026-12-21.
- **Recheck when:** a macOS update.
- **Relied on by:** `Snapping` (`DragTracker`, which for that reason finds the window by listing the windows on screen).

## A listen-only tap for mouse buttons and drags is created with the Accessibility grant alone

- **Rule:** macOS creates a listen-only tap for left mouse down, dragged and up for a process that holds Accessibility. Drag events come at about 45 a second.
- **Evidence:** The same run: `tapCreated` true, and 302 drag events over 7.3 seconds of dragging, between 40 and 47 a second in each drag of a second or more.
- **How verified:** `VERIFIED (command)`: `scripts/probe-drag-watch.sh`, a probe that is gone (`3850e0b` is the last commit with it), fields `tapCreated`, `dragEvents` and `seconds`. The owner did not say whether macOS showed a prompt.
- **Verified on:** macOS 27.2.1, 2026-12-21, on the built-in trackpad or a mouse: not known which.
- **Recheck when:** a macOS update.
- **Relied on by:** `Snapping` (`DragSnapper`'s tap).

## A new event tap is switched on

- **Rule:** `CGEvent.tapCreate` returns a tap that is already enabled. A tap that should start off is switched off with `CGEvent.tapEnable` straight after it is made. A tap that macOS disabled for a slow callback tells the tap so with a `tapDisabledByTimeout` event, and that event can arrive after the owner has switched the tap off itself: a callback that switches the tap back on whenever it sees one would then undo the owner's call.
- **Evidence:** `AltTab: src/events/CursorEvents.swift:45-46` ("`createRequiredTap` returns the tap enabled; it stays off until a show calls `toggle(true)`") and `:28-33`, where the tap is only switched back on while it is wanted. Apple's reference for `CGEventTapCreate`: "Event taps are normally enabled when created."
- **How verified:** `UNVERIFIED (read in source)`.
- **Verified on:** not yet.
- **Recheck when:** a macOS update.
- **Relied on by:** `Input` (`EventTapService.add` with `startsEnabled`, `setEnabled`, and the callback's check of `isWanted`).

## A tap that swallows mouse buttons sits in front of every click

- **Rule:** A tap at `.cgSessionEventTap` made with `.defaultTap` for the mouse button events sees each press before the app under the pointer, and a press it returns nil for reaches no app, its own app included: the panel's views never see a swallowed click. A button coming up whose going down was not swallowed must be let through. It ends a drag begun in another app, and swallowing it leaves what is dragged stuck to the pointer. The location of a mouse event is in points from the top left of the main display.
- **Evidence:** `AltTab: src/events/CursorEvents.swift:36-45, 68-101` (the tap, and "Swallowing a foreign drag's up leaves the file stuck on the cursor").
- **How verified:** `VERIFIED (command)` only that macOS makes such a tap for a process that holds Accessibility and Screen Recording: the release build at `a910ba6` logged `window switcher started` and no `macOS refused the mouse button tap` (`/usr/bin/log show --last 15m --info --predicate 'subsystem == "com.yukisaitoo.Glazier"'`). `UNVERIFIED (read in source)` for the rest: no click has been seen to be swallowed or to pass. That the rule about a drag's end is kept is enforced by `PointerPolicyTests.theEndOfADragBegunBeforeThePanelShowedPasses` and `theWatchForgetsHeldButtonsWhenThePanelCloses`.
- **Verified on:** macOS 27.2.1, 2026-12-21, for the tap being made.
- **Recheck when:** a macOS update.
- **Relied on by:** `Switcher` (`PointerPolicy`, `PointerMap`, `WindowSwitcher`'s click tap).

## A global monitor hears the pointer and mouse presses that go to other apps

- **Rule:** `NSEvent.addGlobalMonitorForEvents` gives an app that holds Accessibility a copy of the mouse events that go to other apps: the pointer moving, and a button going down. It cannot hold an event back, and it is not told of events that go to the app's own windows: those need a local monitor. Both run their handler on the main thread. No event tap is made.
- **Evidence:** `AltTab: src/app-windows-panel/AppWindowsPanel.swift` (`installClickMonitor`: mouse presses, "Clicks in other apps only; clicks in the panel never reach a global monitor"). `Rectangle: Utilities/EventMonitor.swift:12-47`: mouse drags, its default way of following a drag. Apple's reference for the call. That it reports the pointer moving as well is from Apple's reference alone: neither app asks for it.
- **How verified:** `UNVERIFIED (read in source)` for presses, `UNVERIFIED (inferred)` for the pointer moving.
- **Verified on:** not yet.
- **Recheck when:** a Dock preview stays on screen after the pointer has left it and its icon.
- **Relied on by:** `Input` (`PointerMonitor`), started by `Switcher` (`DockPreviews`) only while a preview is up or an app waits for the pointer to leave its Dock icon. The fork follows the pointer with a timer every 0.2 seconds there.
