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

## Mission Control drops a sidebar label's icon

- **Rule:** Mission Control's picture of a window leaves out every layer that has the compositing filter `vibrantColorMatrixSourceOver`, from the second frame of its opening animation until it closes. A layer with the plain filter `vibrantColorMatrix`, or with no filter, stays. The app draws nothing new in that time. In a sidebar-style `List`, which of the three an icon of a `Label` gets depends on its style and on whether the window is the key window of the active app:

  | Icon style | Key window | Window at the back |
  | --- | --- | --- |
  | left to the list | not measured | compositing filter |
  | `.foregroundStyle(.secondary)` | compositing filter | plain filter |
  | `.foregroundStyle(Color.secondary)` | plain filter | plain filter |
  | `.tint`, `Color(nsColor: .secondaryLabelColor)`, `Color(nsColor: .labelColor)`, `Color.primary.opacity(0.6)` | no filter | no filter |

  The label's text is on the plain filter in both. The selected row's icon and text have no filter in the key window. So with the style `.secondary` the icons of the rows that are not selected vanish as Mission Control opens, only while the app is the active one. `Color.secondary` looks as `.secondary` does in both states, and dims with the text when the window goes to the back. A colour with no filter does not dim there: it stays brighter than the text beside it. Swapping the image for a `Text` that holds it does not help: the icon's place keeps the compositing filter.
- **Evidence:** The owner saw the icons vanish in the release build's settings window on 2026-12-20, and with `.secondary` in place saw them flicker as Mission Control opened and closed on 2026-12-22, only while Glazier was the active app. `scripts/probe-window-watch.sh com.yukisaitoo.Glazier 20` ran while they opened Mission Control: 701 captures of the window, and its picture never changed. On 2026-12-22 `scripts/probe-settings-focus.sh` ran with the window key while Mission Control was opened. With `.secondary`: the layer outline lists each unselected icon with `compositing=vibrantColorMatrixSourceOver`, the first frame of the opening animation shows all seven icons, and the two frames after it show only the selected row's. With `Color.secondary`: each unselected icon is listed with `filters=[vibrantColorMatrix]`, and the second and fourth frames of the animation show all seven. The other styles were tried one per row in a single run of each probe, and read from the outline and the picture.
- **How verified:** `VERIFIED (command)` for how each style is drawn: `scripts/probe-settings-focus.sh` for the key window and `scripts/probe-settings-window.sh general` for a window at the back, then read the `ImageLayer` lines under `CellHostingView` in the outline each writes. `VERIFIED (command)` that the icons stay as Mission Control opens: `scripts/probe-settings-focus.sh`, open Mission Control between the beeps, and look at the `screen-*.png` pictures from the time the timeline gives for `window manager gesture missionControl`. `UNVERIFIED (inferred)` for the moment Mission Control closes: in these runs it was opened and closed through the Mission Control app, and on closing macOS made Terminal the front app before the animation, so the icons coming back in the key window were not seen. The owner has not looked at the build with `Color.secondary` yet.
- **Verified on:** macOS 27.2.1, 2026-12-22.
- **Recheck when:** a macOS update. If Mission Control draws such layers again, the icon can go back to `Label(title, systemImage:)`.
- **Relied on by:** `SettingsUI` (`SettingsSidebar`). The row highlight of a window at the back is AppKit's and has the compositing filter, so it may be missing in Mission Control. Nothing here can change that.

## A layer's filter can be a name instead of a CAFilter

- **Rule:** The members of `CALayer.filters`, and `CALayer.compositingFilter`, are `CAFilter` objects or plain strings that name a filter. A `CAFilter` answers nil for a key it does not have. A string throws an Objective-C exception for one, which Swift cannot catch. Some filters hold their colour matrix as an `NSValue` and some as plain bytes.
- **Evidence:** The settings focus probe hung on 2026-12-22 while its layer outline asked every filter for `inputColorMatrix`. Commit `218c30b` made the outline ask only the `CAFilter` ones.
- **How verified:** `UNVERIFIED (inferred)` from that hang and its fix. A run of `scripts/probe-settings-focus.sh` that writes its `layers-*.txt` files to the end shows that the guard is enough, not what happens without it.
- **Verified on:** not yet.
- **Recheck when:** a macOS update.
- **Relied on by:** `LayerOutline`, and through it the evidence of the entry on the sidebar's icons above.

## A sidebar list parts sections that have no header with a gap

- **Rule:** In a sidebar-style `List`, rows are about 32 points apart. A `Section` with no header draws no line and no title: its first row sits about 13 points further below the last row of the section before it. The gap is the list's own, as System Settings has between the groups of its sidebar. A `Divider()` put between rows is a row of its own: it is drawn as a line across the sidebar and takes a full 32 points, and neither padding on it nor `defaultMinListRowHeight` on the list makes that row shorter. A `Divider()` as a section's header is drawn upright, as a short stroke at the left edge, not as a line across.
- **Evidence:** Four captures of the real settings window on 2026-12-22, one per variant, with the distances read off the row labels in the 2x pictures: 64 pixels from row to row, 90 pixels across a gap between sections, 128 pixels across a divider row.
- **How verified:** `VERIFIED (command)`: `scripts/probe-settings-window.sh general`, then look at the capture it names. Only the variant with sections is in the code, so the other three need the sidebar changed to be seen again.
- **Verified on:** macOS 27.2.1, 2026-12-22.
- **Recheck when:** a macOS update, or the sidebar's groups look crowded or run together.
- **Relied on by:** `SettingsUI` (`SettingsSidebar`).
