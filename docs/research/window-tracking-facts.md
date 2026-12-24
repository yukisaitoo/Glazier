# Facts behind window tracking

What macOS does, as far as `WindowTracking` depends on it. How the engine uses these facts is in `docs/window-tracking/`.

Most were measured by the AltTab fork, with the date and version given. Nobody has repeated those in this project unless the entry says so. Check them again after a macOS update.

## No call turns a window number into an element

`_AXUIElementGetWindow` gives the window number of an Accessibility element. There is no call for the other direction: no routine, no attribute that takes a number, and the token an element can be built from holds a number private to the app, not the window's. So the element of a window an app does not list is found by trying element numbers one by one, or it arrives with a notification.

- **Checked:** AltTab, macOS 26, by reading the disassembly. About 30 other ways to ask were tried and all failed.
- **Used by:** `AXUIElement.windowsByBruteForce`, `InactiveTabDiscovery`. See docs/window-tracking/calls.md "Searching an app's elements by number".

## The window server names a change by number

| Number | Meaning |
| --- | --- |
| 811, 804 | A window was created, destroyed |
| 806, 807 | A window moved, was resized |
| 815, 816 | A window came on screen, went off screen |
| 808 | A window came to the front. On an activation it is sent once for every window of the app on the Space, so it does not say which one the user is in |
| 1325, 1326 | A window joined, left a Space. The event carries the Space and the window |
| 1329, 1401 | The current Space changed, the active Space changed |

Minimising sends 816, like hiding. 804 comes late or never for an app that keeps its window. For windows closed while minimised, hidden or on another Space it took 57 to 231 seconds.

- **Checked:** AltTab, macOS 26, by listening to a wide range of numbers and causing each change. 1502 and 1503 are a heartbeat. The meaning of 1322 is not known.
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
- `level` is 0 for ordinary windows, 3 for floating panels, 24 for the menu bar. It does not tell a standard window from a dialog.
- The bit is set about 35 ms after minimising. Reading it costs 0.1 to 0.2 ms and never waits for the app, while the app's own answer took about 500 ms. It clears late: docs/window-tracking/spaces-and-visibility.md "Minimising and coming back".

- **Checked:** AltTab, macOS 26, 2026-08-04, by walking windows of TextEdit, Chrome, Finder and a test program through each state, and tabs of Finder and Terminal. The positions are undocumented. Compare them again on a new major macOS.
- **Used by:** `WsWindowState`. `WsWindowStateTests` holds the decoding to these values and cannot notice if macOS moves them.

## An empty list of Spaces does not say why

`CGSCopySpacesForWindows` gives an empty list for a window on no Space, and also for one that does not exist: numbers 0, 1, 999999 and the largest there is all gave one. `SLSWindowQueryWindows` leaves out a window it does not know, and gives a `spaceTypeMask` other than 0 for one it places on a Space.

- **Checked:** AltTab, macOS 26.
- **Used by:** `Applications.syncSpacesState`.
