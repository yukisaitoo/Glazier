# Facts behind window tracking

What macOS does, as far as `WindowTracking` depends on it. How the engine uses these facts is in `docs/window-tracking/`.

Most were measured in AltTab and not again here. The entry says so.

## No call turns a window number into an element

`_AXUIElementGetWindow` gives the window number of an Accessibility element. There is no call for the other direction: no routine, no attribute that takes a number, and the token an element can be built from holds a number private to the app, not the window's. So the element of a window an app does not list is found by trying element numbers one by one, or it arrives with a notification.

- **Checked:** Not checked here. AltTab read it on macOS 26 in the disassembly. About 30 other ways to ask were tried and all failed.
- **Used by:** `AXUIElement.windowsByBruteForce`. See docs/window-tracking/calls.md "Searching an app's elements by number".

## The window server names a change by number

| Number | Meaning |
| --- | --- |
| 811, 804 | A window was created, destroyed |
| 806, 807 | A window moved, was resized |
| 815, 816 | A window came on screen, went off screen |
| 808 | A window came to the front. On an activation it is sent once for every window of the app on the Space, so it does not say which one the user is in |
| 1325, 1326 | A window joined, left a Space. The event carries the Space and the window |
| 1329, 1401 | The current Space changed, the active Space changed |
| 818, 1327, 1328 | Something about a window of the Dock, a Space made, a Space destroyed. Mission Control sends them, and it moves no app window between Spaces, so nothing acts on them |

Minimising sends 816, like hiding. 804 comes late or never for an app that keeps its window. For windows closed while minimised, hidden or on another Space it took 57 to 231 seconds.

- **Checked:** Not checked here. AltTab measured it on macOS 26, by listening to a wide range of numbers and causing each change. 1502 and 1503 are a heartbeat. The meaning of 1322 is not known.
- **Used by:** `WsNotification`, `WindowServerEvents`.

## Minimised is one bit of the window server's row, and no other state sets it

A row has two sets of bits. In `attributes`, `0x2` means on screen. In `tags`, bit 60 means minimised and bit 39 means that the app is hidden or the window is full screen. `spaceTypeMask` `0x20` means a full screen Space, `0x1` an ordinary one.

| State | `tags` | Against an ordinary window |
| --- | --- | --- |
| Ordinary | `0x0300000100482001` | |
| **Minimised** | `0x1300000100480001` | **+60**, −13 |
| App hidden | `0x0300008100480001` | +39, −13 |
| Hidden and minimised | `0x1300008100480001` | +39 **+60**, −13 |
| Full screen, also with its app hidden | `0x0300048100082401` | +10 +39 +42, −22 |
| Taken off screen by its app | `0x0300000100480001` | −13 |
| Background tab | `0x0300000100480001` | −13 |
| Fully transparent | as ordinary | none: the bits do not see alpha |
| Restored | as ordinary | bit 60 goes |

- Minimising a window with tabs sets bit 60 on every tab. macOS refuses to minimise a full screen window.
- Bit 13 only repeats the on-screen bit. Build nothing on it.
- Bit 39 can be right where AppKit is not: `NSRunningApplication.isHidden` was once seen saying false for an app that was hidden and had the bit. Nothing reads the bit, and `ApplicationState.isHidden` comes from AppKit.
- `level` is 0 for ordinary windows, 3 for floating panels, 24 for the menu bar. It does not tell a standard window from a dialog.
- The bit is set about 35 ms after minimising. Reading it costs 0.1 to 0.2 ms and never waits for the app, while the app's own answer took about 500 ms. It clears late: docs/window-tracking/spaces-and-visibility.md "Minimising and coming back".

- **Checked:** Not checked here. AltTab measured it on macOS 26, 2026-08-04, by walking windows of TextEdit, Chrome, Finder and a test program through each state, and tabs of Finder and Terminal. The positions are undocumented. Compare them again on a new major macOS.
- **Used by:** `WsRawWindow`. `WsRawWindowTests` holds the decoding to these values and cannot notice if macOS moves them.

## Only the tab in front has a Space

A window with tabs is one window for each tab. The tab in front is on the window's Space. Every other tab is on none, off screen and with `spaceTypeMask` 0. That stays so while the window is minimised and while its app is hidden: the tab in front goes off screen and keeps its Space. It stays so too when the window is dragged to another Space in Mission Control, and when it goes full screen: only the tab in front moves to the new Space. When it closes, the next tab joins the Space.

A switch takes one tab off the Space and puts the other on it, in either order. The two were seen in one look at the windows most of the time, and once 240 ms apart.

- **Checked:** By hand, 27.2, 2026-12-24. A throwaway app without a Dock icon, with one window of three tabs and one of two (`addTabbedWindow`), read `CGSCopySpacesForWindows` and the window server's row of each tab: after switching tabs, minimised at 0.1 and 1.1 seconds, restored, hidden at 0.1 and 0.7 seconds, shown again, with the front tab closed, and with the front tab moved to a window of its own. And Terminal with several tabs, through some ten switches in ordinary use, looked at ten times a second. The same recording holds one Terminal window with two tabs that was dragged to another Space and then put in full screen. AltTab notes that background tabs may stay on the old Space after such a move. That was not seen here.
- **Used by:** `PhantomWindowDetector`. See docs/window-tracking/tabs.md.
- **Recheck when:** the switcher shows a tab as a window of its own, or lacks a minimised window.

## An empty list of Spaces does not say why

`CGSCopySpacesForWindows` gives an empty list for a window on no Space, and also for one that does not exist: numbers 0, 1, 999999 and the largest there is all gave one. `SLSWindowQueryWindows` leaves out a window it does not know, and gives a `spaceTypeMask` other than 0 for one it places on a Space.

