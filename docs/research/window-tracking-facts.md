# Facts behind window tracking

What macOS does, as far as `WindowTracking` depends on it. How the engine uses these facts is in `docs/window-tracking/`.

Most were measured by the AltTab fork, with the date and version given. Nobody has repeated those in this project unless the entry says so. Check them again after a macOS update.

## No call turns a window number into an element

`_AXUIElementGetWindow` gives the window number of an Accessibility element. There is no call for the other direction: no routine, no attribute that takes a number, and the token an element can be built from holds a number private to the app, not the window's. So the element of a window an app does not list is found by trying element numbers one by one, or it arrives with a notification.

- **Checked:** AltTab, macOS 26, by reading the disassembly. About 30 other ways to ask were tried and all failed.
- **Used by:** `AXUIElement.windowsByBruteForce`, `InactiveTabDiscovery`. See docs/window-tracking/calls.md "Searching an app's elements by number".
