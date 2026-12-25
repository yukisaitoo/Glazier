# UI and build

SwiftUI views that had to be worked around, the app icon, where macOS keeps settings, and how long it keeps log lines.

## The settings window

### A NavigationSplitView sidebar can always be dragged shut

The user can collapse the sidebar of a `NavigationSplitView` to nothing, and the pointer turns into a resize cursor over its divider. Neither `columnVisibility: .constant(.all)`, nor a width fixed with `navigationSplitViewColumnWidth`, nor `.toolbar(removing: .sidebarToggle)` stops it, and all three together don't either. In a window whose sidebar is the only way between pages, nothing brings it back. Use AppKit's split view.

- **Checked:** By hand, 27.2.1, 2026-12-17: the owner tried it in the build at `d5f56aa`.
- **Used by:** `SettingsWindow`.

### An AppKit split view gives a full-height sidebar that can be fixed open

The standard Mac layout has the sidebar at full height with the close buttons on it, and the window's title over the page. It takes:

- an `NSSplitViewController` with an `NSSplitViewItem(sidebarWithViewController:)`
- the window style `.fullSizeContentView`
- a unified toolbar that holds `.sidebarTrackingSeparator`

The sidebar stays open with `canCollapse = false` and equal `minimumThickness` and `maximumThickness`. Its divider loses the drag and the resize cursor when `splitView(_:effectiveRect:forDrawnRect:ofDividerAt:)` returns an empty rect. That override has to call super. Both columns can hold SwiftUI through `NSHostingController`, and a form keeps clear of the toolbar by itself.

- **Checked:** By hand, 27.2.1, 2026-12-17: `scripts/probe-settings-window.sh general` at `55c0ff3` for the layout, and the owner found nothing wrong with the sidebar.
- **Used by:** `SettingsWindow`.

### Mission Control drops a sidebar label's icon

Mission Control's picture of a window leaves out every layer with the compositing filter `vibrantColorMatrixSourceOver`. A layer with the plain filter `vibrantColorMatrix`, or with none, stays. Which one the icon of a `Label` in a sidebar list gets depends on its style, and on whether the window is the key window of the active app:

| Icon style | Key window | Window at the back |
| --- | --- | --- |
| left to the list | not measured | compositing filter |
| `.foregroundStyle(.secondary)` | compositing filter | plain filter |
| `.foregroundStyle(Color.secondary)` | plain filter | plain filter |
| `.tint`, a fixed `NSColor`, `Color.primary.opacity(0.6)` | no filter | no filter |

So use `Color.secondary`. It looks as `.secondary` does and dims with the text when the window goes to the back. With `.secondary` the icons vanish as Mission Control opens, only while Glazier is the active app. A colour with no filter stays brighter than the text beside it at the back. Putting the image in a `Text` does not help: its place keeps the compositing filter. The row highlight of a window at the back is AppKit's own, has the compositing filter too and may be missing: nothing here can change that.

- **Checked:** By hand, 27.2.1, 2026-12-22: `scripts/probe-settings-focus.sh` at `bb927f5`, open Mission Control between the beeps, and look at the `screen-*.png` pictures. The filters are the `ImageLayer` lines under `CellHostingView` in the outline it writes, and in that of `scripts/probe-settings-window.sh general` at `55c0ff3` for a window at the back. Not checked: the moment Mission Control closes.
- **Used by:** `SettingsSidebar`.
- **Recheck when:** a macOS update. If all icons stay with the plain `Label(title, systemImage:)`, go back to it.

### A sidebar list parts sections that have no header with a gap

In a sidebar list, rows are about 32 points apart, and the first row of a `Section` with no header sits about 13 points lower than that. That is the gap System Settings has between its groups. Don't use a `Divider()`: between rows it is a row of its own, 32 points high whatever its padding or `defaultMinListRowHeight`. As a section's header it is drawn upright, as a short stroke at the left edge.

- **Checked:** By hand, 27.2.1, 2026-12-22: `scripts/probe-settings-window.sh general` at `55c0ff3`, one capture for each variant.
- **Used by:** `SettingsSidebar`.
- **Recheck when:** the groups look crowded or run together.

## The app icon

### An Icon Composer document is a folder of SVG layers and one settings file

A `.icon` document holds `icon.json` and an `Assets` folder of layers, each drawn on a canvas of 1024 by 1024. `icon.json` has a `fill` (the plate behind the layers), a list of `groups` from front to back, and `supported-platforms`. A group has its `layers` (`image-name`, `name`, `glass`), a `shadow` and an optional `translucency`. macOS draws the rounded plate, the glass edges and the shadows itself, and keeps an SVG's own `fill-opacity`. The format has no published specification.

- **Checked:** By hand, 27.2.1 with Xcode 27.2, 2026-12-17: `scripts/icon.sh Resources`, which draws it with `ictool`, a tool inside Xcode's Icon Composer app that opens no window.
- **Used by:** `Resources/AppIcon.icon`, `scripts/icon.sh`.
- **Recheck when:** Xcode is updated.

### actool compiles an icon document straight into a bundle's resources

