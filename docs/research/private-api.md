# Private API

Every private symbol Glazier calls. They are declared in `Sources/PrivateAPI` and nowhere else, and its header says what each one does. This file says where each is found and how `scripts/doctor.sh` checks it after a macOS update.

## The calls

All are there on macOS 27.2.1. "Compared" means that `doctor` calls it and holds the answer against a public one. "There" means that it changes something, so `doctor` only looks whether it exists.

| Calls | Found in | `doctor` |
| --- | --- | --- |
| `CGSMainConnectionID`, `CGSCopyManagedDisplaySpaces`, `CGSGetActiveSpace`, `CGSCopySpacesForWindows` | CoreGraphics | Compared: the active Space is the current one of a display, a window's Space is in the list |
| `CGSManagedDisplayGetCurrentSpace`, `CGSCopyWindowsWithOptionsAndTags`, `CGSCopyWindowProperty` | CoreGraphics | Compared with the Space list and with the windows on screen. The third is called, and has to report success |
| `CGSCopyActiveMenuBarDisplayIdentifier` | CoreGraphics | Compared: it names a connected display. The app calls it only with more than one display, so it has never run in use |
| `CGSIsSymbolicHotKeyEnabled` | CoreGraphics | Called: whether macOS answers Command Tab |
| `CGSSetSymbolicHotKeyEnabled` | CoreGraphics | There |
| `SLSWindowQueryWindows`, `SLSWindowQueryResultCopyWindows` and eleven `SLSWindowIterator*` calls | SkyLight | Compared with the public window list |
| `SLSRegisterConnectionNotifyProc`, `SLSRequestNotificationsForWindows`, `_SLPSSetFrontProcessWithOptions`, `SLSSpaceSetFrontPSN`, `SLPSPostEventRecordTo` | SkyLight | There |
| `SLSBridgedShowSpacesOperation`, `SLSBridgedHideSpacesOperation`, `SLSBridgedManagedDisplaySetCurrentSpaceOperation` | SkyLight, Objective-C classes | There, with the methods and argument types the call passes |
| `_AXUIElementGetWindow` | HIServices | Compared: the number is that of a window of the app |
| `_AXUIElementCreateWithRemoteToken` | HIServices | There |
| `GetProcessForPID`, `GetProcessInformation` | HIServices | Called for its own process |
| `TCCAccessCheckAuditToken`, `TCCAccessPreflight` | TCC | Called. `scripts/probe-permissions.sh` prints the answers |

## A symbol that goes missing must not stop the app from starting

- Calls in CoreGraphics, SkyLight and HIServices are weak imports. Calling a missing one crashes, so each group has a function that says whether it is there: `SpaceCallsAreAvailable`, `WindowTrackingCallsAreAvailable`, `SystemShortcutCallsAreAvailable`, `MenuBarDisplayCallIsAvailable`.
- The two TCC calls are looked up with `dlsym` in `/System/Library/PrivateFrameworks/TCC.framework/TCC` at first use, and the three SkyLight classes by name in the Objective-C runtime. Nothing is linked for them.
- SkyLight is linked, with the search path `/System/Library/PrivateFrameworks` in the target's linker settings. SwiftPM accepts such a flag only in the root package.

## How a C declaration reaches Swift

- A header that marks one pointer `_Nullable` must mark every pointer, or the module does not build. `PrivateAPI.h` marks none, so every object comes out as an implicitly unwrapped optional.
- `CF_RETURNS_RETAINED` on a function makes Swift take the result as a managed object, with no `takeRetainedValue()`. After the name of a `CFTypeRef *` parameter it makes that an `inout AnyObject?`.
- Swift refuses to call what has been deprecated since macOS 10.9, so `GetProcessForPID` and `GetProcessInformation` are called from C.
- `SLSWindowIteratorGetBounds` returns a struct and works as a plain C declaration on Apple Silicon. AltTab had to look it up with `dlsym` for Intel.

## Undocumented events and numbers

| What | Where it is written down |
| --- | --- |
| CGEvent types 29 (Gesture) and 30 (DockControl), field 55, fields 110 to 169, and the gesture phases | `Sources/PrivateAPI/include/PrivateAPI.h` |
| Serialized event field 4205, a block of IOHID data | `spaces.md` "Each faked event needs a raw HID block appended to its bytes" |
| CGEvent type 13, clicks at the annotated session tap, with fields 40, 50, 51 and 83 | `WindowAttentionEvents` in `WindowTracking` |
| Window server notifications 804, 806, 807, 808, 811, 815, 816, 1325, 1326, 1329, 1401 | `WsNotification` in `WindowTracking` |

## An Accessibility element holds its ID at offset 0x20

The struct behind an `AXUIElement` has a pointer to a CFData at offset 0x20, and the first 8 bytes of that data are the element's ID in its app. Nothing public gives this ID. A moved layout does not announce itself: it shows as a wrong ID, or as a crash in `CFGetTypeID` or in a retain.

- **Checked:** By test (test: AXUIElementTests.theIdReadFromAnElementIsTheOneItWasMadeWith), 27.2.1, 2026-12-23, on an element made from a token. Not checked: an element that an app answered with.
- **Used by:** `AXUIElement.id`, to look for an app's windows near the ones it knows, and to tell tab groups apart.
