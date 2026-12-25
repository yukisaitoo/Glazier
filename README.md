<p align="center"><img src="docs/images/icon.png" width="128" alt=""></p>

<h1 align="center">Glazier</h1>

<p align="center">Snap windows, switch windows and change Spaces, from one small Mac menu bar app.</p>

<p align="center">
  <a href="https://github.com/yukisaitoo/Glazier/releases/latest"><b>Download</b></a> ·
  <a href="#install">Install</a> ·
  <a href="#build-it-yourself">Build it yourself</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/switcher-dark.png">
    <img src="docs/images/switcher-light.png" width="760" alt="The window switcher: a panel with a picture of every open window">
  </picture>
</p>

## Switch windows

Press <kbd>Command</kbd> <kbd>Tab</kbd> and you see every window, not just every app.

<p align="center"><img src="docs/images/switcher-diagram.svg" width="880" alt="A desktop with four overlapping windows. Command Tab shows a panel with a picture of each one."></p>

Move with <kbd>Tab</kbd> or the arrow keys, and choose with <kbd>Return</kbd> or a click. You can also tidy up while you're there:

| Key                            | What it does to the selected window           |
| ------------------------------ | --------------------------------------------- |
| <kbd>W</kbd>                   | Closes it                                     |
| <kbd>M</kbd>                   | Minimizes it, or brings it back               |
| <kbd>F</kbd>                   | Enters or leaves full screen                  |
| <kbd>Q</kbd>                   | Quits its app                                 |
| <kbd>Option</kbd> <kbd>Q</kbd> | Force quits its app, and unsaved work is lost |

### Dock previews

Rest the pointer on a Dock icon to see all of that app's windows, with the one you used last first and minimized ones at the end.

<p align="center"><img src="docs/images/dock-preview-diagram.svg" width="880" alt="The pointer rests on a browser in the Dock. A panel above it shows the browser's three windows."></p>

Click a picture to go to that window, or use the buttons above it to close, minimize or make it full screen.

## Snap windows into place

<p align="center"><img src="docs/images/snapping.svg" width="880" alt="Control Option Left Arrow gives a window half the screen, then two thirds, then one third. Control Option Return fills the screen."></p>

Use the keyboard, or drag a window to the edge of the screen. When you drag, you'll see where it will land before you let go.

| Shortcut                                               | Or drag to                         | Where the window goes |
| ------------------------------------------------------ | ---------------------------------- | --------------------- |
| <kbd>Control</kbd> <kbd>Option</kbd> <kbd>←</kbd>      | The left edge                      | Left half             |
| <kbd>Control</kbd> <kbd>Option</kbd> <kbd>→</kbd>      | The right edge                     | Right half            |
| <kbd>Control</kbd> <kbd>Option</kbd> <kbd>↑</kbd>      | The top end of either side edge    | Top half              |
| <kbd>Control</kbd> <kbd>Option</kbd> <kbd>↓</kbd>      | The bottom end of either side edge | Bottom half           |
| <kbd>Control</kbd> <kbd>Option</kbd> <kbd>Return</kbd> | The top edge                       | Fills the screen      |

Press the same arrow shortcut again to go from half to two thirds, then one third.

## Change Spaces without the slide

<kbd>Control</kbd> <kbd>Command</kbd> with <kbd>←</kbd> or <kbd>→</kbd> takes you to the next Space right away, with no animation. Trackpad swipes can be overridden to do the same in Settings.

## Install

You need **macOS 27** and a Mac with **Apple silicon**.

1. [Download the latest zip](https://github.com/yukisaitoo/Glazier/releases/latest), open it, and drag Glazier into Applications.
2. Open Glazier. macOS will block it. Close the message, but don't move the app to the Trash.
3. Go to **System Settings > Privacy & Security**, scroll down to the message about Glazier, and click **Open Anyway**.

macOS blocks it because Glazier isn't notarized: Apple charges a yearly fee for that, and this is a free app. If you'd rather not trust the download, you can [build it yourself](#build-it-yourself).

Glazier then asks for two permissions, and needs both:

- **System & App Protection Override** lets it move and switch your windows. Add Glazier with the **+** button and click **Override System Protections**. **Choose Apps** isn't enough, because Glazier works with every window. Before macOS 27.3 this list is called **Device Control and Data Access**, and you only turn Glazier on.
- **Screen & System Audio Recording** lets it show pictures of your windows.

> [!IMPORTANT]
> **Is it safe?** While you set it up, macOS warns that Glazier can see and control everything on your Mac. Every app that asks for this permission gets the same warnings. Here is what you can check for yourself:
>
> 1. **It's fully open source.** Have your favorite AI agent give the code a look before you install it.
> 2. **It's fully offline.** The app doesn't make a single network call, so nothing leaves your Mac. The flip side is that it can't update itself or tell you about new versions.
> 3. **It records nothing except a log.** Pictures of your windows stay in memory and are never saved. The log says what Glazier did and in which app, never your window titles or what you type. It is written with Apple's standard [unified logging system](https://developer.apple.com/documentation/os/logging), and macOS decides how long entries last: usually a few days at most, though it can keep errors for up to about a month. To read it, run this in Terminal:
>
>    ```sh
>    /usr/bin/log show --last 1d --info --predicate 'subsystem == "com.yukisaitoo.Glazier"'
>    ```

To hear about updates, choose **Watch > Custom > Releases** on this page. To update, quit Glazier and install the new version the same way.

## If something breaks

- **Command Tab does nothing after a crash.** Open Glazier again and it will repair it.
- **Something stopped working after a macOS update.** Glazier relies on private parts of macOS that Apple can change at any time. Please open an issue and include your macOS version.

## Build it yourself

You need Xcode 27, installed and selected with `xcode-select`.

```sh
git clone https://github.com/yukisaitoo/Glazier.git
cd Glazier
scripts/build.sh
ditto build/Glazier.app /Applications/Glazier.app
open /Applications/Glazier.app
```

### Keep your permissions between builds

macOS ties permissions to the app's signature. Without a certificate the signature changes with every build, and you have to allow Glazier again each time. To avoid that, make a certificate once:

1. In Keychain Access, choose **Keychain Access > Certificate Assistant > Create a Certificate**.
2. Name it `Local Self-Signed`.
3. Set Identity Type to **Self-Signed Root** and Certificate Type to **Code Signing**.

`scripts/build.sh` finds it by that name. To use another certificate, set `CODESIGN_IDENTITY`.

### Change the code

Run `scripts/check.sh` before you commit: it builds, lints and runs the tests. Start with [the architecture](docs/architecture.md), then [why things are the way they are](docs/decisions.md). The [research notes](docs/research/README.md) collect what is known about how macOS behaves behind the scenes.

## Credits

Glazier is built from the code of three great apps: [AltTab](https://github.com/lwouis/alt-tab-macos), [Rectangle](https://github.com/rxhanson/Rectangle) and [InstantSpaceSwitcher](https://github.com/jurplel/InstantSpaceSwitcher). Thank you to everyone who made them. Glazier is a separate project, so please report its problems here and not to them.

Licensed under [GPL-3.0](LICENSE). The licenses of the original projects are in [NOTICES.md](NOTICES.md).

Built with [Claude](https://claude.com/claude-code). I made this app primarily for myself, so I'll focus on the macOS version I'm on, which is usually the latest. I'm making it public because others might find it useful.
