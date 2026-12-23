# Design

How Glazier should look, read and behave. The bar is Apple's own apps, and where Apple's are confusing, clearer than that.

## Principles

1. **It should feel built in.** Standard controls, system fonts, system colours, SF Symbols, the system's materials. No custom chrome where a standard control exists. A person who knows System Settings already knows Glazier's settings.
2. **One of everything.** One menu bar item, one settings window, one onboarding, one Shortcuts page. Never three of anything because the code came from three apps.
3. **Say what it does, in the user's words.** "Move window to the left half", not "Left Half action". No internal names, no private API names, no "experimental".
4. **A setting earns its place.** Every setting is a choice a real person would want to make. Tuning values stay out of the window. If a default is right for nearly everyone, it is not a setting.
5. **Never leave the user stuck.** Every permission step says why it is needed and what stops working without it. Every shortcut conflict says what it conflicts with and offers the fix.
6. **Fast is part of the design.** The switcher appears and a snap lands with no visible delay. Visible work first, bookkeeping after.
7. **Leave accessibility to the standard controls.** Settings and onboarding are standard controls in system colours, which macOS adapts by itself for Increase Contrast, the keyboard and VoiceOver. Glazier adds nothing of its own on top, and only the look with increased contrast is checked.

## Words

- "Space" with a capital means Apple's virtual desktop. The app never calls anything else a space.
- "Focus" means bringing a window forward. The highlighted tile in the switcher is "selected".
- "Snap" means placing a window in a layout. "Layout" is the place it goes (left half, top right quarter).
- Shortcuts are written with key symbols in the UI and spelled out in documents.
- Where Apple has a word, use Apple's word: "window previews", "Move left a Space", "Login Items & Extensions". Something System Settings shows is named exactly as System Settings names it, so the user can find it. Apple's English strings can be read from the settings extensions under `/System/Library/ExtensionKit/Extensions` with `plutil -convert json`.
- A setting's label is in sentence case, as in System Settings ("Automatically hide and show the Dock"). Buttons, menu items, page names and box headings are in title case. "Open at Login" keeps Apple's capitals: it is Apple's own string.
- A place in System Settings is written as a path: "System Settings > General > Login Items & Extensions".
- A control gets a line of explanation only when its label cannot carry the meaning. The explanation says what the control does. It makes no promise the user cannot check, and it does not repeat the label.
- One thing has one wording. The same permission is described by the same sentence wherever it appears.
- American spelling in the app: "License". Text in the app has curly quotes and apostrophes.

## Settings layout

A sidebar, as System Settings has. General, Window Snapping, Window Switcher, Spaces, Shortcuts, Permissions and About are built. The sidebar keeps three groups apart with a gap and no line, as System Settings does: General, then the three features, then the rest.

The window is built as a Mac window is: the sidebar runs the full height with the close buttons on it, and the window's title is the name of the chosen page, drawn over the page. No page repeats its name as a heading.

Settings is a place people configure once and leave, so it gets nothing whose only use is on a return visit. The sidebar is fixed: it has no hide button, cannot be collapsed, and has no divider to drag, so the pointer never changes over it. The pages are flat, so there are no back and forward buttons. They are added only if a page ever needs a subpage. The three feature pages arrive with their features. A feature's on and off switch is the first row of its own page, in a box by itself, and the rest of the page is disabled while it is off.

On a page, an explanation is the second line of its control's label, drawn by the form. It is never a row of its own. Settings that belong together share one box. Nothing is drawn by hand where the form has a way to show it: no coloured status marks, no hand-set text sizes.

Each feature page ends in a "Shortcuts…" button under its last box, at the right, which goes to the Shortcuts page. No sentence on a feature page says what its shortcuts are or where to find them. The name and the place are those of the same button in System Settings > Desktop & Dock.

Every state of each page is drawn in `build/gallery/index.html` after `scripts/gallery.sh`. The sidebar and the window frame only show in a capture of the real window: `scripts/gallery.sh --captures` for every page, or `scripts/probe-settings-window.sh` for one. To click through the windows on made-up data, the owner starts the preview: see `docs/testing.md`.

