# SwiftUI

How SwiftUI's own views behave on macOS, where the code had to work around it.

## A NavigationSplitView sidebar can always be dragged shut

- **Rule:** The sidebar of a `NavigationSplitView` can be collapsed to nothing by the user, and the pointer turns into a resize cursor over its divider. Pinning the column with `columnVisibility: .constant(.all)`, fixing its width with `navigationSplitViewColumnWidth` and removing the toolbar button with `.toolbar(removing: .sidebarToggle)` does not stop either. In a window whose sidebar is the only way between pages, the collapsed state leaves no way back.
- **Evidence:** The owner used a dev build with all three in place (commit `ab7c980`) on 2026-12-17 and reported that the sidebar could still be minimised into nothing and that the cursor still showed. How they collapsed it (dragging the divider, or another way) was not recorded.
- **How verified:** `VERIFIED (command)` by the owner's hands, not by a test: build `ab7c980`, open Settings from the menu bar icon, try to close the sidebar. No automated check exists. A capture of the window at the back cannot show it.
- **Verified on:** macOS 27.2.1, 2026-12-17.
- **Recheck when:** a macOS update, if a real split view is ever wanted back.
- **Relied on by:** `SettingsUI` (`SettingsView` is a plain row of a sidebar-style list, a divider and the page, with no split view). The owner confirmed on 2026-12-17 that this version (`9b79596`) cannot be collapsed and shows no resize cursor.
