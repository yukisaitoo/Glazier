// Every private macOS symbol Glazier calls is declared in this module and nowhere else.
// What each one does and how it was checked: docs/research/private-api-inventory.md.

#ifndef GLAZIER_PRIVATE_API_H
#define GLAZIER_PRIVATE_API_H

#include <ApplicationServices/ApplicationServices.h>
#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CoreGraphics.h>
#include <stdbool.h>
#include <stdint.h>

typedef int CGSConnectionID;
typedef uint64_t CGSSpaceID;

// The four window server calls are weak imports: if a macOS update removes one, the app still launches, and
// `SpaceCallsAreAvailable` says so. Calling one that is missing crashes, so check first.

/// This process's connection to the window server.
extern CGSConnectionID CGSMainConnectionID(void) __attribute__((weak_import));

/// One dictionary per display, each listing that display's Spaces and its current Space.
extern CFArrayRef CGSCopyManagedDisplaySpaces(CGSConnectionID connection) CF_RETURNS_RETAINED __attribute__((weak_import));

/// The Space the user is on, on the display that has keyboard focus.
extern CGSSpaceID CGSGetActiveSpace(CGSConnectionID connection) __attribute__((weak_import));

/// The Spaces the given windows are on, as numbers. `windowIDs` is an array of window numbers.
/// A `mask` of 7 means every kind of Space.
extern CFArrayRef CGSCopySpacesForWindows(CGSConnectionID connection, int mask, CFArrayRef windowIDs)
    CF_RETURNS_RETAINED __attribute__((weak_import));

/// Whether all four calls above exist on this macOS.
bool SpaceCallsAreAvailable(void);

/// The `mask` for CGSCopySpacesForWindows that means every kind of Space.
enum {
    kCGSAllSpacesMask = 7,
};

// The window query calls live in SkyLight, a private system framework this module links. They are weak
// imports too, and `WindowQueryCallsAreAvailable` says whether they are all there.
// See docs/research/window-server.md "One query reads every field of many windows".

/// Asks the window server about the given windows in one round trip. `windowIDs` is an array of window
/// numbers. The answer is a snapshot: the iterator calls below read it without asking again.
/// Without `kSLSWindowQueryTitles` in `options`, every title reads as NULL.
extern CFTypeRef SLSWindowQueryWindows(CGSConnectionID connection, CFArrayRef windowIDs, int options)
    CF_RETURNS_RETAINED __attribute__((weak_import));

enum {
    kSLSWindowQueryTitles = 1 << 0,
};

/// An iterator over the rows of a query's answer. It starts before the first row.
extern CFTypeRef SLSWindowQueryResultCopyWindows(CFTypeRef query) CF_RETURNS_RETAINED __attribute__((weak_import));

/// Moves to the next row. False when there is none.
extern bool SLSWindowIteratorAdvance(CFTypeRef iterator) __attribute__((weak_import));

extern CGWindowID SLSWindowIteratorGetWindowID(CFTypeRef iterator) __attribute__((weak_import));
/// The window this one is attached to, such as a sheet's document window. 0 when it stands alone.
extern CGWindowID SLSWindowIteratorGetParentID(CFTypeRef iterator) __attribute__((weak_import));
extern pid_t SLSWindowIteratorGetPID(CFTypeRef iterator) __attribute__((weak_import));
extern int32_t SLSWindowIteratorGetLevel(CFTypeRef iterator) __attribute__((weak_import));
extern float SLSWindowIteratorGetAlpha(CFTypeRef iterator) __attribute__((weak_import));
/// The frame, with the origin at the top left of the main display, as Accessibility reports it.
extern CGRect SLSWindowIteratorGetBounds(CFTypeRef iterator) __attribute__((weak_import));
/// Two bit fields and a mask of Space kinds. WindowTracking's `WsWindowState` names the bits that are understood.
extern uint64_t SLSWindowIteratorGetAttributes(CFTypeRef iterator) __attribute__((weak_import));
extern uint64_t SLSWindowIteratorGetTags(CFTypeRef iterator) __attribute__((weak_import));
extern uint64_t SLSWindowIteratorGetSpaceTypeMask(CFTypeRef iterator) __attribute__((weak_import));
/// NULL when the title was not asked for.
extern CFStringRef SLSWindowIteratorCopyTitle(CFTypeRef iterator) CF_RETURNS_RETAINED __attribute__((weak_import));

