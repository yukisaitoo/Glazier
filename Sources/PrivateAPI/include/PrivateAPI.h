// Every private macOS symbol Glazier calls is declared in this module and nowhere else.
// What each one does and how it was checked: docs/research/private-api-inventory.md.

#ifndef GLAZIER_PRIVATE_API_H
#define GLAZIER_PRIVATE_API_H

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

/// Whether every window query call above exists on this macOS.
bool WindowQueryCallsAreAvailable(void);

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
