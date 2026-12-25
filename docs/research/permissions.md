# Permissions

What macOS must allow Glazier to do, and how it decides and says whether it has.

## Which permissions each feature needs

| Feature | Accessibility | Screen Recording |
| --- | --- | --- |
| Space switching | yes: an event tap, and posting events | no |
| Window snapping | yes | no |
| Window switcher | yes | only for pictures |

Nothing needs Input Monitoring: see `input.md` "Listen-only taps need no Input Monitoring permission". Glazier asks for both and starts no feature without them. Why is in `docs/decisions.md`.

## macOS remembers a grant by the app's signature, not its path

A grant is stored for the app's "designated requirement", a rule made from its code signature. With a certificate the rule names the certificate and the bundle ID, so the grant survives a rebuild. With an ad-hoc signature it is a hash of the binary, and every rebuild loses the grant.

- **Checked:** By hand, 27.2, 2026-12-17: grant, commit, `scripts/build.sh`, `scripts/doctor.sh`, field `permissions`. The code hash changed and `"accessibility"` stayed true. Not checked: the ad-hoc half (`ISS: dist/build.sh`).
- **Used by:** `scripts/build.sh`.

## A grant is judged on the process that launched the app

An app started from a terminal has the terminal's permissions. Start it through `open` to have it judged on its own.

- **Checked:** Not checked, `AltTab: scripts/run.sh`, comments.
- **Used by:** every script that starts the app.

## The sandbox must be off

Accessibility control of other apps and the private window server calls do not work in a sandboxed app. That rules out the Mac App Store.

- **Checked:** Not checked: all three source apps ship without a sandbox.
- **Used by:** `scripts/build.sh`.

## macOS 27 renamed the Accessibility list

In System Settings > Privacy & Security, "Accessibility" is now "Device Control and Data Access", and the Screen Recording list is headed "Screen & System Audio Recording". The old addresses still open them: `x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility` and `?Privacy_ScreenCapture`.

- **Checked:** By hand, 27.2.1, 2026-12-17: `plutil -convert json -o - /System/Library/ExtensionKit/Extensions/SecurityPrivacyExtension.appex/Contents/Resources/Localizable.loctable`, keys `ACCESSIBILITY` and `SCREEN_CAPTURE_HEADER` under `en`, and the first address opened. Not checked: the second address.
- **Used by:** `PermissionRow`, `PermissionTracker`.

## The permission prompt only shows while the app has no entry

macOS shows a permission's prompt only while the app is missing from that permission's list. Once it is in the list, switched on or off, the request returns and shows nothing, so the app has to open the list itself. The private `TCCAccessPreflight` tells the two apart: 2 means no entry. Test only for 2. What 0 means is less clear: it came back for a permission that was allowed and not listed.

- **Checked:** By hand, 27.2, 2026-12-17, only that both permissions give 0 when granted: `scripts/doctor.sh`, field `permissions`. Not checked: the answer 2, and an entry that is switched off (`AltTab: src/macos/SystemPermissions.swift:97-115`, measured on 27).
- **Used by:** `PermissionTracker.request`, `PermissionReader.hasNoEntry`.

## Permission changes arrive as a Darwin notification

The permission daemon (tccd) posts `com.apple.tcc.access.changed` right after each write to its database: for any app, any permission, granted or taken away, once for each write. So nothing has to poll. Don't use the distributed notification `com.apple.accessibility.api` for this: System Settings posts it before the daemon has written the change.

- **Checked:** By hand, 27.2.1, 2026-12-17, for this app's Accessibility: switch it off and on in System Settings while the app runs. It starts again into onboarding, and then starts its features. Not checked: other apps' changes, bursts, the timing (about 30 ms) and the remark on the other notification (`AltTab: src/macos/SystemPermissions.swift:6-25`, measured on 27).
- **Used by:** `PermissionTracker.start`.

## AXIsProcessTrusted can hold a stale answer

`AXIsProcessTrusted` answers from a cache in the process that is refreshed when `com.apple.accessibility.api` arrives. That comes before the change is written, so the cache can take the old value and keep it. The private `TCCAccessCheckAuditToken` asks the daemon each time, which takes about 10 ms, and is right by the time `com.apple.tcc.access.changed` arrives.

