# Research notes

Facts about macOS that the code depends on and that the code itself cannot show: private API behaviour, Accessibility quirks, measured timings, differences between OS versions. They live here so the code can carry one-line comments instead of paragraphs.

A code comment states the rule in one line and names the entry, for example `See docs/research/input.md "Carbon hotkeys share one ID space"`. The comment must make sense without opening the doc. The doc holds the proof.

## Entry template

```markdown
## <Rule as a short present-tense sentence>

- **Rule:** the fact, in present tense.
- **Evidence:** where it came from. A source app file and line, Apple documentation, or an experiment.
- **How verified:** the exact command, or the name of the automated test that enforces it.
- **Verified on:** macOS version and date.
- **Recheck when:** what would make it stale. Usually a macOS update.
- **Relied on by:** the modules that depend on it.
```

## Verification status

An entry's "How verified" line starts with one of these, so they can be searched. An entry without the line has the status given at the top of its file.

| Status | Meaning |
| --- | --- |
| `UNVERIFIED (read in source)` | Taken from reading one of the three source apps. Nobody has checked it in this project yet. Treat as a strong lead, not a fact. |
| `UNVERIFIED (inferred)` | A conclusion drawn from the source, not stated by it. Weakest kind. |
| `VERIFIED (test: <name>)` | An automated test in this repo fails if the rule stops holding. Best kind. |
| `VERIFIED (command)` | Checked by hand with the command given. Goes stale silently, so the date matters. |

An entry moves up this table as the project touches it.

## The builds an entry names

Entries dated up to 2026-12-21 speak of two builds. "The release build" is the app. "The dev build" or "Glazier Dev" was a debug build with its own bundle ID, `com.yukisaitoo.Glazier.dev`, and so its own settings, permissions and log. It is gone. What ran in it runs in the test copy, `scripts/build.sh --test`, which has the app's bundle ID.

## Source references

Evidence lines name files in the three source apps. Paths are relative to each app's repo root, at the commits listed in `docs/upstream.md`:

- `AltTab:` the fork of alt-tab-macos
- `ISS:` the fork of InstantSpaceSwitcher
- `Rectangle:` upstream Rectangle

## Index

| File | Covers |
| --- | --- |
| [private-api-inventory.md](private-api-inventory.md) | Every private symbol the three apps use, and how each is declared. |
| [spaces.md](spaces.md) | How Spaces are listed, how the instant switch works, Mission Control detection. |
| [window-server.md](window-server.md) | Window server notifications and queries. The one-owner rules. |
| [accessibility.md](accessibility.md) | Reading and setting window frames, observers, timeouts, apps that resist. |
| [input.md](input.md) | Hotkeys, event taps, the system's own shortcuts. |
| [permissions.md](permissions.md) | Accessibility and Screen Recording grants, signing, how a grant is judged. |
| [swiftui.md](swiftui.md) | SwiftUI views that had to be worked around. |
| [app-icon.md](app-icon.md) | The layered icon format, rendering and compiling it from the command line, and the margin in any app's icon. |
| [preferences.md](preferences.md) | Where settings are stored, and what a test must do to leave none behind. |
| [logging.md](logging.md) | How long macOS keeps the app's log lines, by level. |
| [main-thread.md](main-thread.md) | What blocks the main thread and why it matters to event taps. |
| [offscreen-rendering.md](offscreen-rendering.md) | Drawing views to an image with no window on screen. |
| [panels.md](panels.md) | Panels the app shows without becoming the active app: the Space number box, the switcher, the Dock previews and the snap preview. |
| [dock.md](dock.md) | The Dock's row of icons as Accessibility shows it: which icon the pointer is on, and the unread count. |
| [live-testing.md](live-testing.md) | What a test can do to a real window without disturbing the person using the Mac. |
| [virtual-display.md](virtual-display.md) | A display with no hardware behind it, as a place for tests. Not yet usable. |
| [window-tracking/](window-tracking/) | The `*Specs.md` files carried over from the AltTab fork with the code they describe. `WindowTracking`'s comments name them by file name. With them `WindowServerReadme.md`, the engine's own overview, and `main-thread-ipc.md`. They keep AltTab's wording, its names for its own switcher, and its own way of stating evidence, not the template above. Two specs that the carried text names are only in the fork, in `AltTab: src/window-model/`, because Glazier wrote its own list code (`SwitcherListResolver`) in place of the code they describe: `WindowFilterResolverSpecs.md` and `WindowOrderResolverSpecs.md`. The specs of `NativeLook` and `DockPreviewsPolicy` are only there too: `AltTab: src/kit/NativeLookSpecs.md` and `AltTab: src/dock-previews/DockPreviewsPolicySpecs.md`. |
