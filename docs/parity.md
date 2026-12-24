# Parity with the source apps

Glazier is built from three apps: InstantSpaceSwitcher for Space switching, Rectangle for window snapping and AltTab for the window switcher. This file says what Glazier has from each of them and what it leaves out. A feature under "In Glazier" is in the app, and its note says how it differs from the source app where it does. A feature under "Not in Glazier" is not in the app, and its note gives a reason only where there is one. The last section covers what is Glazier's own. Where the code came from is in `upstream.md`.

## Space switching (from InstantSpaceSwitcher)

### In Glazier

| Feature | How it differs |
| --- | --- |
| Previous and next Space by shortcut | Control Command with Left or Right by default. The keys can be changed on the Shortcuts page. |
| Instant switch | Every switch is instant. There is no slide and no setting for one. |
| A trackpad swipe becomes an instant switch | "Also apply to trackpad swipes", off by default. A swipe is left alone while App Exposé is open. |
| The Space number in a box after a switch | "Show the Space number after switching", off by default. |
| The box is not shown while Mission Control is open | |
| Mission Control detection | Not a setting and not called experimental. One check, shared with snapping and the switcher, reads Mission Control, App Exposé and Show Desktop from the window manager's overlay windows. |
| Values set only with `defaults write` | Kept out of Settings, under keys that start with `spaces.`. `spaces.overlayDetection` set to false stops a swipe being left alone during App Exposé. |

### Not in Glazier

| Feature | Note |
| --- | --- |
| Smooth switch (a sped-up slide) | Every switch is instant. |
| Jump to Space N by shortcut | |
| Last-used Space | |
| Carry a held window across a switch | |
| Command-line tool | Nothing lets another process run an action in Glazier. |

## Window snapping (from Rectangle)

### In Glazier

| Feature | How it differs |
| --- | --- |
| Left, right, top and bottom half | Control Option with an arrow key by default. |
| Maximize | Named "Fill the screen". Control Option Return by default. |
| Repeat a shortcut to cycle sizes | Rectangle has seven repeat modes. Glazier has one: a repeated half shortcut goes from a half to two thirds to one third. A switch turns it off, and a repeated press then gives the half again. |
| Drag to a screen edge to snap, with a preview | The top edge fills the screen, a side edge gives that half, and the top or bottom end of a side edge gives the top or bottom half. The corners and the bottom edge give nothing of their own. A switch turns it off. |
| A snapped window dragged away gets its old size back | Always, with no setting, unless the window was moved or resized since the snap. |
| Pause while Mission Control is open | App Exposé and Show Desktop too. |
| Skip full-screen windows | |

### Not in Glazier

| Feature | Note |
| --- | --- |
| Center half | |
| Corner quarters | |
| Thirds and two thirds by shortcut | A repeated half shortcut still reaches two thirds and one third. |
| Almost maximize, maximize height | |
| Center | |
| Restore previous size by shortcut | A snapped window dragged away still gets its size back. |
| Next and previous display | Needs a second display to be worth having. |
| Jump to display 1 to 9 | Same. |
| Larger and smaller | |
| Move to the left, right, top or bottom edge | |
| Gaps between windows and at screen edges | |
| Per-app ignore list | |
| Fourths, sixths, vertical thirds | |
| Eighths, ninths, twelfths, sixteenths | |
| Center prominently, a fixed "specified" size | |
| Double or halve width and height | |
| Tile all, rows, columns, cascade | |
| Stack cycling and its badge | |
| Todo mode (a reserved sidebar for one app) | |
| Act on the screen under the pointer | |
| Several actions on one key | |
| Mouse-button shortcuts | |
| Double-click title bar action | |
| Green button override | |
| An action applied to every new window | |
| Cooperative corner resize | |
| Resize animations | |
| Overlap offset, Windows-style halves | |
| Stage Manager strip sizing | |
| Combined display mode | Only matters when displays share Spaces. |
| Haptic feedback on snap | |
| URL scheme | Nothing lets another process run an action in Glazier. |
| Settings import and export | |
| About 40 hidden preferences | Each one that matters is a setting or a fixed choice. |

## Window switcher (from AltTab)

### In Glazier

