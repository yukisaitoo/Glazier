# Decisions

The choices that shaped Glazier and are not obvious from the code, each with its reason.

## The project

| Decision | Why |
| --- | --- |
| GPL-3.0. | The code from AltTab requires it. |
| macOS 27 on Apple Silicon only. | One version of macOS means one set of facts about its private interfaces. |
| A personal app with public source: no auto-update, no localisation. | It keeps the app small and the build a single script. |
| The download is a zip signed with the self-signed certificate and not notarized. | Notarizing needs a paid Apple Developer membership. The price is that macOS blocks the first launch until the user clicks Open Anyway. |
| SwiftPM and a bundling script. No Xcode project. Xcode must still be installed. | With no notarization or localisation the script covers signing. The app icon is compiled by `actool`, which ships inside Xcode. |
| Swift 6 mode for every module but `WindowTracking`, which stays in Swift 5 mode. | Its threading is tuned by hand and measured. |
| Code that came from AltTab, Rectangle and InstantSpaceSwitcher is maintained here and not kept in step with theirs. | They serve many more systems and uses than Glazier does, so the code has to differ. The credit and the licences stay: `NOTICES.md`. |
| Glazier does not aim to have every feature of the three apps. Left out on purpose: more snap layouts, gaps, moving a window to another display or Space, a jump to Space N, search, filters and several shortcuts in the switcher, and a list of apps to ignore when snapping. | It holds what its owner uses, which keeps it small. The three apps have the rest. |
| New tests in Swift Testing. Tests carried from AltTab stay XCTest. | Both run under `swift test`, and rewriting carried tests buys nothing. |
| A rare case gets code only once `scripts/report.py` or the owner has seen it. | Every extra case is more code, which can bring faults of its own. What can lose work or leave the keyboard or the pointer stuck is fixed however it is found. |
| One app. The live checks run in a test copy of it with the same bundle ID, built by `scripts/build.sh --test`, which only starts with `--probe` or `--preview`. | A second app with its own bundle ID needs its own permissions and settings and can act on the same keys. The test copy keeps the tooling out of the app in use. |
| The app writes one line to macOS's log for each thing the user did, with how it ended. No titles and no typed keys, no file of its own, and nothing until the action is over. | Everyday use shows real faults that a staged check does not. The lines stay on the Mac: Glazier makes no network connection. |
| Nothing lets another process run an action in the app. | An app that holds Accessibility should not take orders from other processes. |
| A built app carries `LICENSE` and `NOTICES.md`. | The MIT licences ask for their notice in every copy. |

## Start-up and permissions

| Decision | Why |
| --- | --- |
| Losing Accessibility while running starts the app again, into onboarding. | One start-up path, and ending the process is the sure way to remove an event tap. |
| Onboarding asks for both permissions, one step at a time, and closes itself when nothing is left. It has no finished state. | The app could never show one: once nothing is left the window is closed. |
| Screen Recording is required, as Accessibility is. No feature starts without both. | A permission that could be skipped needed a second way through setup, and left the features off without saying so when the window was closed on that step. |
| Losing Screen Recording while running stops only the pictures of windows. The next launch stops at onboarding. | Snapping and switching still work without it, and starting again in the middle of the user's work would help nobody. |

## Settings

| Decision | Why |
| --- | --- |
| A feature's on and off switch is the first row of its own page. General holds none. | A feature and everything about it are in one place. |
| A feature's shortcuts are at the end of its own page. There is no page for shortcuts alone. | A feature and everything about it are in one place. |
| Restore Default Shortcuts resets the shortcuts of the page it is on and no others. | A button changes only what the user can see beside it. |
| The Window Switcher page lists the switcher's keys as plain text. | They cannot be changed, and a list is how a user learns them. |
| Opening Settings has no shortcut. | It is in the menu, and opening the app again opens it too. |
| The sidebar has plain system symbols, and nothing on a page is drawn by hand where a standard control exists. | It should read as part of macOS. |
| Settings and setup use standard controls, which macOS adapts for VoiceOver, Increase Contrast and Reduce Motion. In what Glazier draws itself, the switcher and its tiles have names for VoiceOver, and the snap preview follows Reduce Motion. | Standard controls get this right without extra code. Checked so far: how the standard controls look with increased contrast. Not tried: VoiceOver in the drawn panels. |

## Spaces

