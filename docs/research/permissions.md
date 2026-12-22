# Permissions

What the app must be granted, and how macOS decides whether it has been. All entries: **How verified:** `UNVERIFIED (read in source)` unless stated. **Verified on:** not yet. **Recheck when:** any macOS update.

## Which permissions each feature needs

| Feature | Accessibility | Screen Recording | Input Monitoring |
| --- | --- | --- | --- |
| Space switching | yes (event tap, posting events) | no | no |
| Window snapping | yes | no | no |
| Window switcher | yes | only for thumbnails. Can be skipped. | no |

- **Evidence:** ISS `AppDelegate.swift:62-66`. Rectangle `AccessibilityAuthorization.swift:35`. AltTab `PermissionFlow` and `PermissionFlowSpecs.md`.
- **Relied on by:** `Permissions`. Onboarding asks for Screen Recording only when thumbnails are wanted.

## macOS remembers a grant by the app's signature, not its path

- **Rule:** The grant is stored against the app's "designated requirement", a rule derived from its code signature. With an ad-hoc signature that rule is a hash of the binary, so every rebuild loses the grant. With a stable certificate the rule names the certificate and bundle ID, so the grant survives rebuilds.
- **Evidence:** `ISS: dist/build.sh` (prints the designated requirement and warns for ad-hoc).
- **How verified:** `VERIFIED (command)`. Accessibility was granted to a build with code hash `e9e62f3a…`. After a rebuild the hash was `69159aa8…` and `scripts/probe-permissions.sh` still reported `"accessibility" : true`. Both builds were signed with `Local Self-Signed`, and `scripts/build.sh` printed the same designated requirement for both. To repeat: grant, commit anything (the commit hash is stamped into the bundle, which changes the code hash), `scripts/build.sh`, `scripts/probe-permissions.sh`. The ad-hoc half of the rule is `UNVERIFIED (read in source)`.
- **Verified on:** macOS 27.2, 2026-12-17.
- **Relied on by:** `scripts/build.sh` signs with the `Local Self-Signed` certificate when it is in the keychain.

## A grant is judged on the process that launched the app

- **Rule:** An app started from a terminal inherits the terminal's permission identity. To be judged on its own grant it must be started through `open`.
- **Evidence:** `AltTab: scripts/run.sh` comments.
- **Relied on by:** every script and test that launches the app uses `open`.

## Permission changes arrive as a Darwin notification

- **Rule:** The permission daemon (tccd) posts `com.apple.tcc.access.changed` right after each write to its database: for any app and any permission, granted or revoked. A burst of writes posts once per write. Nothing is posted while idle. So the app does not need to poll. The distributed notification `com.apple.accessibility.api` is no substitute: System Settings posts it before the daemon has written the change.
- **Evidence:** `AltTab: src/macos/SystemPermissions.swift:6-11, 25`, comments, which say "measured on macOS 27: about 30 ms after the toggle". How it was measured is not recorded. Rectangle polls `AXIsProcessTrusted` every 0.3 seconds instead (`Rectangle: AccessibilityAuthorization.swift:35`).
- **How verified:** `VERIFIED (command)` for this app's own Accessibility grant, in both directions. On 2026-12-17 the owner switched Glazier Dev off in System Settings while it ran: the process was replaced by a new one (30186 became 30636), which is the relaunch `PermissionTracker` triggers on a not-granted reading. They switched it back on: the new process logged `registered 1 of 1 hotkeys`, which only happens after a granted reading, with no relaunch in between. Nothing polls, so both readings came from the notification. To repeat: start the dev build, toggle its grant, watch `pgrep -f "Glazier Dev.app"` and the log. `UNVERIFIED (read in source)` for the timing, for other apps' changes, for bursts and for the remark about `com.apple.accessibility.api`.
- **Verified on:** macOS 27.2.1, 2026-12-17.
- **Relied on by:** `Permissions` (`PermissionTracker.start`).

## AXIsProcessTrusted can hold a stale answer

- **Rule:** `AXIsProcessTrusted` answers from a cache inside the process, refreshed when `com.apple.accessibility.api` arrives. That arrives before the daemon writes the change, so the refresh can capture the old value, which then sticks until the next post. The private `TCCAccessCheckAuditToken` asks the daemon each time (about 10 ms) and is already correct when `com.apple.tcc.access.changed` arrives.
- **Evidence:** `AltTab: src/macos/SystemPermissions.swift:142-146`, comment, "measured on macOS 27, in both directions".
- **How verified:** `UNVERIFIED (read in source)` for the stale cache and the timing. `VERIFIED (command)` that the private symbol exists and answers: `scripts/probe-permissions.sh` printed `"tccCheckAccessibility" : 1` with Accessibility granted, agreeing with the public call. It also answered "not granted" and then "granted" inside one process during the owner's toggle test (see "Permission changes arrive as a Darwin notification"), so it follows a change without a relaunch.
- **Verified on:** macOS 27.2.1, 2026-12-17.
- **Relied on by:** `Permissions` (`PermissionReader`), through `TccCheckOwnAccess` in `PrivateAPI`. It falls back to `AXIsProcessTrusted` if the symbol is gone.