// The rest of what window tracking calls. Weak imports again: `WindowTrackingCallsAreAvailable` covers these
// and the window query calls above.

/// The Space a display is showing. `displayUUID` is the display's "Display Identifier" in the Space list.
extern CGSSpaceID CGSManagedDisplayGetCurrentSpace(CGSConnectionID connection, CFStringRef displayUUID) __attribute__((weak_import));

/// The window numbers on the given Spaces, front to back within a Space. `owner` 0 means every app.
/// `options` are the `kCGSCopyWindows*` bits. The two tag pointers take a mask of tags a window must have and
/// must not have, and must not be NULL: point them at zeroes to ask for no filtering.
extern CFArrayRef CGSCopyWindowsWithOptionsAndTags(
    CGSConnectionID connection, uint32_t owner, CFArrayRef spaceIDs, uint32_t options, uint64_t *setTags, uint64_t *clearTags
) CF_RETURNS_RETAINED __attribute__((weak_import));

enum {
    kCGSCopyWindowsInvisible1 = 1 << 0,
    // Windows of an app assigned to all Spaces, and windows at the screen saver level.
    kCGSCopyWindowsScreenSaverLevel = 1 << 1,
    kCGSCopyWindowsInvisible2 = 1 << 2,
};

/// One window server property of a window, such as "kCGSWindowTitle". `value` is filled with a retained object.
extern CGError CGSCopyWindowProperty(
    CGSConnectionID connection, CGWindowID window, CFStringRef property, CFTypeRef *value CF_RETURNS_RETAINED
) __attribute__((weak_import));

/// Called by the window server for one kind of event on a connection: the event's number, its payload and the
/// payload's length, the context given at registration, and the connection. The payload is only valid during the
/// call, and the call comes on whichever thread reads the connection.
typedef void (*CGSConnectionNotifyProc)(uint32_t event, void *data, size_t length, void *context, CGSConnectionID connection);

extern CGError SLSRegisterConnectionNotifyProc(CGSConnectionID connection, CGSConnectionNotifyProc proc, uint32_t event, void *context)
    __attribute__((weak_import));

/// Sets the list of windows this connection hears order, destroy and focus events about. It replaces the list:
/// see docs/research/window-server.md "Asking for window notifications replaces the previous watch list".
extern CGError SLSRequestNotificationsForWindows(CGSConnectionID connection, CGWindowID *windows, int count)
    __attribute__((weak_import));

/// Makes a process frontmost with the given window in front. A `mode` of `kCPSUserGenerated` marks it as the
/// user's doing. On a window in another Space, macOS slides to that Space.
extern CGError _SLPSSetFrontProcessWithOptions(ProcessSerialNumber *psn, CGWindowID window, uint32_t mode) __attribute__((weak_import));

enum {
    kCPSUserGenerated = 0x200,
};

/// Sets which process is in front on one Space, without making it frontmost overall.
extern CGError SLSSpaceSetFrontPSN(CGSConnectionID connection, CGSSpaceID space, ProcessSerialNumber psn) __attribute__((weak_import));

/// Sends a raw event record to a process through the window server.
extern CGError SLPSPostEventRecordTo(ProcessSerialNumber *psn, uint8_t *bytes) __attribute__((weak_import));

/// The window number behind an Accessibility window element.
extern AXError _AXUIElementGetWindow(AXUIElementRef element, CGWindowID *window) __attribute__((weak_import));

/// An Accessibility element from its raw token: the process ID (4 bytes), 0 (4 bytes), 0x636f636f (4 bytes) and
/// the element's ID (8 bytes), in host byte order. NULL when the token names nothing.
extern AXUIElementRef _AXUIElementCreateWithRemoteToken(CFDataRef token) CF_RETURNS_RETAINED __attribute__((weak_import));

// Apple's `GetProcessForPID` and `GetProcessInformation`. Apple deprecated both in macOS 10.9, so Swift refuses
// to call them, and nothing public gives a process serial number, which the three focus calls above take.

extern OSStatus ProcessSerialNumberForPID(pid_t pid, ProcessSerialNumber *psn);
/// `info->processType` reads 'XPC!' for an XPC service.
extern OSErr ProcessInformationForSerialNumber(const ProcessSerialNumber *psn, ProcessInfoRec *info);

/// Whether every call window tracking makes exists on this macOS: the window query calls and the ones above.
bool WindowTrackingCallsAreAvailable(void);

