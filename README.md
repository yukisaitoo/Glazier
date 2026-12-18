# Glazier

One menu bar app for macOS that snaps windows into place, switches between windows, and switches between Spaces instantly.

Glazier is a modified, merged work built on three projects: [AltTab](https://github.com/lwouis/alt-tab-macos), [Rectangle](https://github.com/rxhanson/Rectangle) and [InstantSpaceSwitcher](https://github.com/jurplel/InstantSpaceSwitcher). See `NOTICES.md`.

**Status: early. The app launches and shows a menu bar item. None of the three features is in yet.**

## Requirements

- macOS 27 on Apple Silicon
- Xcode 27 (Swift 6.2 or later). The command line tools alone are not enough: the app icon is compiled with Xcode's `actool`.

## Build

```
scripts/build.sh
open "build/Glazier Dev.app"
```

There is no notarized download. The app relies on Accessibility and on private macOS interfaces, so it cannot be sandboxed or sold on the Mac App Store, and a macOS update can break it.

## Licence

GPL-3.0. See `LICENSE` and `NOTICES.md`.