## The permission prompt only shows while the app has no entry

- **Rule:** macOS shows a permission's prompt only while the app has no entry in that permission's list in System Settings. Once it has one, switched on or off, the request returns without showing anything, so the app must open the list itself. The private `TCCAccessPreflight` tells the two apart: it answers 2 while there is no entry and 0 once there is.
- **Evidence:** `AltTab: src/macos/SystemPermissions.swift:97-115`, comments, "measured on macOS 27".
- **How verified:** `UNVERIFIED (read in source)`, except: `scripts/probe-permissions.sh` printed 0 for both `tccPreflightAccessibility` and `tccPreflightScreenRecording` on a build that holds both grants (`VERIFIED (command)`). The answer 2, and an entry that is switched off, were not seen here. One observation does not fit "0 means the app has an entry": for `kTCCServiceListenEvent` the call answered 0 while the owner saw no Glazier Dev entry in the Input Monitoring list (2026-12-17). So 0 may mean "allowed", not "listed". The code only tests for 2, which both readings agree means no entry.
- **Verified on:** macOS 27.2, 2026-12-17, granted state only.
- **Relied on by:** `Permissions` (`PermissionTracker.request`, `PermissionReader.hasNoEntry`).

## Screen Recording changes show in window titles at once

- **Rule:** After Screen Recording is granted or revoked while the app runs, `CGPreflightScreenCaptureAccess` keeps its launch-time answer, but the window server applies the change at once. Without the permission it blanks the title of every ordinary (layer 0) window of another process. Some system windows on other layers keep theirs. With it, titles appear and `SCShareableContent` works with no relaunch. So reading other apps' titles is the cheap, silent check, and `SCShareableContent` confirms when no other app has a titled window.
- **Evidence:** `AltTab: src/macos/SystemPermissions.swift:199-202, 209, 244-245`, comments, "measured on macOS 27".
- **How verified:** `UNVERIFIED (read in source)`. `scripts/probe-permissions.sh` printed `"trackedScreenRecording" : "granted"` on a build that holds the grant, which only shows the granted path.
- **Relied on by:** `Permissions` (`PermissionReader`).

## macOS offers to quit and reopen an app that is granted Screen Recording while it runs

- **Rule:** When the user switches Screen Recording on for an app that is running, macOS asks whether to quit and reopen it. If the user agrees, macOS ends the process and starts the app again. So a grant made during onboarding can end with a second launch, which finds both permissions in place and starts the features without showing onboarding.
- **Evidence:** The release build's first run, 2026-12-20. Process 61792 logged `space switching started` at 10:34:23, and a new process, 61880, logged it again at 10:34:30. The owner confirmed that macOS asked to restart the app on granting the optional access.
- **How verified:** `VERIFIED (command)`, by hand, once: grant Screen Recording to a running build in System Settings, accept the restart, then `/usr/bin/log show --last 5m --info --predicate 'subsystem == "com.yukisaitoo.Glazier"'` and compare the process IDs.
- **Verified on:** macOS 27.2.1, 2026-12-20.
- **Recheck when:** a macOS update.
- **Relied on by:** `Permissions` (onboarding). Nothing has to handle it: the second launch is an ordinary one. Not tried: declining the restart.

## Asking ScreenCaptureKit without the permission shows the prompt, and the call can hang

- **Rule:** Calling `SCShareableContent` while Screen Recording is not granted shows the system prompt, and puts the app back in the Screen Recording list the moment the user removed it. The call can also fail to answer for a long time, and it cannot be cancelled. A check that has not answered in 6 seconds is unknown, not a denial.
- **Evidence:** `AltTab: src/macos/SystemPermissions.swift:214-215, 256, 309-323`, and `PermissionCheckRetrySpecs.md`.
- **How verified:** `UNVERIFIED (read in source)`.
- **Relied on by:** `Permissions` (`PermissionReader` skips the call when the user waived the permission or the app has no entry, and reports a timeout as unknown. `PermissionCheckRetry` retries an unknown).

## An event tap cannot be created before Accessibility is granted