// The two calls for macOS's own shortcuts. Weak imports: `SystemShortcutCallsAreAvailable` says whether both exist.
// See docs/research/input.md "Turning off a system shortcut outlives the app".

/// Switches one of macOS's own shortcuts on or off for the whole login session. It stays as set after this
/// process has gone. `hotKey` is one of the numbers below.
extern CGError CGSSetSymbolicHotKeyEnabled(int hotKey, bool isEnabled) __attribute__((weak_import));
extern bool CGSIsSymbolicHotKeyEnabled(int hotKey) __attribute__((weak_import));

enum {
    /// Command Tab, the Dock's app switcher.
    kCGSHotKeyCommandTab = 1,
    /// Command Shift Tab, the same switcher going backwards.
    kCGSHotKeyCommandShiftTab = 2,
};

bool SystemShortcutCallsAreAvailable(void);

/// The UUID, as text, of the display whose menu bar is the lit one: the display the user is working on.
/// A weak import: `MenuBarDisplayCallIsAvailable` says whether it exists.
extern CFStringRef CGSCopyActiveMenuBarDisplayIdentifier(CGSConnectionID connection) CF_RETURNS_RETAINED __attribute__((weak_import));

bool MenuBarDisplayCallIsAvailable(void);

// Undocumented CGEvent fields and values, used to read and to post Dock swipes.
// See docs/research/spaces.md "An instant switch is a faked trackpad swipe sent to the Dock".

enum {
    kCGSEventTypeField = 55,
    kCGEventGestureHIDType = 110,
    kCGEventGestureSwipeMask = 115,
    kCGEventGestureSwipeMotion = 123,
    kCGEventGestureSwipeProgress = 124,
    kCGEventGestureSwipePositionX = 125,
    kCGEventGestureSwipePositionY = 126,
    kCGEventGestureSwipeVelocityX = 129,
    kCGEventGestureSwipeVelocityY = 130,
    kCGEventGesturePhase = 132,
    kCGEventGesturePhaseAlias = 134,
    kCGEventGestureZoomDeltaY = 138,
    // Real swipes carry a mach timestamp here
    kCGEventGestureSwipeMachTimestamp = 169,
};

// See IOHIDEventType enum in IOHIDFamily
enum {
    kIOHIDEventTypeVelocity = 9,
    kIOHIDEventTypeDockSwipe = 23,
};

typedef uint32_t CGSEventType;
enum {
    kCGSEventGesture = 29,
    kCGSEventDockControl = 30,
};

typedef CF_ENUM(uint8_t, CGSGesturePhase) {
    kCGSGesturePhaseBegan = 1,
    kCGSGesturePhaseChanged = 2,
    kCGSGesturePhaseEnded = 4,
    kCGSGesturePhaseCancelled = 8,
};

enum {
    kCGGestureMotionHorizontal = 1,
};

// The direct Space switch is three Objective-C classes in SkyLight. They are found by name when first asked
// for, so the app still links and runs if a macOS update removes or changes one.
// See docs/research/spaces.md "A Space can be made current with three SkyLight operations".

/// Whether the three classes exist with the methods `MakeSpaceCurrent` calls. Looked up once.
bool DirectSpaceSwitchCallsAreAvailable(void);

/// Makes `space` the Space its display shows, with no animation: shows it, hides `otherSpaces` and sets it
/// current. `displayIdentifier` and the Space IDs are those of one entry of `CGSCopyManagedDisplaySpaces`, and
/// `otherSpaces` holds every other Space of that entry as 64-bit numbers. The change reaches the screen after
/// the call has returned. False, with nothing done, when a class is missing or an operation could not be made.
/// Call it on the main thread.
bool MakeSpaceCurrent(CFStringRef displayIdentifier, CGSSpaceID space, CFArrayRef otherSpaces);

// The two calls below are looked up by name in the private TCC framework when first used, so the app still
// links and runs if a macOS update removes them.

/// What a Tcc call returns when the private symbol behind it cannot be found.
enum { TccUnavailable = -1 };

/// `TCCAccessCheckAuditToken` for this process: asks the permission daemon whether `service`
/// (such as "kTCCServiceAccessibility") is granted right now. 1 granted, 0 not granted, or `TccUnavailable`.
int TccCheckOwnAccess(CFStringRef service);

/// `TCCAccessPreflight` for this process: its raw answer, or `TccUnavailable`.
int TccPreflight(CFStringRef service);

#endif
