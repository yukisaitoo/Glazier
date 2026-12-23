# Private API inventory

Every private or undocumented symbol the three source apps use. This is the checklist for `PrivateAPI`, the one module allowed to declare them, and for the `doctor` command, which should probe each one read-only.

All rows: **How verified:** `UNVERIFIED (read in source)`, except where the table says otherwise. **Recheck when:** any macOS update.

Declared in `Sources/PrivateAPI` and called by Glazier so far:

- `CGSMainConnectionID`, `CGSCopyManagedDisplaySpaces`, `CGSGetActiveSpace` and `CGSCopySpacesForWindows`, as weak imports with `SpaceCallsAreAvailable` to check for them. All four link with no extra framework search path and answer on macOS 27.2.1 (`VERIFIED (command)`: `scripts/doctor.sh`). On 2026-12-17 it reported the active Space as the built-in display's current Space, and a window's Space as one in the Space list. See also `spaces.md` "The Space list is an array of per-display dictionaries".
- `TCCAccessCheckAuditToken` and `TCCAccessPreflight`, behind `TccCheckOwnAccess` and `TccPreflight`. They are looked up with `dlsym` in `/System/Library/PrivateFrameworks/TCC.framework/TCC` at first use, so nothing is linked. Both are found and answer on macOS 27.2 (`VERIFIED (command)`: `scripts/probe-permissions.sh`, see `permissions.md`).
- `SLSWindowQueryWindows`, `SLSWindowQueryResultCopyWindows` and eleven `SLSWindowIterator*` calls (`Advance`, `GetWindowID`, `GetParentID`, `GetPID`, `GetLevel`, `GetAlpha`, `GetBounds`, `GetAttributes`, `GetTags`, `GetSpaceTypeMask`, `CopyTitle`), as weak imports with `WindowTrackingCallsAreAvailable` to check for them. They are in SkyLight and not in CoreGraphics, so `PrivateAPI` links SkyLight: its linker settings add the search path `/System/Library/PrivateFrameworks`, which the linker reads inside the SDK. SwiftPM accepts that flag because this is the root package. `GetBounds` returns a struct and is declared as a plain C function, with no `dlsym`: on Apple Silicon it answers the same frame as the public window list (`VERIFIED (command)`: `scripts/doctor.sh`, check `window query answers as the window list does`, macOS 27.2.1, 2026-12-21). See `window-server.md` "One query reads every field of many windows".

- The rest of what window tracking calls, as weak imports covered by the same `WindowTrackingCallsAreAvailable`. From CoreGraphics: `CGSManagedDisplayGetCurrentSpace`, `CGSCopyWindowsWithOptionsAndTags`, `CGSCopyWindowProperty`. From SkyLight: `SLSRegisterConnectionNotifyProc`, `SLSRequestNotificationsForWindows`, `_SLPSSetFrontProcessWithOptions`, `SLSSpaceSetFrontPSN`, `SLPSPostEventRecordTo`. From HIServices: `_AXUIElementGetWindow`, `_AXUIElementCreateWithRemoteToken`. All ten exist on macOS 27.2.1. Four are also called and compared with a public answer (`VERIFIED (command)`: `scripts/doctor.sh`, 2026-12-21): the current Space of the main display equals the Space list's, the windows of the active Space include every ordinary on-screen window, the window property call returns success with a title, and the window number behind an Accessibility element is the app's on-screen window. The other six change something (they register, bring a process forward or post an event), so `doctor` only checks that they are there.
- `GetProcessForPID` and `GetProcessInformation`, behind `ProcessSerialNumberForPID` and `ProcessInformationForSerialNumber` in `PrivateAPI.c`. Apple's headers still declare both, marked deprecated since macOS 10.9, and Swift refuses to call anything deprecated that long ("unavailable in Swift"), so they are called from C. Both answer for this process, with the process type `APPL` (`VERIFIED (command)`: `scripts/doctor.sh`, check `process serial number of this process`, macOS 27.2.1, 2026-12-21).