`xcrun actool <name>.icon --compile <folder> --app-icon <name>` writes `<name>.icns` and `Assets.car` into the folder, with no asset catalog around the document. The app's `Info.plist` needs `CFBundleIconFile` and `CFBundleIconName`, both set to the name. `actool` comes with Xcode and not with the command line tools. In dark appearance macOS recolours a white layer by itself and leaves a coloured one as drawn.

- **Checked:** By hand, 27.2.1 with Xcode 27.2, 2026-12-17: `scripts/build.sh`, then `scripts/probe-settings-window.sh about` at `55c0ff3`, whose page shows the icon. Not checked: Finder and the permission lists.
- **Used by:** `scripts/build.sh`, `Resources/Info.plist`.
- **Recheck when:** Xcode is updated.

### An app icon has a margin of 100 points in 1024

In the picture macOS gives for an app, the rounded square starts 100 points in from each side of 1024. Its soft shadow reaches to 67 points from the edge. Small pictures round this: 12 pixels of 128, with the shadow to 6. Asked for 64 or less, macOS gives the picture of 128 pixels.

- **Checked:** By hand, 27.2.1, 2026-12-23: `NSWorkspace.shared.icon(forFile:)` for seven apps, drawn at six sizes, reading the alpha along the middle row and column. All gave the same numbers. An old icon with a shape of its own can have another margin.
- **Used by:** `AppIconCache`, which cuts off 84 of the 100 points.

## Settings on disk

### A suite name that is an absolute path is stored at that path

`UserDefaults(suiteName:)` with an absolute path that has no extension reads and writes `<path>.plist`, and nothing goes to `Library/Preferences`. Tests need that. After `removePersistentDomain(forName:)` on a domain that was written to, macOS leaves an empty file for it, seconds later and after the process has gone, so no test could clean up behind an ordinary suite name.

- **Checked:** By hand, 27.2, 2026-12-17: `swift test --disable-sandbox --filter SettingsStoreTests`, wait 10 seconds, then `ls ~/Library/Preferences | grep GlazierTests` prints nothing.
- **Used by:** `TemporaryDefaults`.

### macOS keeps a menu bar item's visibility in the app's settings

AppKit stores whether an `NSStatusItem` is shown in the app's own domain, under a key the app never wrote: `NSStatusItem VisibleCC Item-0`. Two copies of an app with one bundle ID share it. So a second copy, such as the preview, never sets `isVisible`: it might hide the item of the app in use.

- **Checked:** By hand, 27.2, 2026-12-19: `defaults read com.yukisaitoo.Glazier` lists the key, and a preview that never sets `isVisible` leaves the domain as it was. Not checked: that setting `isVisible` writes the key.
- **Used by:** `PreviewSession`. `MenuBarItem` sets it from Glazier's own setting at every launch, so the two cannot disagree for long.

### A change to another app's preferences is seen at the next read

`CFPreferencesCopyAppValue` gives the new value once another process has changed a key, with no call to `CFPreferencesAppSynchronize` in between. For a domain named by an absolute path that does not hold: the process keeps the value it read first, also after the synchronize call. `SystemTiling` makes the call all the same.

- **Checked:** By hand, 27.2.1, 2026-12-23: a small C program that read a key, ran `defaults write` and read again. Not checked: `com.apple.WindowManager` itself, changed in System Settings.
- **Used by:** `SystemTiling`.
- **Recheck when:** the Window Snapping page says that macOS tiles windows after that was switched off, or the other way round.

## The log

### Notice lines last a day or two, info lines minutes

A line at the default level (notice) or above goes to disk and can be read a day or two later. An info line stays in memory and is gone within minutes on a busy Mac. What has to be read back later is written as a notice. macOS seems to drop lines when its store is full and not at an age, so both times vary.

- **Checked:** By hand, 27.2.1, 2026-12-23: `/usr/bin/log show --last 7d --info --predicate 'subsystem == "com.yukisaitoo.Glazier"' --style compact | head`, and the time of the first line of each level: info 5 and 14 minutes old, notice 34 and 41 hours.
- **Used by:** `OutcomeRecorder`, `scripts/report.py`, which copies the lines before macOS drops them.
- **Recheck when:** `scripts/report.py` says that lines are missing between two runs a day apart.

### Debug lines are not collected unless something listens

macOS loses debug lines, and `OSLog.isEnabled(type: .debug)` is false, until `log stream --level debug` runs. So a line that is expensive to build asks first.

- **Checked:** By hand, 27.2.1, 2026-12-23: `/usr/bin/log show --last 1h --info --debug` with the app's subsystem lists no debug line. Also `man 5 os_log`.
- **Used by:** `Logger.debugEnabled` in `WindowTracking`.

### An app call that timed out during sleep says nothing about the app

"AX call timed out after 60s" lines that come in a burst within one millisecond are written as the Mac wakes by itself for a moment. They don't mean that an app hangs. `scripts/report.py` marks the lines that fall in such a time.

- **Checked:** By hand, 27.2.1, 2026-12-23: twelve lines in two bursts, both within a dark wake in `pmset -g log`. Not checked: the cause.
- **Used by:** whoever reads the report.
