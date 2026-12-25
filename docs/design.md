# Design

How Glazier should look, read and behave. The model is Apple's own apps, with wording as clear as it can be.

## Principles

1. **It should feel built in.** Standard controls, system fonts, system colours, SF Symbols, the system's materials. No custom chrome where a standard control exists. A person who knows System Settings already knows Glazier's.
2. **One of everything.** One menu bar item, one settings window, one onboarding, one page for each feature with everything about it.
3. **Say what it does, in the user's words.** "Move window to the left half", not "Left Half action". No internal names, no "experimental".
4. **A setting earns its place.** Every setting is a choice a real person would want to make. Tuning values stay out of the window. A default that is right for nearly everyone is not a setting.
5. **Never leave the user stuck.** Every permission step says why it is needed. Every shortcut conflict says what it conflicts with and what to do. A part that is switched on and could not start says so in the second line of its switch.
6. **Fast is part of the design.** The switcher appears and a snap lands with no visible delay.
7. **Use standard controls for accessibility too.** macOS adapts them for VoiceOver and the display settings. What the panels Glazier draws support is in `docs/decisions.md`.

## Words

- "Space" with a capital means Apple's virtual desktop, and nothing else is called a space.
- "Focus" means bringing a window forward. The highlighted tile in the switcher is "selected".
- "Snap" means placing a window in a layout. A "layout" is the place it goes: left half, top half.
- Shortcuts are written with key symbols in the app and spelled out in documents.
- Where Apple has a word, use it: "window previews", "Move left a Space", "Login Items & Extensions". Something System Settings shows is named exactly as it is there, so the user can find it. Apple's English strings can be read from the extensions under `/System/Library/ExtensionKit/Extensions` with `plutil -convert json`.
- A place in System Settings is written as a path: "System Settings > General > Login Items & Extensions".
- The label of a setting is in sentence case. Buttons, menu items, page names and box headings are in title case. "Open at Login" keeps Apple's capitals: it is Apple's own string.
- A control gets a line of explanation only when its label cannot carry the meaning. The line says what the control does. It makes no promise the user cannot check, and does not repeat the label.
- One thing has one wording. A permission is described by the same sentence wherever it appears.
- American spelling in the app: "License", "Minimize". Text in the app has curly quotes and apostrophes.

## The settings window

It is built as a Mac window is. The sidebar runs the full height with the close buttons on it, and the title is the name of the chosen page, drawn over the page. No page repeats its name as a heading. The sidebar parts its groups with a gap and no line: General, then the three features, then the rest.

People configure an app once and leave, so nothing is there whose only use is on a return visit. The sidebar is fixed: no hide button, and no divider to drag. The pages are flat, so there are no back and forward buttons until a page needs a subpage.

On a page:

- A feature's switch is the first row, in a box by itself. The rest of the page is disabled while it is off. Dock previews are the exception: they work with the switcher off, so their box stays live. The app exceptions stay live while either is on.
- Until setup is finished no feature runs, so all of each feature's page is disabled, and the second line of its switch says why. Losing Screen Recording later disables nothing: the features still work, without pictures.
- Settings that belong together share one box.
- An explanation is the second line of its control's label, drawn by the form. It is never a row of its own.
- Nothing is drawn by hand where the form has a way to show it: no coloured status marks, no text sizes set by hand.
- A feature's shortcuts are at the end of its page, in a box headed "Shortcuts". Under the box, at the right, Restore Default Shortcuts resets those and no others. The keys that work while the switcher is open have a box of their own after it.

A shortcut that can be changed is a button to record a new one, with a small cross to remove it. One that cannot is plain text with nothing to click. A shortcut with a problem gets one sentence that says what is wrong and what to do, and so does one that was just typed and turned down.

An app on the built-in list of exceptions goes by its name whether or not it is installed. Restore Built-In Apps puts back the ones that were removed and touches nothing else.

The window reads everything again each time it gets the keyboard, so a problem put right in System Settings is gone when the user comes back. Settings opened after About shows the page that was open before.

Command W closes the settings and setup windows, and Command M minimizes the first. Command Q does nothing in them: it would switch every feature off.

## Onboarding

One window with two steps, one live at a time: the Accessibility list under the name this macOS gives it, then "Screen & System Audio Recording". The rows are the ones of the Permissions page, with the same words.

- The live step's row holds the only coloured button, "Open System Settings". The button moving down a row is what shows that a step is done. A finished step says "Allowed", and a later one is grey with no button.
- A line under the title says what to do in System Settings. It allows for the message macOS may show the first time, before any list. From macOS 27.3 on it names the button to click there, and says how to undo the one macOS highlights, which is not enough.
- A line at the bottom says that Glazier lives in the menu bar, beside its icon. When the user has hidden the item, it says how to reach the settings without it.
- The window follows the permissions by itself and closes when nothing is left. So it has no finished state, no "Done" button and no page listing the shortcuts: it could never show one. Neither step can be skipped.
- It comes up by itself once for each step. When a step is done it comes in front of System Settings without taking the keyboard. One the user closed stays closed until they move on a step. Opening the app again brings it back, and the menu bar item offers "Finish Setting Up Glazier…".
- No status icons, step numbers or cards drawn by hand.

## How design is checked

Look at the pictures before and after a change, against the principles above. `scripts/gallery.sh` draws every state of each page and panel, light and dark, and `scripts/render.sh` writes the same drawings as files. The sidebar and the window frame only show in the real window: open Settings in the app or in the preview. To click through the windows on made-up data, the owner starts the preview. `docs/testing.md` has the commands.

The settings pages and onboarding can also be drawn with increased contrast: `GLAZIER_RENDER_CONTRAST=1 scripts/render.sh <dir>`. What a drawing cannot show, and why there are none in larger text, is in `docs/research/testing-facts.md`.

The README's pictures of the switcher are `switcher-pictures-light.png` and `switcher-pictures-dark.png` from `scripts/render.sh`, kept in `docs/images`. Copy them again when the panel changes.