- `CGSSetSymbolicHotKeyEnabled` and `CGSIsSymbolicHotKeyEnabled`, as weak imports with `SystemShortcutCallsAreAvailable`. Both exist on macOS 27.2.1 and the second answers (`scripts/doctor.sh`, 2026-12-21). The first is only called by `SystemCommandTab` in `Switcher`. See `input.md` "Turning off a system shortcut outlives the app".

- `CGSCopyActiveMenuBarDisplayIdentifier`, as a weak import with `MenuBarDisplayCallIsAvailable`. It exists on macOS 27.2.1 (looked up by name on 2026-12-21). It is only called with more than one display, to find the one the user is working on when no window has the focus, so it has never run in the app: `UNVERIFIED (read in source)`. `scripts/doctor.sh` calls it, check `active menu bar display call answers`, and says whether the answer names a connected display. With one display it answered that display's UUID: `VERIFIED (command)`, macOS 27.2.1, 2026-12-23.

- `SLSBridgedShowSpacesOperation`, `SLSBridgedHideSpacesOperation` and `SLSBridgedManagedDisplaySetCurrentSpaceOperation`, three Objective-C classes in SkyLight, behind `DirectSpaceSwitchCallsAreAvailable` and `MakeSpaceCurrent` in `PrivateAPI.c`. They are found by name through the Objective-C runtime at first use, and each method's argument types are compared with what the call passes, so nothing is declared or linked for them. All three exist with the expected methods on macOS 27.2.1 (`VERIFIED (command)`: `scripts/doctor.sh`, check `direct Space switch calls exist`, 2026-12-21). `doctor` does not run them: that would change Space. Only `SpaceSwitcher.jump` in `SpaceSwitching` does. See `spaces.md` "A Space can be made current with three SkyLight operations".

How a C declaration reaches Swift, learned while writing these:

- A header that marks one pointer `_Nullable` must mark every pointer, or the module does not build. `PrivateAPI.h` marks none, so every object result is an implicitly unwrapped optional in Swift.
- `CF_RETURNS_RETAINED` on a function makes Swift take the result as a managed object, with no `takeRetainedValue()`. The same mark after the name of a `CFTypeRef *` parameter makes it an `inout AnyObject?`, not a pointer to an `Unmanaged`.

Tried and taken out again: `CGSManagedDisplayIsAnimating`. It exists on macOS 27.2.1 and does not see the Dock's quick slide. See `spaces.md` "The end of the Dock's quick slide cannot be read from CGSManagedDisplayIsAnimating".

## Symbols

| Family | Symbols | Used by | Declared how |
| --- | --- | --- | --- |
| Connection | `CGSMainConnectionID` | AltTab, ISS | AltTab: `@_silgen_name` in `src/macos/api-wrappers/`. ISS: `weak_import` in `Sources/ISS/cgs_private.h:12-15`, with a NULL check at `ISS.c:49-53`. |
| Spaces, read | `CGSCopyManagedDisplaySpaces`, `CGSManagedDisplayGetCurrentSpace`, `CGSGetActiveSpace`, `CGSCopySpacesForWindows`, `CGSCopyWindowsWithOptionsAndTags` | AltTab, ISS | AltTab: `SkyLight.framework.swift:38-80`. ISS: `cgs_private.h`. |
| Window properties | `CGSCopyWindowProperty`, `CGSCopyActiveMenuBarDisplayIdentifier` | AltTab | `@_silgen_name` |
| Window capture | `CGSHWCaptureWindowList` | AltTab, only below macOS 26 | `@_silgen_name`. Not needed here: macOS 27 uses ScreenCaptureKit. |
| Focus | `_SLPSSetFrontProcessWithOptions`, `SLSSpaceSetFrontPSN`, `SLPSPostEventRecordTo` | AltTab | `SkyLight.framework.swift:98-129` |
| Notifications | `SLSRegisterConnectionNotifyProc`, `SLSRequestNotificationsForWindows` | AltTab | `SkyLight.framework.swift:141-157` |
| Window query | `SLSWindowQueryWindows` and about ten `SLSWindowIterator*` getters | AltTab | `SkyLight.framework.swift:159-225`. `GetBounds` is bound through `dlsym` with the C calling convention because of a struct-return problem on Intel. |
| System shortcuts | `CGSSetSymbolicHotKeyEnabled` | AltTab | `SkyLight.framework.swift:82-92` |
| Accessibility | `_AXUIElementGetWindow`, `_AXUIElementCreateWithRemoteToken` | AltTab, Rectangle | AltTab: `@_silgen_name`. Rectangle: bridging header. |
| Process | `GetProcessForPID`, `GetProcessInformation` | AltTab | `@_silgen_name`, which gets around Swift's refusal to call them |
| Permission checks | `TCCAccessPreflight`, `TCCAccessCheckAuditToken` | AltTab | `dlsym`, `SystemPermissions.swift:118-165` |

