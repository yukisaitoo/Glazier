# Input

Hotkeys, event taps, macOS's own shortcuts, and what a process can still do on its way out.

## Carbon hotkeys share one ID space

`RegisterEventHotKey` tells a process's hotkeys apart by a four-character signature and a number. So one process needs one signature and one numbering, with one owner.

- **Checked:** Not checked, `AltTab: src/events/KeyboardEvents.swift:169-190`, `ISS: HotkeyManager.swift:30, 53-65`.
- **Used by:** `HotkeyRegistry`.

## A Carbon hotkey can be registered exclusively

With an exclusive registration the first app to register a combination wins, and an app that registered the same keys the normal way no longer gets them. macOS holds its own shortcuts, such as Control Left Arrow, exclusively even when they are turned off in System Settings: an exclusive registration of one fails with `eventHotKeyExistsErr`, and a normal one still works. So try exclusive first and then normal, and treat a clash with macOS as a warning, not a refusal.

- **Checked:** Not checked, `ISS: HotkeyManager.swift:93-99`.
- **Used by:** `HotkeyRegistry`, `HotkeyTable`.

## Carbon hotkey handlers run on the main thread

A handler installed on `GetApplicationEventTarget()` is called on the main thread.

- **Checked:** By hand, 27.2.1, 2026-12-17: press a shortcut. `HotkeyRegistry` assumes it with `MainActor.assumeIsolated`, which stops the app when it is wrong.
- **Used by:** `HotkeyRegistry`.

## Carbon reports a hotkey's key coming up

A handler for `kEventHotKeyReleased` is called when the key of a registered hotkey comes up, with the ID of the press. A key that is held down is reported once: Carbon does not repeat it.

- **Checked:** Not checked, `AltTab: src/events/KeyboardEvents.swift`, `src/switcher/KeyRepeatTimer.swift`. `scripts/probe-switcher-keys.sh` at `27e2804` writes out each `triggerReleased` it hears.
- **Used by:** `HotkeyRegistry.onRelease`, `SwitcherKeyPolicy`.

## A modifier's release can come late, out of order, or not at all

The switcher hears of keys from three sources: the hotkey, the tap for modifier keys and the key monitor. Events keep their order within one source and not between them. A Command release can be handled before the Command Tab it followed, and macOS can drop a release. Only the state read at the moment of handling (`CGEventSource.flagsState`) is current, so look at it with every event.

The fork saw a release reach its tap on time and then wait 400 ms for the main thread. It also keeps a log of key presses for two whole gestures made during one stall. Glazier does not carry that.

- **Checked:** Our code only: `SwitcherKeyPolicyTests`. Not checked: what macOS does, `AltTab: src/switcher/ShortcutDispatchSpecs.md`.
- **Used by:** `SwitcherKeyPolicy`.
- **Recheck when:** a switch sticks or is skipped. The log has a `pick(lostRelease)` for each release that never came.

## Recording a shortcut must pause every hotkey

While the user records a shortcut, the app's hotkeys have to be unregistered, or a combination that is taken fires in place of being recorded. The pause must end when the recorder's window stops being the key window. A local event monitor hears nothing once the user is in another app, and until the pause ends every hotkey is dead, Command Tab included, since macOS's own is off.

- **Checked:** Our code only: `ShortcutRecorderTests.recordingEndsWhenItsWindowLosesTheKeyboard`. Not checked: that macOS posts `NSWindow.didResignKeyNotification` when another app is clicked, as AppKit's documentation says.
- **Used by:** `HotkeyRegistry.isPaused`, `ShortcutRecorder`.

## Keyboard layout lookups are main-thread only

`TISGetInputSourceProperty`, which finds what a key prints in the current layout, crashes off the main thread.

- **Checked:** Not checked, `ISS: HotkeyConfiguration.swift:86`, a comment.
- **Used by:** `ShortcutLabel`.

## macOS lists its own shortcuts through `CopySymbolicHotKeys`

It returns one dictionary per shortcut with an enabled flag, a key code and a mask in Carbon's values. Arrow, function and navigation keys come with the Fn flag (`0x20000`) set as well, so Control Left Arrow is `0x21000`: drop the flag there. On a key one types with, the same flag is the Globe key, held as part of the shortcut: Globe Control F is not Control F. For an arrow key the two cannot be told apart.

- **Checked:** By hand, 27.2, 2026-12-17, that the call works: `SystemShortcuts.enabled()` gave 127 entries, many with no modifier at all, which cannot match a Glazier shortcut. Our code only: `SystemShortcutsTests.theFnFlagIsDropped`. Not checked: that macOS sets the flag (`ISS: HotkeyConfiguration.swift:62-83`), and whether Globe Control F also fires a hotkey on Control F.
- **Used by:** `SystemShortcuts`, `HotkeyTable`.

## Turning off a system shortcut outlives the app

`CGSSetSymbolicHotKeyEnabled` switches one of macOS's shortcuts off for the whole login session. It stays off after the app quits or crashes, until something switches it back on. `CGSIsSymbolicHotKeyEnabled` reads it. Command Tab is number 1 and Command Shift Tab number 2. So whoever takes them gives them back on every way out, and each launch repairs what a crash left behind.