| Feature | How it differs |
| --- | --- |
| A switcher with a picture of each window | Lists windows, not apps. |
| Takes Command Tab from macOS | Always Command Tab, and Command Shift Tab to go back: the keys cannot be changed. macOS's Command Tab and Command Shift Tab are switched off while the switcher is on, and given back when Glazier quits or the switcher is turned off. After a crash or a force quit, starting Glazier again gives them back. |
| What letting go of Command does | "Keep the switcher open after releasing Command", on by default: the panel stays, and Return or a click chooses. Off: letting go chooses the selected window. |
| The panel waits for fresh pictures | Of every window in view that is not minimised or hidden, at most 0.3 seconds. AltTab waits for the selected window only, at most a tenth of a second. |
| Keys inside the switcher | Tab and the arrow keys move, Shift Tab goes back, Return chooses, Escape closes, W closes the window, M minimises or restores it, F enters or exits full screen, Q quits its app, and Option Q force quits it. They work with Command held or let go. They cannot be changed: the Shortcuts page lists them. |
| Option Q ends the app | It ends the app without asking it, so its unsaved work is lost. Q only ever asks, however often it is pressed. In AltTab a second Q ends the app. Finder is left alone by both keys, and so is an app that macOS starts again after such an exit: most of those come back after being ended, and quit normally with Q. |
| Putting right a lost release of Command | Only a check, at each key, of whether Command is really still down. |
| The list of windows | Every window: on every Space and screen, minimised, of hidden apps and in full screen. Background tabs are left out. Ordered by app name, then title, then the older window first. |
| Size setting | Small, Medium or Large. |
| "Show on" setting for several displays | Active screen, screen with the pointer, or screen with the menu bar. |
| App exceptions | Three independent yes or no rules per app: hide from the switcher, send Command Tab to the app while it is in front, leave out of Dock previews. A built-in list covers FaceTime and the common remote desktop and virtual machine apps. |
| Window buttons on each tile | Close, minimise and full screen, each with a tooltip that names it. |
| The Dock's unread count on a tile | |
| Minimised windows and windows of hidden apps dimmed | |
| Tooltip with the whole title | Only for a title that is cut short, in the switcher and in Dock previews. |
| "+N more" under a list that does not fit | AltTab only has the scroller. |
| VoiceOver reads each tile | The window's title, then the app's name and unread count. |
| Click picks, click outside closes, scroll | |
| Highlight under the pointer | After the panel opens or a key moves the selection, the pointer has to travel a little before a tile lights up. |
| Window titles | A tile shows its window's title. There is no setting for it. |
| Dock icon hover previews | "Show an app's windows on hover", with window buttons, "+N more", and a choice of windows from all Spaces or the current Space. They work with the window switcher on or off. A preview shows once every picture in it is fresh and the app's icon is there, where the fork's could show an old one first. |
| Per-app windows panel | It is what a Dock hover shows. Nothing else opens it. |
| Pictures need Screen Recording, which cannot be skipped | AltTab can go without it. Here it is required to start. When it is taken away from the running app, tiles show app icons and the menu bar menu offers to allow it. |

### Not in Glazier

| Feature | Note |
| --- | --- |
| Changing the switcher's shortcut | |
| Changing the keys inside the switcher | |
| Holding Command Tab keeps moving | An arrow key held down does keep moving. |
| H hides or shows the app | |
| Middle click closes a window | |
| Apps with no open window shown | |
| "Hide when no open window" exception | Apps with no open window are never listed. |
| Command Tab off for an app "in full screen only" | An app's Command Tab rule is yes or no. |
| Switcher order setting | |
| Filter settings (Spaces, screens, minimised, hidden, full screen) | Every window is listed. |
| Window title setting | |
| Status icons, Space number labels on tiles | |
| Display delay | |
| Fade-out animation setting | |
| Right-to-left layout, localisations | |
| Debug logs window | Glazier writes to the system log. |
| Main-thread stall watchdog | |
| Snapshot mode for UI checks | The UI is checked by drawing it offscreen in tests. |
| Updates, crash reporting, the paid tier, search, multiple shortcuts, settings export, the feedback window | |

## Glazier's own

### In Glazier

| Feature | Note |
| --- | --- |
| Picking a window on another Space goes there instantly, then focuses it | From the switcher and from a Dock preview, while Space switching is on. A minimised window, a window of a hidden app and a full-screen Space are left to macOS, which slides. `spaces.jumpsToPickedWindow` set to false with `defaults write` turns it off. |
| One menu bar item | About, Settings and Quit, plus a line to finish setting up or to allow Screen Recording while one is missing. It replaces each source app's own. |
| Show in menu bar | With the item hidden, opening the app again opens Settings, or setup while that is unfinished. |
| Open at Login | One setting for the whole app, through `SMAppService`. |
| One Settings window | Pages: General, Window Snapping, Window Switcher, Spaces, Shortcuts, Permissions, About. Each feature has its own on and off switch at the top of its page. The pages are SwiftUI. It opens from the menu bar menu and by opening the app again. |
| One Shortcuts page | Every shortcut in the app. The snapping and Space shortcuts can be changed, and a shortcut that clashes with another, with macOS or with another app gets a sentence that says so. Restore Defaults. The switcher's keys are listed and cannot be changed. |
| One onboarding window | For the two permissions: Device Control and Data Access (called Accessibility before macOS 27), and Screen & System Audio Recording. Both are required. |

### Not in Glazier

| Feature | Note |
| --- | --- |
| Move a window to another Space | Neither source app does it. |
| A shortcut to open Settings | |
| Import of settings from the three source apps | |
| VoiceOver, Increase Contrast and Reduce Motion work beyond what the drawn panels have now | Settings and onboarding are standard controls, which macOS reads by itself. |
| A notarized download, auto-update | Glazier is built from source. |
