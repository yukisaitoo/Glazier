# The Dock

What Glazier reads from the Dock's process through Accessibility: its row of icons, for the Dock previews and for the unread count on a switcher tile. Apple documents none of it.

## The Dock lists its icons through Accessibility

The Dock's application element has one child with the role `AXList`: its row of icons. The icon of an app is a child of that list with the subrole `AXApplicationDockItem`. It answers `AXIsApplicationRunning`, `AXURL` (the app's bundle), `AXTitle`, `AXPosition` and `AXSize`, with the origin at the top left of the main display. The list answers `AXSelectedChildren`, which is empty while the pointer is on no icon. A hidden Dock answers all of this too.

Any app can claim the bundle ID `com.apple.dock`. The real Dock is the one that runs from `/System/Library/CoreServices/Dock.app`.

- **Checked:** By hand, 27.2.1, 2026-12-21: `scripts/doctor.sh`, check `dock icon list`, which fails when the list, the subrole or an attribute is gone.
- **Used by:** `DockEvents`, `Applications.refreshBadgesAsync`, `DockTree`.

## The Dock tells an observer when the icon under the pointer changes

An `AXObserver` on the Dock, asked for `kAXSelectedChildrenChangedNotification` on the icon list, is called each time the pointer comes onto an icon or leaves it. The icon is then the first of the list's `AXSelectedChildren`.

That macOS accepts a subscription proves nothing: the Dock also accepts the `AXExpose*` ones and never sends them.

- **Checked:** By hand, 27.2.1, 2026-12-21: rest the pointer on a Dock icon. The first time in a run, the log has `the Dock reported a hover`, category `switcher`.
- **Used by:** `DockEvents`, `DockPreviews`.
- **Recheck when:** that line is missing after a hover.

## The Dock's row of icons is rebuilt, and the old one goes silent

The Dock makes its list of icons anew after a wake, a change of displays, a change of a Dock setting and its own relaunch. An observer on the old list gets no error and no more notifications. A relaunched Dock is also a new process.

So the current list is compared with the subscribed one on wake, on a screen change, and whenever another app comes to the front: a Dock setting is changed in System Settings, and leaving it brings another app forward. After the first two and after a Dock launch it is compared once more 3 seconds later, since the Dock may still be building its list.

- **Checked:** Not checked, `AltTab: src/dock-previews/DockPreviews.swift` (`dockMayHaveRebuiltList`), `src/events/DockEvents.swift` (`checkHoverSubscription`). `scripts/probe-dock-hover.sh` at `4431116` writes with each hover whether the list is still the one it subscribed to. It has not been run.
- **Used by:** `DockEvents.dockMayHaveRebuiltList`.
- **Recheck when:** Dock previews stop showing after a wake or a change of displays.

## The Dock's label starts within 8 points of the icon

The label with the app's name that the Dock shows beside an icon begins less than 8 points from the icon's Accessibility frame. A panel over the Dock covers the label, but one that begins 8 points from the icon leaves the end of it showing. A gap of 4 points does not.

- **Checked:** By hand, 27.2.1, 2026-12-23, Dock on the left, icons of 35 points, no magnification: rest the pointer on an icon and look for the label behind the preview. Its frame was not measured.
- **Used by:** `DockPreviewsPolicy.gap`.
- **Recheck when:** the label shows again.

## An icon's unread count is its `AXStatusLabel`

An icon with a red badge answers `AXStatusLabel` with the badge's text. One without a badge has no such attribute.

- **Checked:** Not checked, `AltTab: src/window-model/Applications.swift` (`refreshBadges`). The check `dock icon list` in `scripts/doctor.sh` counts the icons that answer it: a run while an app shows a badge settles it.
- **Used by:** `Applications.refreshBadgesAsync`, at most once a second while the switcher is up.
