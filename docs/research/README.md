# Research notes

Facts about macOS that the code depends on and cannot show by itself: how private calls behave, what Accessibility does to a window, measured times. They live here so that the code can carry one line in place of a paragraph.

A comment in the code states the rule and names the entry: `See docs/research/input.md "Carbon hotkeys share one ID space"`. It must make sense to someone who does not open the file. `scripts/check-docs.py` fails when a file or a title named that way does not exist.

## How an entry looks

```markdown
## <The rule, as a short sentence in the present tense>

The rule in full, and what follows from it for the code: do this, or don't do that, because.

- **Checked:** <a status from the table>, <macOS version>, <date>: how to check it again, and what was seen. Not checked: what is still a guess.
- **Used by:** the types that rely on it.
- **Recheck when:** <what a user or the log would show if the rule stopped holding>
```

The last line is only there when there is such a sign. Every rule here can change with a macOS update, so no entry says that. Write down what lets someone repeat or judge the check, not how the finding came about. An attempt that failed is worth a sentence when somebody might try it again.

## Status

Each is written the same way everywhere, so that it can be searched for.

| Status | Meaning |
| --- | --- |
| `By test (test: <Suite>.<name>)` | A test in this repo fails when macOS stops behaving this way. The best kind. |
| `By hand` | Somebody saw it once. It goes stale without a sound, so the date matters. |
| `Not checked` | Read in a source app or in Apple's documentation, or worked out from something else. A strong lead, not a fact. |
| `Our code only` | A test holds our side of the rule and would stay green if macOS changed. |

## Names of the source apps' files

`AltTab:`, `ISS:` (InstantSpaceSwitcher) and `Rectangle:` stand before a path in those projects, at the commits listed in `docs/upstream.md`.

## Files

| File | Covers |
| --- | --- |
| [spaces.md](spaces.md) | How Spaces are listed and switched, and how to tell that Mission Control is open. |
| [input.md](input.md) | Hotkeys, event taps, macOS's own shortcuts, and what ends a process. |
| [accessibility.md](accessibility.md) | Reading and setting window frames, and apps that resist. |
| [window-server.md](window-server.md) | Window server notifications and queries, and pictures of windows. |
| [panels.md](panels.md) | Panels shown by an app that is not the active one. |
| [permissions.md](permissions.md) | Accessibility and Screen Recording: how they are granted, checked and lost. |
| [main-thread.md](main-thread.md) | What blocks the main thread, and when a frame is sent. |
| [dock.md](dock.md) | The Dock's row of icons, as Accessibility shows it. |
| [private-api-inventory.md](private-api-inventory.md) | Every private symbol Glazier calls. |
| [swiftui.md](swiftui.md) | SwiftUI views that had to be worked around. |
| [app-icon.md](app-icon.md) | The icon format, and compiling it from the command line. |
| [preferences.md](preferences.md) | Where macOS stores settings. |
| [logging.md](logging.md) | How long macOS keeps log lines. |
| [live-testing.md](live-testing.md) | What a check can do to a real window without disturbing anyone. |
| [offscreen-rendering.md](offscreen-rendering.md) | Drawing views to an image with no window on screen. |
| [virtual-display.md](virtual-display.md) | A display with no hardware behind it. |
| [window-tracking/](window-tracking/) | The notes that came with AltTab's window tracking. They keep AltTab's wording and its own way of stating evidence. A `*Specs.md` that they name and the folder lacks is only in the fork. |
