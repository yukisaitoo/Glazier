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