| Page | Holds |
| --- | --- |
| General | Open at Login, Show in menu bar. |
| Window Snapping | The feature's switch, drag to snap, repeat behaviour, and the Shortcuts… button. |
| Window Switcher | The feature's switch, whether it stays open when Command comes up, size, which screen, and the app exceptions: a row per app with a menu for what the exception does, Add App, and Restore Built-In Apps, which puts back the built-in ones that were removed and touches nothing else. An app on the built-in list goes by its name whether or not it is installed. Then Dock previews: their switch, and whether a preview lists an app's windows from all Spaces or the current one. They work with the switcher off, so their box does not grey out with it, and the exceptions do only when both are off. An exception's menu also has "Leave out of Dock previews". Its keys cannot be changed: the Shortcuts page lists them. Then the Shortcuts… button. |
| Spaces | Switch Spaces instantly (the whole feature), Also apply to trackpad swipes, Show the Space number after switching, and the Shortcuts… button. |
| Shortcuts | Every shortcut in the app on one page, and nowhere else. Related shortcuts share a box under a heading, the features in the order of the sidebar, in one long page that scrolls. Each that can be changed is a standard button: click it to record a new one, and click the small cross beside it to remove it. Command Tab cannot be changed and is plain text with nothing to click. So are the keys of the last box, which work only while the switcher is open, as its heading says. The shortcuts of a feature that is off are greyed out and cannot be changed. The Shortcuts… button on that feature's page still works. A shortcut with a problem gets one sentence as the second line of its label that says what is wrong and what to do, and so does a shortcut that was just typed and turned down. Restore Defaults. |
| Permissions | What is granted, what each grant enables, and an Open System Settings button for one that is missing. |
| About | Version, license, the projects Glazier is built on. |

A part that is switched on and could not start says so in the second line of its switch, with what to do. The window reads everything again each time it gets the keyboard, so a problem put right in System Settings is gone when the user comes back. Settings opened after About shows the page that was open before.

Command W closes the settings and setup windows and Command M minimizes the first. Command Q does nothing in them: it would switch every feature off.

## Onboarding

One window, two steps, one live at a time. It shows the same two rows as the Permissions page, with the same words, each titled with the name of its list in System Settings. Step 1 is "Device Control and Data Access", which older versions of macOS called Accessibility: required. Step 2 is "Screen & System Audio Recording": required too, for the pictures of windows in the switcher and in Dock previews. A line under the title says what to do in System Settings, and on step 2 that the window then closes. It allows for the message macOS shows the first time, before any list. The row of the live step holds the window's one coloured button, "Open System Settings", so the button moving down a row is what shows that a step is done. The row of a step not yet reached is grey and has no button. A finished step shows "Allowed". Under the rows, beside the menu bar icon, one line says that Glazier lives in the menu bar, or, when the user has hidden the item, how to reach the settings without it. The window tracks the grants live, moves on by itself and closes when nothing is left. It has no finished state and no "Done" button: once nothing is left it is closed, and nothing opens it again. Neither step can be skipped. The window comes up by itself once for each step. When a step is done it comes in front of System Settings without taking the keyboard. Closing it early is allowed, it then stays closed until the user moves on a step, and no feature runs until both are done. Opening the app again brings it back, and the menu bar item offers "Finish Setting Up Glazier…".

No status icons, step numbers or cards drawn by hand: the rows are a standard grouped form, and the button is a standard push button.

There is no last page listing the default shortcuts: the window cannot show one, since it closes when nothing is left. The line about the menu bar is what tells a new user where the app went.

## How design is checked

Every pane and panel has an offscreen render (see `docs/testing.md`, tier T3) in light and dark. A UI change is reviewed by looking at those renders before and after, against the principles above. The settings pages and onboarding can also be drawn with increased contrast: `GLAZIER_RENDER_CONTRAST=1 scripts/render.sh <dir>`. There are no renders in larger text: a Mac app's text does not follow a text size setting. Both are in `docs/research/offscreen-rendering.md`.
