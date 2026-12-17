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

- **Rule:** `com.apple.tcc.access.changed` fires when any grant changes, so the app does not need to poll. Rectangle polls `AXIsProcessTrusted` every 0.3 seconds instead.
- **Evidence:** `AltTab: src/macos/SystemPermissions.swift:6-22`. `Rectangle: AccessibilityAuthorization.swift:35`.
- **Relied on by:** `Permissions` uses the notification.

## An event tap cannot be created before Accessibility is granted

- **Rule:** `CGEventTapCreate` fails until the grant exists. ISS retries every second.
- **Evidence:** `ISS: AppDelegate.swift:62-66`.
- **Relied on by:** `Input` creates taps when `Permissions` reports the grant, driven by the notification above.

## The sandbox must be off

- **Rule:** Accessibility control of other apps and the private window server calls do not work in a sandboxed app. All three source apps ship unsandboxed. This rules out the Mac App Store.
- **Evidence:** `AltTab: alt_tab_macos.entitlements`. Rectangle's entitlements files are empty.
- **Recheck when:** never expected to change.
- **Relied on by:** `scripts/build.sh`.