- **Rule:** `CGEventTapCreate` fails until the grant exists. ISS retries every second.
- **Evidence:** `ISS: AppDelegate.swift:62-66`.
- **How verified:** `VERIFIED (command)` for the granted half: `scripts/doctor.sh` reports `an event tap can be created` as passed, for a tap on the session that can swallow events, on a build that holds Accessibility and not Input Monitoring. `UNVERIFIED (read in source)` that creation fails without the grant.
- **Verified on:** macOS 27.2.1, 2026-12-17.
- **Relied on by:** `Input` (`EventTapService.add` returns nil when macOS refuses). `AppShell` creates the service only once `Permissions` reports the grant.

## macOS 27 renamed the Accessibility list

- **Rule:** On macOS 27 the list in System Settings, Privacy & Security, that used to be called "Accessibility" is called "Device Control and Data Access". The Screen Recording list is headed "Screen & System Audio Recording". The settings pane is still opened with `x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility`, and Screen Recording with `?Privacy_ScreenCapture`.
- **Evidence:** Apple's English strings in the Privacy & Security settings extension: the key `ACCESSIBILITY` is "Device Control and Data Access" and `SCREEN_CAPTURE_HEADER` is "Screen & System Audio Recording". `AltTab: src/macos/SystemPermissions.swift:153, 224` for the two addresses.
- **How verified:** `VERIFIED (command)` for the two names: `plutil -convert json -o - /System/Library/ExtensionKit/Extensions/SecurityPrivacyExtension.appex/Contents/Resources/Localizable.loctable`, then read the two keys under `en`. `VERIFIED (command)` for the Accessibility address: `open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"` opened the right list for the owner's toggle test. The Screen Recording address is `UNVERIFIED (read in source)`.
- **Verified on:** macOS 27.2.1, 2026-12-17.
- **Recheck when:** a macOS update. Apple has renamed both lists before.
- **Relied on by:** `Permissions` (`PermissionRow` titles each permission with its list's name. `PermissionTracker.request` opens the two addresses).

## The sandbox must be off

- **Rule:** Accessibility control of other apps and the private window server calls do not work in a sandboxed app. All three source apps ship unsandboxed. This rules out the Mac App Store.
- **Evidence:** `AltTab: alt_tab_macos.entitlements`. Rectangle's entitlements files are empty.
- **Recheck when:** never expected to change.
- **Relied on by:** `scripts/build.sh`.

## A capture still out when the process dies makes macOS show a permission dialog

- **Rule:** A ScreenCaptureKit capture that macOS has not answered when its process ends makes macOS ask the user for Screen Recording again, once for each such capture. So a process that captures waits for its outstanding captures on every way out it has a say in, and sends no new one meanwhile. A capture macOS never answers is given up after 5 seconds, which is also how long the wait may take.
- **Evidence:** `AltTab: src/main.swift:20-22` ("leaves macOS to ask the user for screen-recording consent, once per in-flight capture"), `:74-80`, and `src/window-capture/WindowCaptureScreenshots.swift:324-325` ("macOS pops permission dialogs for a capture still outstanding when the process dies").
- **How verified:** `UNVERIFIED (read in source)`.
- **Verified on:** not yet.
- **Recheck when:** a Screen Recording dialog is seen after a quit.
- **Relied on by:** `WindowTracking` (`ActiveWindowCaptures`, `TrackingEngine.finishCaptures`), `AppShell` (`applicationShouldTerminate`), `Switcher` (`ExitSignals`). A Swift trap does not wait: its handler runs on the thread that trapped.

## Every capture costs macOS's permission service, and too many make it ask again

- **Rule:** Each ScreenCaptureKit capture makes macOS validate the app's signature three times in its permission service, about 39 ms of that service's processor time. Capturing every window on every Space switch is enough, on a busy desktop, to exhaust the service and make macOS ask for Screen Recording again. So with no UI open only a few events capture: a focus change (the two windows involved), a new window, and a settled Space switch (the windows on the Spaces now showing). Captures are also kept to two in flight and one per window per 200 ms.
- **Evidence:** `AltTab: src/window-model/WindowEventReducer.swift:929-935` ("measured on macOS 27"), `src/window-capture/WindowCaptureScreenshots.swift:331-336` for the two in flight, `WindowThumbnails.swift:6` for the 200 ms.
- **How verified:** `UNVERIFIED (read in source)`.
- **Verified on:** not yet.
- **Recheck when:** macOS asks for Screen Recording again though it is granted, or the menu bar shows the recording indicator for longer than a moment.
- **Relied on by:** `WindowTracking` (`WindowEventReducer`, `WindowThumbnails`, `ActiveWindowCaptures`).
