# Glazier

One menu bar app for macOS that snaps windows into place, switches between windows, and switches between Spaces instantly.

Glazier is a modified, merged work built on three projects: [AltTab](https://github.com/lwouis/alt-tab-macos), [Rectangle](https://github.com/rxhanson/Rectangle) and [InstantSpaceSwitcher](https://github.com/jurplel/InstantSpaceSwitcher), with thanks to their authors. It is a separate project and not affiliated with them: please report problems with Glazier here. See `NOTICES.md` for credits and licences.

It is a personal app with public source. You can download it or build it yourself. The download is not notarized, which means Apple has not checked it, and there is no auto-update.

## What it does

- **Window snapping.** Control Option with an arrow key moves the window to that half of the screen, and Control Option Return fills the screen. Pressing a half again cycles it through a half, two thirds and one third. Dragging a window to a screen edge snaps it too, with a preview of where it will land.
- **Window switcher.** Command Tab shows a panel of windows, not apps, each with a picture. It takes the place of the macOS app switcher while Glazier runs. In the panel, W closes the selected window, M minimizes it, F makes it full screen and Q quits its app. Option Q force quits the app, which loses its unsaved work. Resting the pointer on a Dock icon shows that app's windows.
- **Spaces.** Control Command with the Left or Right arrow goes to the next Space with no slide, and so can a trackpad swipe. Picking a window on another Space goes there instantly too.

Each feature has a page in Settings with its own switch. The shortcuts for snapping and Spaces can be changed on that feature's page.

## Requirements

- macOS 27 on Apple Silicon. No other version is supported or tested.
- Only to build it: Xcode 27 (Swift 6.2 or later), installed and selected with `xcode-select`. The command line tools alone are not enough: the app icon is compiled with Xcode's `actool`.

## Download and install

1. Download the zip from this repository's Releases page, open it, and drag Glazier into Applications.
2. Open Glazier. macOS blocks it, because it is not notarized. Close the message without moving Glazier to the Trash.
3. Open System Settings > Privacy & Security, scroll down to the message about Glazier, and click Open Anyway.

To update, quit Glazier and do the same with the new version. The permissions below stay allowed.

## Build and install

```
scripts/build.sh
ditto build/Glazier.app /Applications/Glazier.app
open /Applications/Glazier.app
```

### Sign with a certificate, or the permissions are lost at every rebuild

macOS remembers a permission by the app's code signature. `scripts/build.sh` signs with a certificate named `Local Self-Signed` when the keychain has one, and ad hoc when it does not. An ad hoc signature changes with every build, so each rebuild would have to be allowed again.

To make the certificate once: open Keychain Access, choose Keychain Access > Certificate Assistant > Create a Certificate, name it `Local Self-Signed`, and set Identity Type to Self-Signed Root and Certificate Type to Code Signing. To sign with another identity, set `CODESIGN_IDENTITY`.

## First launch

On first launch Glazier asks for two permissions in System Settings > Privacy & Security:

- **Device Control and Data Access** (called Accessibility before macOS 27): lets Glazier move, resize and switch windows, and switch Spaces.
- **Screen & System Audio Recording:** lets Glazier show pictures of your windows in the switcher and in Dock previews. Glazier makes no recordings.

Glazier makes no network connections, and what it logs stays on your Mac.

Both permissions are required: no feature runs until they are allowed. After that Glazier lives in the menu bar. Its menu opens Settings.

## Working on it

```
scripts/check.sh     # build, lint and test
scripts/build.sh     # the app, at build/Glazier.app
scripts/release.sh   # the zip for a GitHub Release, in build/release
```

The live checks under `scripts/` (`doctor.sh` and `probe-command-tab.sh`) build a test copy of the app at `build/test/Glazier.app` and start it with a flag. It has the app's bundle ID, so it sees the app's settings and permissions, and it refuses to start as a second Glazier.

`CLAUDE.md` holds the conventions. `docs/architecture.md` describes the modules, `docs/window-tracking/` how Glazier keeps track of windows and tabs, `docs/testing.md` the test tiers, and `docs/research/` the facts about macOS the code depends on. `docs/decisions.md` says why it is built the way it is and what was left out.

## What a macOS update can break

Glazier relies on Accessibility and on private macOS interfaces, so it cannot be sandboxed or sold on the Mac App Store, and any macOS update can break a part of it: the instant Space switch, the tracking of windows, taking Command Tab from macOS, or the Dock previews, which read the Dock through Accessibility.

After an update, run `scripts/doctor.sh`. It changes nothing and shows no windows: it reads the permissions, calls the private interfaces that only read, checks that the ones that change something still exist, and compares the windows Glazier tracks with the ones macOS lists.

If Glazier is ever ended by a crash or a force quit, Command Tab can stay switched off in macOS. Starting Glazier again repairs it.

## Licence

GPL-3.0. See `LICENSE` and `NOTICES.md`.
