# Logging

How long macOS keeps what the app writes to its log, and what decides that.

## Notice lines last a day or two, info lines minutes

- **Rule:** A line at the default level (`notice`) or above goes to disk and can be read back a day or two later. An info line stays in memory and is gone within minutes on a busy Mac. macOS drops old lines when its store is full, not at a fixed age, so both times vary with how much every other program logs. What must be read back later is written as a notice.
- **Evidence:** The oldest line of the installed app that `log show` still had, read twice on 2026-12-23. At 14:05: info 5 minutes old, notice or error 41 hours. At 16:05: info 14 minutes, notice or error 34 hours.
- **How verified:** `VERIFIED (command)`: `/usr/bin/log show --last 7d --info --predicate 'subsystem == "com.yukisaitoo.Glazier"' --style compact | head`, and the time of the first line of each level. `UNVERIFIED (inferred)` that size and not age decides: the span shrank by seven hours in two.
- **Verified on:** macOS 27.2.1, 2026-12-23.
- **Recheck when:** `scripts/report.py` says that lines are missing between two runs a day apart.
- **Relied on by:** `AppShell` (`OutcomeRecorder`), `scripts/report.py`, which copies the lines to `build/field` before macOS drops them.

## Debug lines are not collected unless something listens

- **Rule:** With no configuration for a subsystem, macOS switches its debug level off: `OSLog.isEnabled(type: .debug)` is false and the line is lost. `log stream --level debug` switches it on for as long as it runs. Info is on and kept in memory.
- **Evidence:** `man 5 os_log`, "The system settings are that: Debug level logging is disabled; Info level is enabled and written to a memory buffer; Default level logging is enabled and persisted to disk."
- **How verified:** `VERIFIED (command)`: `/usr/bin/log show --last 1h --info --debug --predicate 'subsystem == "com.yukisaitoo.Glazier"'` listed the app's info lines and not one debug line, though window tracking writes them all the time.
- **Verified on:** macOS 27.2.1, 2026-12-23.
- **Relied on by:** `WindowTracking` (`Logger.debugEnabled`), which skips building the line.

## An app call that timed out during sleep says nothing about the app

- **Rule:** "AX call timed out after 60s" lines that come in a burst, all in the same millisecond, are written as the Mac wakes by itself for a moment. They are not a hung app. `scripts/report.py` says which lines fall in such a time.
- **Evidence:** Three bursts on 2026-12-21 to 2026-12-23. The two still in the log on 2026-12-23, twelve lines, both fall within a dark wake in `pmset -g log`.
- **How verified:** `VERIFIED (command)` that they coincide: `scripts/report.py --since 7d`. `UNVERIFIED (inferred)` for the cause: apps do not answer while the Mac is only half awake.
- **Verified on:** macOS 27.2.1, 2026-12-23.
- **Relied on by:** whoever reads the report.