- **Checked:** By hand, 27.2.1, 2026-12-21, for the read, the switch and the give-back on quit: `scripts/doctor.sh`, check `system command tab calls exist`, says whether macOS answers Command Tab. Not checked: that it stays off after a process that dies (`AltTab: src/macos/api-wrappers/CGSSymbolicHotKey.swift`). `scripts/probe-command-tab.sh` shows it, needs the owner's go-ahead and has not been run.
- **Used by:** `SystemCommandTab`, `ExitSignals`, `AppShell`.

## The Dock answers Command Tab before any app's hotkey

While macOS's own Command Tab is on, the Dock takes the keys inside the window server, ahead of every Carbon hotkey. A hotkey on Command Tab registers and is never called. So macOS's has to be switched off first. Command with the key above Tab is different: macOS gives that to the front app after hotkeys, so nothing has to be switched off for it.

- **Checked:** By hand, 27.2.1, 2026-12-21, that with macOS's off the hotkey is called: the log has a `triggerPressed` line for each Command Tab, category `switcher`. Not checked: that it is never called while macOS's is on (`AltTab: src/switcher/NativeHotkeyResolverSpecs.md`).
- **Used by:** `SystemCommandTab`, `AppShell`.

## macOS has its own snapping of dragged windows, set in com.apple.WindowManager

macOS tiles a window dragged to a screen edge. Three keys in `com.apple.WindowManager` turn that on and off: `EnableTilingByEdgeDrag` (side edges), `EnableTopTilingByEdgeDrag` (top edge) and `EnableTilingOptionAccelerator` (holding Option). A missing key counts as on. With one on, macOS and a snapping app both place the window when it is let go. Glazier reads the first two and never writes them: the Window Snapping page says that macOS tiles too. Dragging a window to the top edge can also open Mission Control: `com.apple.dock`, `enterMissionControlByTopWindowDrag`.

- **Checked:** By hand, 27.2.1, 2026-12-21, only that the keys exist: `defaults read com.apple.WindowManager`. Not checked: what they do (`Rectangle: Utilities/MacTilingDefaults.swift:6-33`), and the clash.
- **Used by:** `SystemTiling`.
- **Recheck when:** a dragged window is placed twice, or macOS shows its own outline during a drag.

## Taps in use today

The taps of the running app, all on the one thread of `EventTapService`:

| Tap | Made by | Where | Can swallow events | On |
| --- | --- | --- | --- | --- |
| Gesture types 29 and 30 | `SpaceSwitcher` | session | yes, and does so only with the trackpad swipe setting on | while Space switching is on |
| Clicks, type 13 | `AppShell`, for `Desktop` | annotated session | no | from the start of window tracking |
| Left mouse button and drags | `DragSnapper` | session | no | while drag to snap is on |
| Modifier keys | `WindowSwitcher` | session | no | while the switcher is on |
| Mouse buttons | `WindowSwitcher` | session | yes | only while the switcher's panel is up |

## A tap that can swallow events stalls them while its callback runs

While the callback runs, every matching event waits, in every app. When it takes too long, macOS switches the tap off and sends it a "disabled by timeout" event, and the tap has to switch itself back on. So taps never run on the main run loop, where a busy main thread would stop input for the whole Mac. They have a thread of their own, decide fast and hand work elsewhere.

- **Checked:** Not checked, `ISS: ISS.c:610-620, 680`, `AltTab: src/events/CursorEvents.swift:36-45`.
- **Used by:** `EventTapService`.
- **Recheck when:** `scripts/report.py` lists taps that macOS switched off.

## Listing the windows on screen is fast enough for a tap

`CGWindowListCopyWindowInfo` for the windows on screen took a median of 0.16 ms and at worst 3.85 ms over 50 calls, with 6 windows. Without desktop elements it took 0.09 ms and at worst 0.17 ms. So the Space core and the drag tracker may call it on the tap thread at the start of a gesture.

- **Checked:** By hand, 27.2.1, 2026-12-20: `scripts/doctor.sh`, check `window list call time`. Not checked: dozens of windows, and the call inside a tap's callback.
- **Used by:** `SpaceSwitchCore`, `SpaceSwitcher`, `DragTracker`.
- **Recheck when:** swipes feel late with many windows open.

## A new event tap is switched on

`CGEvent.tapCreate` returns a tap that already runs. One that should start off is switched off with `CGEvent.tapEnable` right after. The news that macOS switched a tap off can arrive after the tap's owner switched it off as well. A callback that always switches the tap back on would then undo the owner's call, so it asks first whether the tap is still wanted.

- **Checked:** Not checked, `AltTab: src/events/CursorEvents.swift:28-33, 45-46`, and Apple's reference: "Event taps are normally enabled when created."
- **Used by:** `EventTapService`.

## Invalidate a tap's port before releasing it

Call `CFMachPortInvalidate` when a tap is removed. Without it the tap can linger.

- **Checked:** Not checked, `Rectangle: Utilities/EventMonitor.swift`.
- **Used by:** `EventTapService.remove`.

## Faked events carry a tag so taps can tell them apart