- **Checked:** By hand, 27.2.1, 2026-12-17, that the private call answers (`scripts/doctor.sh`, field `tccCheckAccessibility`) and follows a change without a relaunch. Not checked: the stale cache (`AltTab: src/macos/SystemPermissions.swift:142-146`, measured on 27).
- **Used by:** `PermissionReader`, through `TccCheckOwnAccess`. It falls back to the public call when the private one is gone.

## Screen Recording changes show in window titles at once

`CGPreflightScreenCaptureAccess` keeps the answer it had at launch, but the window server applies a change at once. Without the permission it blanks the title of every ordinary window (layer 0) of another process. With it, titles appear and `SCShareableContent` works, with no relaunch. So reading other apps' titles is the cheap and silent check, and `SCShareableContent` decides when no other app has a titled window.

Owner, layer and bounds of every window can be read without the permission.

- **Checked:** By hand, 27.2, 2026-12-17, for owner, layer and bounds: `scripts/probe-window-move.sh` at `4431116` on a build without the permission. Not checked: what a change does while the app runs (`AltTab: src/macos/SystemPermissions.swift:199-245`, measured on 27).
- **Used by:** `PermissionReader`.

## Capturing a window needs Screen Recording

Without it, `SCShareableContent` fails with `SCStreamError` -3801, "The user declined TCCs for application, window, display capture". Only that error is about the permission. Any other says that the capture service was interrupted or found no display.

- **Checked:** By hand, 27.2, 2026-12-17: `scripts/probe-window-move.sh` at `4431116` before the permission was given, field `errors`.
- **Used by:** `PermissionReader.isReadable`, everything that captures.

## Asking ScreenCaptureKit without the permission shows the prompt, and the call can hang

`SCShareableContent` without the permission shows the system prompt, and puts the app back in the list the moment the user removed it. So don't ask while the app has no entry. The call can also stay without an answer for a long time and cannot be cancelled. No answer within 6 seconds means unknown, not denied, and is asked again.

- **Checked:** Not checked, `AltTab: src/macos/SystemPermissions.swift:214-215, 256, 309-323`.
- **Used by:** `PermissionReader`, `PermissionCheckRetry`.

## macOS offers to quit and reopen an app that is granted Screen Recording while it runs

When the user agrees, macOS ends the process and starts the app again. So onboarding can end with a second launch that finds both permissions and shows no window. Nothing has to handle it.

- **Checked:** By hand, 27.2.1, 2026-12-20. Not checked: declining.
- **Used by:** onboarding.

## An event tap cannot be created before Accessibility is granted

`CGEventTapCreate` fails until then, so the tap service is made only once the grant is there.

- **Checked:** By hand, 27.2.1, 2026-12-17, that it works with the grant: `scripts/doctor.sh`, check `an event tap can be created`. Not checked: that it fails without (`ISS: AppDelegate.swift:62-66`).
- **Used by:** `EventTapService.add`, `AppShell`.

## A capture still out when the process dies makes macOS show a permission dialog

For each ScreenCaptureKit capture that is not answered when its process ends, macOS asks the user for Screen Recording again. So wait for captures that are out on every way out the app has a say in, and send no new one meanwhile. A capture macOS never answers is given up after 5 seconds, which is also how long the wait may take. A Swift trap does not wait: its handler runs on the thread that trapped.

- **Checked:** Not checked, `AltTab: src/main.swift:20-22, 74-80`.
- **Used by:** `ActiveWindowCaptures`, `TrackingEngine.finishCaptures`, `AppShell`, `ExitSignals`.
- **Recheck when:** a Screen Recording dialog is seen after a quit.

## Every capture costs macOS's permission service, and too many make it ask again

For each capture macOS checks the app's signature three times, about 39 ms of its permission service's processor time. A capture of every window at every Space switch is enough, on a busy desktop, to exhaust the service and make macOS ask for Screen Recording again.

So with no panel open, only three events capture: a focus change (the two windows involved), a new window, and a settled Space switch (the windows on the Spaces now showing). Two captures may be out at once, and one per window in 200 ms.

- **Checked:** Not checked, `AltTab: src/window-model/WindowEventReducer.swift:929-935`, measured on 27, and `src/window-capture/WindowCaptureScreenshots.swift:331-336`.
- **Used by:** `WindowEventReducer`, `WindowThumbnails`, `ActiveWindowCaptures`.
- **Recheck when:** macOS asks for Screen Recording though it is granted, or the menu bar shows the recording indicator for longer than a moment.
