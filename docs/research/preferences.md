# Preferences

How macOS stores settings, as far as tests and the settings store depend on it.

## A suite name that is an absolute path is stored at that path

- **Rule:** `UserDefaults(suiteName:)` given an absolute path with no extension reads and writes `<path>.plist`. Nothing is written to the user's `Library/Preferences` folder.
- **Evidence:** Experiment here. `TemporaryDefaults` in `TestSupport` uses a path under the temporary folder as its suite name.
- **How verified:** `VERIFIED (command)`. `swift test --disable-sandbox --filter SettingsStoreTests`, wait 10 seconds, then `ls "$TMPDIR/GlazierTests"` lists one file per test that wrote a value, and `ls ~/Library/Preferences | grep GlazierTests` prints nothing.
- **Verified on:** macOS 27.2, 2026-12-17.
- **Recheck when:** any macOS update. Not checked for a sandboxed process, which Glazier is not.
- **Relied on by:** `TemporaryDefaults`, which every test that needs a `UserDefaults` goes through.

## Emptying a preferences domain leaves an empty file, written after the process has gone

- **Rule:** After `removePersistentDomain(forName:)` on a domain that was written to, an empty 42-byte plist appears for that domain. It appears seconds later, after the process has exited, so the process cannot delete it reliably.
- **Evidence:** Experiment here. With an ordinary suite name, the tests left no file when checked straight after `swift test`, and one file per writing test 6 seconds later. Synchronizing and deleting the file inside the test did not prevent it.
- **How verified:** `VERIFIED (command)`. Give `TemporaryDefaults.empty` a plain suite name, run the tests, then list `~/Library/Preferences` at once and again after 10 seconds.
- **Verified on:** macOS 27.2, 2026-12-17.
- **Recheck when:** any macOS update.
- **Relied on by:** tests, which keep their domains out of the user's `Library/Preferences` folder for this reason.

## macOS keeps a menu bar item's visibility in the app's settings

- **Rule:** AppKit stores whether an `NSStatusItem` is shown in the app's own preferences domain, under a key the app never wrote: `NSStatusItem VisibleCC Item-0` for the first item with no autosave name. Two copies of an app with one bundle ID share that key. So a second copy that hides its menu bar item may hide the first copy's item the next time it starts.
- **Evidence:** `defaults read com.yukisaitoo.Glazier.dev` on 2026-12-19 listed `"NSStatusItem VisibleCC Item-0" = 1` beside the app's own keys, all of which start with `general.` or `spaces.`. The app's code writes no such key.
- **How verified:** `VERIFIED (command)` that the key is there, in the settings of a debug build that is gone. To repeat: `defaults read com.yukisaitoo.Glazier`. `VERIFIED (command)` that a second copy which creates a menu bar item and never sets `isVisible` leaves the domain as it was: its contents were saved before the owner ran the preview on 2026-12-19, and `diff` against it afterwards printed nothing. `UNVERIFIED (inferred)` for the rest: that setting `isVisible` is what writes the key, and that a second copy's change would reach the first, were not tried.
- **Verified on:** macOS 27.2, 2026-12-19.
- **Recheck when:** a macOS update, or the preview is ever given its own bundle ID.
- **Relied on by:** `PreviewSession`, which never sets `isVisible` on its menu bar item. `MenuBarItem`, which sets it from Glazier's own setting at every launch, so the stored key cannot disagree with the setting for long.

## A change to another app's preferences is seen at the next read

- **Rule:** A process that has read a key of another app's domain with `CFPreferencesCopyAppValue` reads the new value once another process has changed it, with no call to `CFPreferencesAppSynchronize` in between. For a domain named by an absolute path neither holds: the process keeps the value it read first, also after the synchronize call.
- **Evidence:** Experiment here. A small C program read a key of a throwaway domain, ran `defaults write` on that key, and read it again at once and every half second for 2.5 seconds, then once more after `CFPreferencesAppSynchronize`. With an ordinary domain name every read after the change gave the new value, in two runs. With a path under the temporary folder as the domain every read gave the old one, in two runs. The program did not run an event loop.
- **How verified:** `VERIFIED (command)`: the program as described, compiled with `clang` and run. It is not in the repo. Not tried: `com.apple.WindowManager` itself, changed in System Settings.
- **Verified on:** macOS 27.2.1, 2026-12-23.
- **Recheck when:** the Window Snapping page says that macOS tiles windows after that was switched off, or the other way round.
- **Relied on by:** `Snapping` (`SystemTiling`), which makes the synchronize call all the same.