Glazier writes `SyntheticEvent.tag` into the source user data field of every swipe it posts, and its swipe tap lets events with that tag through. The tag is the only thing that tells them apart: on macOS 27 the posted swipes come back with source process 0, as a trackpad's do. A new tap that asks for events Glazier posts has to check the tag too.

- **Checked:** Not checked, `ISS: ISS.c:622` and its comments.
- **Used by:** `SpaceSwitchCore`, `SyntheticEvent`.

## Listen-only taps need no Input Monitoring permission

With Accessibility granted, macOS makes a listen-only session tap for keys, and one for the left mouse button and drags, without an entry in the Input Monitoring list. Carbon hotkeys need no permission at all. So setup asks for Accessibility and Screen Recording only. Drag events come about 45 times a second.

- **Checked:** By hand, 27.2.1, 2026-12-17 for keys: `scripts/doctor.sh --key-tap`, which needs the owner's go-ahead, then look at the Input Monitoring list. 2026-12-21 for the mouse, only that the tap is made and works. Not checked: the list and a prompt for the mouse, and an app without Accessibility.
- **Used by:** `EventTapService`, `DragSnapper`, `WindowSwitcher`.

## A mouse event names its window only at the annotated session tap

At `.cgSessionEventTap` both window fields of a mouse event, `mouseEventWindowUnderMousePointer` and `mouseEventWindowUnderMousePointerThatCanHandleThisEvent`, are 0. The window server fills them in later, on the way to the app, where `.cgAnnotatedSessionEventTap` sits. So drag to snap finds the window by listing the windows on screen.

- **Checked:** By hand, 27.2.1, 2026-12-21, for the zeros: 302 drag events, in `scripts/probe-drag-watch.sh`, last present at `3850e0b`. Not checked: that the annotated tap has the fields for drags.
- **Used by:** `DragTracker`.

## A tap that swallows mouse buttons sits in front of every click

A `.defaultTap` at `.cgSessionEventTap` for mouse buttons sees each press before the app under the pointer. A press it returns nil for reaches no app, its own included: the panel's views never see it. Let a button's coming up through when its going down was not swallowed. It ends a drag begun in another app, and swallowing it leaves what is dragged stuck to the pointer. The event's location is in points from the top left of the main display.

- **Checked:** By hand, 27.2.1, 2026-12-21, only that macOS makes such a tap: no `macOS refused the mouse button tap` in the log. Our code only: `PointerPolicyTests.theEndOfADragBegunBeforeThePanelShowedPasses` and `PointerPolicyTests.theClickTapForgetsHeldButtonsWhenThePanelCloses`. Not checked: the rest, `AltTab: src/events/CursorEvents.swift:36-45, 68-101`.
- **Used by:** `PointerPolicy`, `ClickTapState`, `WindowSwitcher`.

## A global monitor hears the pointer and mouse presses that go to other apps

`NSEvent.addGlobalMonitorForEvents` gives an app that holds Accessibility a copy of the mouse events that go to other apps: the pointer moving, a button going down. It can hold nothing back, and it hears nothing of the app's own windows, which need a local monitor. Both call their handler on the main thread. No event tap is made.

- **Checked:** Not checked, `AltTab: src/app-windows-panel/DockPreviewPanel.swift` (`installClickMonitor`) for presses, Apple's reference for the pointer moving.
- **Used by:** `PointerMonitor`, which runs only while a Dock preview is up or waits for the pointer to leave its icon.
- **Recheck when:** a Dock preview stays on screen after the pointer has left it.

## A distributed notification is held back from an inactive app

`DistributedNotificationCenter` keeps notifications from an app that is not the active one until it is. A menu bar app hardly ever is, so register with `suspensionBehavior: .deliverImmediately`.

- **Checked:** Not checked, Apple's documentation of the centre's suspended state. By hand, 27.2, 2026-12-17: a notification posted with `deliverImmediately: true` reached a copy of the app that was never active.
- **Used by:** `SpaceSwitcher` for the natural scrolling setting, `ScreenLockEvents`.

## A process can run code on its way out for some signals and not for others

| What ends it | What code can run |
| --- | --- |
| SIGTERM (Activity Monitor's Quit, `kill`, a logout that times out), SIGINT, SIGHUP | None by default: `applicationWillTerminate` is not called. A dispatch source gets a turn once the signal itself is set to be ignored. |
| SIGTRAP (a Swift runtime trap) | A handler, at once, on the thread that trapped. When it restores the default action and returns, the instruction traps again and macOS writes its crash report. |
| SIGKILL, and a crash in native code (SIGSEGV, SIGBUS, SIGABRT) | None. |

Take the first three on a queue and not in a signal handler: in the fork one quit in 76 died re-entering a lock. A process starts with the signal mask of the thread that spawned it, so unblock the signals first, or neither a handler nor a source ever sees them.

- **Checked:** Not checked, `AltTab: src/main.swift`. Restoring the default action after a trap is Glazier's own. `scripts/probe-command-tab.sh` covers SIGTERM, and with `--with-crash` the trap. It has not been run.
- **Used by:** `ExitSignals`.
