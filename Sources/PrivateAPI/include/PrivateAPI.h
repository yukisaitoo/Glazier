// Every private macOS symbol Glazier calls is declared in this module and nowhere else.
// What each one does and how it was checked: docs/research/private-api-inventory.md.

#ifndef GLAZIER_PRIVATE_API_H
#define GLAZIER_PRIVATE_API_H

#include <CoreFoundation/CoreFoundation.h>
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

/// `CGSManagedDisplayIsAnimating` for this process's connection: whether the display is in the middle of a Space
/// transition. `displayIdentifier` is the display's UUID as a string, which is also its "Display Identifier" in
/// CGSCopyManagedDisplaySpaces. False when the private call is missing on this macOS.
bool DisplayIsInSpaceTransition(CFStringRef displayIdentifier);

/// Whether the call behind DisplayIsInSpaceTransition exists on this macOS.
bool SpaceTransitionCallIsAvailable(void);

/// The `mask` for CGSCopySpacesForWindows that means every kind of Space.
enum {
    kCGSAllSpacesMask = 7,
};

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
