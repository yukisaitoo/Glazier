# SwiftUI

How SwiftUI's own views behave on macOS, where the code had to work around it.

## A NavigationSplitView sidebar can always be dragged shut

- **Rule:** The sidebar of a `NavigationSplitView` can be collapsed to nothing by the user, and the pointer turns into a resize cursor over its divider. Pinning the column with `columnVisibility: .constant(.all)`, fixing its width with `navigationSplitViewColumnWidth` and removing the toolbar button with `.toolbar(removing: .sidebarToggle)` does not stop either. In a window whose sidebar is the only way between pages, the collapsed state leaves no way back.
- **Evidence:** The owner used a dev build with all three in place (commit `ab7c980`) on 2026-12-17 and reported that the sidebar could still be minimised into nothing and that the cursor still showed. How they collapsed it (dragging the divider, or another way) was not recorded.
- **How verified:** `VERIFIED (command)` by the owner's hands, not by a test: build `ab7c980`, open Settings from the menu bar icon, try to close the sidebar. No automated check exists. A capture of the window at the back cannot show it.
- **Verified on:** macOS 27.2.1, 2026-12-17.
- **Recheck when:** a macOS update, if a real split view is ever wanted back.
- **Relied on by:** `SettingsUI` (`SettingsWindow` uses AppKit's split view, see the next entry).

## An AppKit split view gives a full-height sidebar that can be fixed open

- **Rule:** A window whose content is an `NSSplitViewController` with an `NSSplitViewItem(sidebarWithViewController:)`, the `.fullSizeContentView` style and a unified toolbar holding `.sidebarTrackingSeparator` gets the standard Mac layout: the sidebar runs the full height with the close buttons on it, and the window's title is drawn over the page, beside the sidebar. The sidebar item takes `canCollapse = false` and equal `minimumThickness` and `maximumThickness`. `NSSplitViewController` lets a subclass override `splitView(_:effectiveRect:forDrawnRect:ofDividerAt:)` if it calls super. Returning an empty rect leaves the divider no area that starts a drag or shows a resize cursor. Both columns can host SwiftUI through `NSHostingController`, and the page's form keeps clear of the toolbar by itself.
- **Evidence:** `NSSplitViewItem.h` and `NSSplitViewController.h` in the macOS SDK for the properties and the override. A plain row of a list, a divider and the page (the earlier build) could not be collapsed either, but its sidebar started under a full-width title bar, which no Mac app with a sidebar has done since macOS 11.
- **How verified:** `VERIFIED (command)` for the layout: `scripts/probe-settings-window.sh general` captures the real window, and the capture shows the full-height sidebar, the close buttons on it and "General" over the page. For the sidebar staying open with no resize cursor, `VERIFIED (command)` by the owner's hands, not by a test: build `e068d9a`, open Settings from the menu bar item, try to close or drag the sidebar. The owner tried the rebuilt dev build on 2026-12-17, having been asked to check this, and said it looks good. The reply was general and did not describe what was tried.
- **Verified on:** macOS 27.2.1, 2026-12-17.
- **Recheck when:** a macOS update.
- **Relied on by:** `SettingsUI` (`SettingsWindow`).