SkyLight is linked through a framework search path into `/System/Library/PrivateFrameworks` (AltTab `config/base.xcconfig`).

## Undocumented event data

The CGEvent types, fields and phase values that Space switching uses (types 29 and 30, field 55, fields 110 to 169) are declared in `Sources/PrivateAPI/include/PrivateAPI.h`.

| What | Values | Used by |
| --- | --- | --- |
| CGEvent types | 29 (Gesture), 30 (DockControl) | ISS `cgs_private.h:21-55` |
| CGEvent fields | 55, 110 to 169 | ISS, same file |
| CGEvent fields | 40, 50, 51, 83 | AltTab `WindowAttentionEvents.swift` |
| CGEvent type | 13 (clicks, on the annotated session tap) | AltTab `WindowAttentionEvents.swift:65-79` |
| Serialized event field ID | 4205, a raw IOHID data block appended to the event's bytes | ISS `event_serialize.c:57,113-146` |
| Window server notification numbers | 804, 806, 807, 808, 811, 815, 816, 1325, 1326, 1329, 1401 | AltTab `windowserver/WsNotification.swift` |
| Dock window layers | 18 and 20, used to detect Mission Control | ISS `OverlayDetectionTests.swift:5-7`. Captured on macOS 26.2, not rechecked on 27. With Mission Control closed, `scripts/doctor.sh` on macOS 27.2.1 found no on-screen window owned by "Dock" on one run and two at layer -2147483603 on a later run the same day. ISS's tests expect one "wallpaper" Dock window per display at layer -2147483624, which was not seen. Not looked at with Mission Control open. |

## An Accessibility element holds its ID at offset 0x20

- **Rule:** The private struct behind an `AXUIElement` has a pointer to a CFData at offset 0x20, and the first 8 bytes of that data are the element's ID in its app. Nothing public gives this ID. A moved layout is not detected when it is read: it shows as a wrong ID, or as a crash in `CFGetTypeID` or in a retain.
- **Evidence:** `AltTab: src/macos/api-wrappers/AXUIElement.swift` (`id`).
- **How verified:** `VERIFIED (test: AXUIElementTests.theIdReadFromAnElementIsTheOneItWasMadeWith)`. It makes an element from a token with a known ID and reads the ID back. An element that an app answered with is of the same type, but was not part of the test.
- **Verified on:** macOS 27.2.1, 2026-12-23.
- **Recheck when:** any macOS update.
- **Relied on by:** `WindowTracking` (`AXUIElement.id`), to start a search for an app's windows near the ones it knows, and to tell tab groups apart.

## Undocumented but not private

| What | Used by |
| --- | --- |
| Reading `com.apple.WindowManager` and `com.apple.dock` preferences (Stage Manager, Dock position) | Rectangle `Utilities/StageUtil.swift` |
| The Dock's Accessibility tree, to detect Mission Control and correct the visible frame | Rectangle `Utilities/MissionControl.swift`, `ScreenDetection.swift:344-353` |
| The Darwin notification `com.apple.tcc.access.changed` | AltTab `SystemPermissions.swift:6-22` |
| The natural scrolling setting, watched through a distributed notification | ISS `ISS.c:385-411` |

Rectangle uses no CGS or SkyLight calls at all.
