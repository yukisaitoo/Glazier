# Parity with the source apps

What Glazier has from InstantSpaceSwitcher (Space switching), Rectangle (window snapping) and AltTab (the window switcher), and what it leaves out. Where the code came from is in `upstream.md`, and the reasons for the larger choices are in `decisions.md`.

## Space switching, from InstantSpaceSwitcher

| In Glazier | How it differs |
| --- | --- |
| Previous and next Space by shortcut | Control Command with Left or Right by default. |
| Instant switch | Always. There is no slide and no setting for one. |
| A trackpad swipe becomes an instant switch | "Also apply to trackpad swipes", off by default. A swipe is left alone while App Exposé is open. |
| The Space number in a box after a switch | "Show the Space number after switching", off by default. Not shown in Mission Control. |
| Mission Control detection | Not a setting. One check for the whole app, which also tells App Exposé and Show Desktop. |
| Values set only with `defaults write` | `spaces.overlayDetection` set to false stops swipes being left alone in App Exposé. |

**Not in Glazier:** the smooth switch (a sped-up slide), jump to Space N, last-used Space, carrying a held window across a switch, the command-line tool (nothing lets another process run an action in Glazier).

## Window snapping, from Rectangle

| In Glazier | How it differs |
| --- | --- |
| Left, right, top and bottom half | Control Option with an arrow key by default. |
| Maximize | Named "Fill the screen". Control Option Return by default. |
| Repeat a shortcut to cycle sizes | One mode of Rectangle's seven: half, two thirds, one third. A switch turns it off, and a repeated press then gives the half again. |
| Drag to a screen edge to snap, with a preview | The top edge fills the screen and a side edge gives that half. The top and bottom ends of a side edge give the top and bottom half. The bottom edge gives nothing. A switch turns it off. |
| A snapped window dragged away gets its old size back | Always, unless the window was moved or resized since the snap. |
| Pause while Mission Control is open | App Exposé and Show Desktop too. |
| Skip full screen windows | For a shortcut as well as for a drag. |

**Not in Glazier:**

- **Layouts:** center half, corner quarters, thirds and two thirds by shortcut (a repeated half still reaches them), fourths, sixths, vertical thirds, eighths, ninths, twelfths, sixteenths, almost maximize, maximize height, center, center prominently, a fixed "specified" size, Windows-style halves, overlap offset.
- **Moving and sizing:** larger and smaller, double or halve width and height, move to an edge, restore the previous size by shortcut (dragging the window away still does it), cooperative corner resize.
- **Displays:** next and previous display and display 1 to 9 (they need a second display to be worth having), act on the screen under the pointer, combined display mode (it matters only when displays share Spaces).
- **Many windows:** tile all, rows, columns, cascade, stack cycling and its badge, Todo mode, an action for every new window.
- **Ways to start an action:** several actions on one key, mouse button shortcuts, double-click on a title bar, the green button, the URL scheme (nothing lets another process run an action in Glazier).
- **The rest:** gaps, a list of apps to ignore, animations, haptic feedback, Stage Manager strip sizing, settings import and export, about 40 hidden preferences (each one that matters is a setting or a fixed choice).

## The window switcher, from AltTab

| In Glazier | How it differs |
| --- | --- |
| A switcher with a picture of each window | It lists windows, not apps. A title is always shown. |
| Takes Command Tab from macOS | Always Command Tab, and Command Shift Tab to go back. macOS's own are off while the switcher is on, and given back when it is turned off or Glazier quits. After a crash or a force quit, starting Glazier again gives them back. |
| What letting go of Command does | "Keep the switcher open after releasing Command", on by default: Return or a click chooses. Off: letting go chooses the selected window. |
| The panel waits for fresh pictures | Of every window in view that is not minimised or hidden, at most 0.3 seconds. AltTab waits for the selected window only, at most 0.1 seconds. |
| Keys inside the switcher | Fixed, and listed on the Shortcuts page. They work with Command held or let go. |
| Option Q ends the app | Without asking it, so unsaved work is lost. Q only ever asks, where in AltTab a second Q ends the app. Both leave Finder alone, and an app that macOS would start again after such an exit. |
| A lost release of Command | Put right by a check at each key of whether Command is still down, and by nothing else. |
| The list of windows | Every window: on every Space and screen, minimised, of hidden apps, in full screen. Background tabs are left out. In order of app name, then title, then age. |
| Size | Small, Medium or Large. |
| "Show on" for several displays | Active screen, screen with the pointer, or screen with the menu bar. |
| App exceptions | Three yes or no rules for each app: hide from the switcher, send Command Tab to the app while it is in front, leave out of Dock previews. |
| On a tile | Close, minimise and full screen buttons, the Dock's unread count, a tooltip with the whole of a title that is cut short. Minimised windows and those of hidden apps are dimmed. VoiceOver reads the title, the app's name and the unread count. |
| "+N more" under a list that does not fit | AltTab only has the scroller. |
| Pointer | A click picks and a click outside closes. After the panel opens or a key moves the selection, the pointer has to travel a little before a tile lights up. |
| Dock previews | "Show an app's windows on hover", with window buttons, "+N more" and a choice of all Spaces or the current one. They work with the switcher off. A preview shows once every picture in it is fresh. Nothing but a hover opens this panel. |
| Pictures need Screen Recording | Required to start, where AltTab can go without. When it is taken away while Glazier runs, tiles show app icons and the menu offers to allow it. |

**Not in Glazier:**

- **Keys and pointer:** changing Command Tab or the keys inside, moving on while Command Tab is held (an arrow key held down does), H to hide an app, middle click to close.
- **What is listed:** apps with no open window, filters by Space, screen or state, an order setting, exceptions that depend on full screen or on open windows.
- **Look:** a title setting, status icons, Space numbers on tiles, a display delay, a fade-out setting, right-to-left layout, localisations.
- **Tools:** the debug log window (Glazier writes to the system log), the stall watchdog, snapshot mode (render tests do that job).
- **The product:** updates, crash reports, the paid tier, search, several shortcuts, settings export, the feedback window.

## Glazier's own

| In Glazier | Note |
| --- | --- |
| Picking a window on another Space goes there at once, then focuses it | From the switcher and from a Dock preview, while Space switching is on. A minimised window, a window of a hidden app and a full screen Space are left to macOS, which slides. `spaces.jumpsToPickedWindow` set to false with `defaults write` turns it off. |
| One menu bar item | About, Settings and Quit, and a line to finish setting up or to allow Screen Recording while one is missing. It can be hidden: opening the app again then opens Settings, or setup while that is unfinished. |
| Open at Login | One setting for the whole app. |
| One Settings window | A page for each feature, and one Shortcuts page for all of them. A shortcut that clashes with another, with macOS or with another app says so. |
| One setup window | For both permissions, which are both required. |

**Not in Glazier:** moving a window to another Space, a shortcut to open Settings, importing settings from the three apps, a notarized download, updates.