| Decision | Why |
| --- | --- |
| Every Space switch is instant. There is no slide. | One behaviour, and nothing that has to know when a slide has ended. |
| Mission Control is told from the window manager's overlay windows, in `DesktopModel`. | On macOS 27 the Dock's own windows no longer show it. |
| The Space number box has one setting. It stays up 0.6 seconds and never shows in Mission Control. | A duration and a second switch were tuning values, not choices. |
| Picking a window on another Space goes there with the faked swipe of the Space shortcuts, one Space at a time, each step waiting for the one before. | macOS 27.3 closed every way to go there in one step. Swipes sent all at once can run past the last Space. A pick of a full screen window, or of one on another display than the pointer, is left to macOS, which slides. |
| `DesktopModel` reads each display's Spaces straight from the window server for a jump. | A jump needs them fresh, and the tracking engine's copy can be a few milliseconds old. |

## Window snapping

| Decision | Why |
| --- | --- |
| `Snapping` works in the desktop model's coordinates, with the origin at the top left. | Accessibility and the window server use the same, so a frame needs no conversion. |
| A feature acts on a window through `Desktop.act(on:)`, which hands a block a small set of reads and writes on the tracking's scheduler. The block never throws. | The Accessibility element stays in `WindowTracking`, and a test can stand a made-up window in. |
| Drag to snap reads the window server for the window under the pointer, on the tap thread, and does not wait for the model. | A mouse event at the session tap does not name its window. |
| A snapped window that is dragged away always gets its old size back, unless it was moved or resized since. No setting. | It is what a user expects, and a resize after a snap says the new size is wanted. |
| Escape does not cancel a drag. | It needs a tap that listens to the keyboard, which may bring another permission prompt. |

## Window switcher

| Decision | Why |
| --- | --- |
| The switcher is on Command Tab, taken from macOS, and its keys are fixed. | One switcher, on the keys the hand already knows. |
| `Switcher` owns macOS's switch for Command Tab, and gives it back on every way out. No helper process watches for a crash: the next launch repairs it. | A helper is a second program to sign and keep alive for a rare case. |
| Q only asks an app to quit. Ending it without asking is on Option Q. | The switcher can cover the app's question about unsaved work, so Q can look as if it did nothing, and pressing it again must not lose that work. |
| Windows are listed in alphabetical order, with no tiles for apps without windows. Dock previews have none either. | A fixed order means a window is always in the same place. A preview shows an app's windows, so an app without any has nothing to preview. |
| Opening the switcher also starts a full check of every window, after the panel is drawn. Dock previews do not start one. | The list is kept from events, and events can be missed: those of a Space change are partly ignored on purpose. What the check finds can make a tile appear or move just after the panel does. |
| The switcher waits, invisible, until the pictures of all the windows in view are fresh, at most 0.3 seconds. | A window that plays a video would show its old picture and then jump. The owner prefers the wait. With more than about six windows the time runs out first, and the rest are replaced as they land. |
| Where the widest tile is too narrow for its picture to fill the height, as at the size Large, the tiles are made shorter and not wider. | Wider tiles would put two in a row on a laptop and not three, so that four windows show before the list scrolls, and not six. |
| An app exception has three yes or no rules: hide from the switcher, send Command Tab to the app, leave out of Dock previews. | A rule that depends on full screen is hard to explain and easy to get wrong. |
| The built-in exceptions hide FaceTime and leave Command Tab to remote desktop and virtual machine apps. | FaceTime's call window is not a window to switch to, and Command Tab pressed in a remote session is meant for the other computer. |
| The exceptions list is stored only when it differs from the built-in one. | Otherwise the first change freezes that day's built-in list into the settings. |
| Dock previews work with the switcher off, and their settings stay on its page. | Someone who wants macOS's Command Tab may still want them. They share the app exceptions with the switcher, and a page of their own would hold three settings. |
| Dock previews have a size of their own, apart from the switcher's. | They work with the switcher off, and a small panel beside an icon and a panel that fills much of the screen are not wanted at the same size. |
| Running the same app twice is not supported in Dock previews: both of its icons show the windows of one copy. | It is rare, and what can be read from the Dock does not say which copy an icon stands for. |
| Q leaves Finder alone. | A quit Finder takes the desktop's icons with it until it is opened again. |
| A background tab is told by its Space alone, and nobody works out which tabs belong together. Right after a new tab opens, its window is missing for about a quarter of a second. | macOS gives only the tab in front a Space. Grouping tabs by other signs takes some 3,000 lines, and a wrong guess hides a real window. |
| Until a window has been used, its place in the order of use is the order in which it was found after the start. | Guessing it from how windows lie on the screen only mattered for the first Dock preview after a start. |
| A click in the moment before the switcher can be seen picks nothing. | It would act on a window the user has not been shown. Keys typed ahead do count, since they do not depend on where a tile is. |
| Dock previews follow the pointer with a global monitor that runs only while a preview is up. | It adds no event tap and polls nothing. |
