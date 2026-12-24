# ProcessLiveness — Specs

## Summary

`pid_t.isAlive()` asks the kernel whether a process exists, via
`kill(pid, 0)`. `RunningApplicationsEvents.debounceThenAddRunningApplications` uses it to decide, 250ms
after a launch was announced, whether the process is still worth tracking. `NSRunningApplication.isTerminated`
can't serve there: it stays `false` for 1-3s after the process is gone, while the `runningApplications`
removal is announced immediately. A dead process admitted through that gap has already had its removal
processed, so nothing ever removes it, and its AX observer keeps being retried for the rest of the session.

## An app that quit is off the list when its removal is announced

Measured on macOS 27.2.1 (26B131), 2026-12-24, with a throwaway app that has no Dock icon (`LSUIElement`), started and
ended six times, by SIGTERM and by SIGKILL in turn. The change of `NSWorkspace.runningApplications` was heard by
key-value observing 9 to 12ms after the signal, on the main thread, and
`NSRunningApplication.runningApplications(withBundleIdentifier:)` no longer had the app at that moment, all six times.
`NSWorkspace.didTerminateApplicationNotification` was not posted within 1.5s, in any of the six.

`AppDelegate.waitForTheOtherCopyToGo` relies on all three: a copy of Glazier that found another one running starts its
switcher and its Dock previews when that one goes.

## Behavior & edge cases

- Our own process is alive.
- A process that exited and was reaped is not alive.
- A process we may not signal (`EPERM`, e.g. `launchd` as pid 1) is alive: it exists, we just don't own it.
- `-1` (what a terminated `NSRunningApplication` reports as its pid) and `0` are not alive, and are never
  passed to `kill`, since `kill(-1, 0)` probes every process the user owns.
- A zombie (exited, not yet reaped) is alive to the kernel. `isZombie()` is the separate question and is
  what `ApplicationDiscriminator` asks next.