- **Checked:** Not checked here. AltTab measured it on macOS 26.
- **Used by:** `SpaceSync.run`.

## An app lists the windows of the Spaces in front, and its key and main window

AppKit answers a request for an app's windows (`kAXWindows`) by asking the window server which of the app's windows are on the Spaces in front, and adds every minimised window. For a hidden app it lists all of them, whatever their Space. Nothing in the request can change that.

`kAXFocusedWindow` and `kAXMainWindow` do not take that way. They read a field of the app object, with no question about Spaces. So they name a window on another Space, also for an app in the background, where `NSApplication.keyWindow` itself says nil. Usually both name the same window. A list can hold a window twice: Mail does so while it starts at login.

- **Checked:** Not checked here. AltTab measured it on macOS 26.6.2, in the disassembly of `-[NSApplication accessibilityWindowsAttribute]`, and with a test app whose window was moved to another Space: missing from the list, and named by the other two with its number and title.
- **Used by:** `PublishedWindows`, `WindowElementAcquisition`.

## An element's window number is that of the window it is in

`_AXUIElementGetWindow` on a button, an outline or a tab bar gives the number of the window around it. Such parts often have lower element numbers than the window. Notifications name parts too: Chrome sends title changes with a text element inside the window.

- **Checked:** Not checked here. AltTab measured it on macOS 26, in Finder, Telegram, Slack and Chrome.
- **Used by:** `BruteForceWindowMatch.isTargetWindowRoot`, `WindowDiscovery.applyObservedElement`, `AxTitleNotificationPolicy`.

## An app that has quit is off the list when its removal is announced

The change of `NSWorkspace.runningApplications` was heard by key-value observing 9 to 12 ms after the signal that ended the app, on the main thread. `NSRunningApplication.runningApplications(withBundleIdentifier:)` no longer had it at that moment. `NSWorkspace.didTerminateApplicationNotification` did not come within 1.5 seconds. `isTerminated` still says false for 1 to 3 seconds, so whether a process lives is asked of the kernel.

- **Checked:** By hand, 27.2.1, 2026-12-24, with a throwaway app without a Dock icon, started and ended six times, by SIGTERM and SIGKILL in turn. The lag of `isTerminated` was measured by AltTab on macOS 27.
- **Used by:** `AppDelegate.waitForTheOtherCopyToGo`, where a second copy of Glazier starts its switcher once the first one goes. `pid_t.isAlive`.

## A click on another app's window is announced before anyone reacts to it

When a click activates a window, AppKit posts an event of type 13 that carries the window's number. It comes about 66 ms after the click, and 12 ms before the window server changes anything. It also comes when the clicked app is hung.

- **It covers one case: a click on a window of another app, subtype 9.** For a click inside the app in front and for Command ` there is none, in two apps, with every filter off. 22 and 23 mean that a window gives focus up. They come in pairs, and one was seen naming the window that had just got it, so they say nothing about who has focus.
- **Only a tap at `kCGAnnotatedSessionEventTap` sees it.** A tap at `kCGSessionEventTap` sees no event addressed to another process. `CGEventTapCreateForPid` does, with one tap per app.
- **The record grew from 248 to 288 bytes with macOS 27.3,** and the fields kept their numbers: 40 for the process, 51 for the window, 83 for the subtype. An event of any other length is dropped, because its fields may have moved.
- **It is a prediction.** Nothing confirms it. A hung app never takes the focus the click announced. The window server has raised its window all the same.
- **A hung app delays it only while a focus request to that app is open.** Then every source is late: this event, 808, `NSWorkspace` and Accessibility all come when the app recovers, within 14 ms. Otherwise a hung app delays only Accessibility: this event came within 1 to 25 ms and the window server's within 30 to 41. So this event is never early while another source is stuck, and no rule may count on that.

- **Checked:** By hand, 27.3.1, 2026-12-25, for the length, the fields and subtype 9: `scripts/probe-click-events.sh`, clicking between the title bars of two apps. All 10 clicks were announced, each with the window under the pointer and its process. That it began with 27.3 is from commit `555c0e09` of `lwouis/alt-tab-macos`. The rest is not checked here. AltTab measured it on macOS 26.6, all twelve ways of moving focus, eight trials with a hung app, and five minutes of ordinary use (17 events: 2 of subtype 9, 7 of 22, 8 of 23).
- **Used by:** `WindowAttentionEvents`.
- **Recheck when:** the log has `dropped an event of unchecked record length`.

## A window is made key with a press and a release outside of it

`SLPSPostEventRecordTo` sends an app a made-up mouse event, and AppKit makes the window key without a click on its content.

- **Never the press alone.** SDL then waits for the end of a click (`focusClickPending`) and does not lock the pointer, so games lose mouse look. Once a press is sent its release must follow, also when the user has switched again.
- **The place is far off but finite,** in both fields: the global one at `0x10` and the one in the window at `0x20`. Zero means a click at the corner of the screen. Not-a-number is turned into a place inside the window by some apps. A place near the frame can hit an edge that resizes.
- **The record is declared `0xf8` bytes long and `0x200` are allocated.** From macOS 14.7.4 on the window server can read past the end and stop at what lies there. On 27.3.1 its own record is `0x120` bytes long.
- Other fields: the event type at `0x08`, a flag that must be set at `0x3a`, the window number at `0x3c`. Press and release are the same but for the type.

- **Checked:** Not checked, read in AltTab. The read past the end is from its commit `782f1fe2`, which cites issue 123 of `karinushka/paneru`.
- **Used by:** `WindowFocusEvent`. `WindowFocusEventTests` holds the layout.
