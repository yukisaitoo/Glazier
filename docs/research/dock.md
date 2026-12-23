# The Dock

What Glazier reads from the Dock's process through Accessibility: its row of icons, for Dock previews and for the unread count on a switcher tile. None of it is documented by Apple. `scripts/doctor.sh` has a check named `dock icon list` that reads all of it, and `scripts/probe-dock-hover.sh` watches a hover.

## The Dock lists its icons through Accessibility

- **Rule:** The Dock's application element has one child with the role `AXList`: its row of icons. Each icon of an app is a child of that list with the subrole `AXApplicationDockItem`, and answers `AXIsApplicationRunning` (a boolean), `AXURL` (the app's bundle), `AXTitle`, `AXPosition` and `AXSize`. The frame's origin is the top left of the main display. The list answers `AXSelectedChildren`, which is empty while the pointer is not on an icon. The real Dock is the process with the bundle ID `com.apple.dock` that runs from `/System/Library/CoreServices/Dock.app`: any app can claim the bundle ID.
- **Evidence:** `AltTab: src/events/DockEvents.swift` (`isDock`, `currentList`), `src/dock-previews/DockPreviews.swift` (`readItem`). Read here by `DockTree` in `Sources/AppShell/Probes/DockTree.swift`.
- **How verified:** VERIFIED (command) `scripts/doctor.sh`, check `dock icon list`: "10 icons, 7 of them apps, 6 running, 6 of those with a URL and a frame, 0 selected now, hover subscription: AXError 0". The Dock was hidden at the time, so the frames are read from a hidden Dock too.
- **Verified on:** macOS 27.2.1 (26B131), 2026-12-21.
- **Recheck when:** macOS is updated. The check fails when the list, the subrole or one of the attributes is gone.
- **Relied on by:** `WindowTracking` (`DockEvents`, `Applications.refreshBadgesAsync`), for the unread count on a switcher tile and for Dock previews.

## The Dock tells an observer when the icon under the pointer changes

- **Rule:** An `AXObserver` on the Dock's process, asked for `kAXSelectedChildrenChangedNotification` on the icon list, is called each time the pointer comes onto or leaves an icon. The icon is then the first of the list's `AXSelectedChildren`.
- **Evidence:** `AltTab: src/events/DockEvents.swift` (`subscribeHover`, `handleEvent`). The fork's Dock previews were written between 2026-11-30 and 2026-12-06, on a Mac that had macOS 27.2.1 since 2026-11-11, which suggests it worked there. Against that: `AltTab: src/macos/MissionControl.swift` records that the Dock on macOS 27 accepts the `AXExpose*` subscriptions on the same observer and never posts them, so an accepted subscription proves nothing.
- **How verified:** `VERIFIED (command)`: the release build at `827a94c` wrote `the Dock reported a hover` to its log at 19:38 on 2026-12-21, in the owner's own use, and `Dock preview shown for process 693` at 19:42 (`/usr/bin/log show --last 45m --info --predicate 'subsystem == "com.yukisaitoo.Glazier" AND category == "switcher"'`). The first line is written when the notification arrives, the second after the list's selected child was read and named a running app. `scripts/probe-dock-hover.sh` was never run.
- **Verified on:** macOS 27.2.1, 2026-12-21.
- **Recheck when:** macOS is updated.
- **Relied on by:** `WindowTracking` (`DockEvents.subscribeHover`, `handleEvent`) and through it `Switcher` (`DockPreviews`), built without the probe on the owner's word. The release build writes `the Dock reported a hover` to its log, category `switcher`, the first time the notification comes in a run: that line, after the owner has rested the pointer on a Dock icon, verifies the rule, and its absence then says the Dock is silent.

## The Dock's label starts within 8 points of the icon

- **Rule:** The label with the app's name that the Dock shows beside the icon under the pointer begins less than 8 points from the icon's Accessibility frame. A panel of ours over the Dock covers the label, but one that begins 8 points from the icon leaves the end of it showing.
- **Evidence:** The owner saw the label stick out behind a Dock preview 8 points from the icon, in the build at `35ab56f`.
- **How verified:** `VERIFIED (command)`: rest the pointer on a Dock icon in the build at `069b111`, which has a gap of 4 points. The owner did and saw no label. Its frame was not measured, so where exactly it begins is not known.
- **Verified on:** macOS 27.2.1, 2026-12-23, with the Dock on the left, icons of 35 points and no magnification.
- **Recheck when:** macOS is updated, or the label shows again.
- **Relied on by:** `Switcher` (`DockPreviewsPolicy.gap`).

## An icon's unread count is its `AXStatusLabel`

- **Rule:** A Dock icon with a red badge answers the attribute `AXStatusLabel` with the badge's text. An icon without one has no such attribute.
- **Evidence:** `AltTab: src/macos/api-wrappers/ApplicationServices.HIServices.framework.swift:17`, `src/window-model/Applications.swift` (`refreshBadges`).
- **How verified:** UNVERIFIED (read in source). The `dock icon list` check counts the icons that answer it: 0 of 7 on 2026-12-21, when no app showed a badge. A run while an app shows one settles it.
- **Verified on:** not yet.
- **Recheck when:** macOS is updated.
- **Relied on by:** `WindowTracking` (`Applications.refreshBadgesAsync`), read while the switcher's panel is up, at most once a second, for the badge on a tile's app icon.

## The Dock makes a new icon list now and then, and the old one goes silent

- **Rule:** After a wake, a change of displays, a change of a Dock setting or a Dock relaunch, the Dock's icon list is a new element. An observer still subscribed to the old one gets no error and no more notifications. A relaunched Dock is also a new process.
- **Evidence:** `AltTab: src/events/DockEvents.swift` (`checkHoverSubscription`, which compares the current list with the subscribed one by `CFEqual` on each app activation, on wake, on a screen change and on a Dock launch, each time at once and again 3 seconds later).
- **How verified:** UNVERIFIED (read in source). `scripts/probe-dock-hover.sh` writes, with each notification, whether the list is still the one it subscribed to.
- **Verified on:** not yet.
- **Recheck when:** macOS is updated.
- **Relied on by:** nothing yet.

## The Dock's row of icons is rebuilt, and the old one goes silent

- **Rule:** The Dock makes its `AXList` of icons anew after a wake, a change of displays, a change of a Dock setting and its own relaunch. An observer subscribed on the old list gets no error and no more notifications. So the subscription is checked, by comparing the Dock's current list with the subscribed one, on wake, on a screen change and whenever another app comes to the front (a Dock setting is changed in System Settings, and leaving it activates another app), and once more 3 seconds after the first two and after a Dock launch, when the Dock may still be building its list.
- **Evidence:** `AltTab: src/dock-previews/DockPreviews.swift` (`dockMayHaveRebuiltList`, `settleDelay`), `src/events/DockEvents.swift` (`checkHoverSubscription`).
- **How verified:** `UNVERIFIED (read in source)`.
- **Verified on:** not yet.
- **Recheck when:** Dock previews stop showing after a wake or a display change.
- **Relied on by:** `WindowTracking` (`DockEvents.dockMayHaveRebuiltList`, called from `SleepWakeEvents`, `ScreensEvents` and `WindowServerEvents`).
