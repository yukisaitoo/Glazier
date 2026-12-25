#ifndef SPACE_SWITCH_CORE_H
#define SPACE_SWITCH_CORE_H

#include <ApplicationServices/ApplicationServices.h>
#include <stdbool.h>

// The core keeps its state in file-level variables with no locking. Every function below that touches that
// state must be called on one thread, the one the gesture tap runs on. ssc_space_position_in_display,
// ssc_event_format_is_known and ssc_copy_pointer_display touch no state and may be called anywhere.

// Call once, before anything else. `eventTag` is written into every event the core posts, so taps can tell
// them from real input. `logSubsystem` names the log the core writes to.
void ssc_start(int64_t eventTag, const char *logSubsystem);

// Give every event of the gesture tap (types 29 and 30) to this. Returns the event to pass on, or NULL to
// swallow it. Also give it the "tap was disabled" events, after the tap has been switched back on.
CGEventRef ssc_handle_event(CGEventType type, CGEventRef event) CF_RETURNS_NOT_RETAINED;

// Call when the user changes the natural scrolling setting.
void ssc_natural_scrolling_changed(void);

// Whether a serialized CGEvent has the format the core knows how to extend. If not, no switch can be posted.
bool ssc_event_format_is_known(void);

typedef enum {
    SSCDirectionLeft = 0,
    SSCDirectionRight = 1
} SSCDirection;

// Returns true if a switch was posted and awaits confirmation. Returns false if the move is out
// of bounds, the previous switch is unconfirmed, space info is unavailable, or posting failed
// (which may leave a partly posted gesture).
bool ssc_switch(SSCDirection direction);

// The UUID of the display the pointer is on, the one ssc_switch moves. NULL when macOS doesn't name one.
CFStringRef ssc_copy_pointer_display(void) CF_RETURNS_RETAINED;

// Replaces native horizontal Dock swipes with instant switches.
void ssc_set_swipe_override(bool enabled);

// Called once each switch is confirmed, on the thread that calls ssc_space_did_change;
// newSpaceIndex is zero-based. displayIdentifier is the UUID of the display the pointer was on when the switch was
// made, or NULL. Pass NULL to clear.
typedef void (*SSCSwitchCallback)(unsigned int newSpaceIndex, CFStringRef displayIdentifier);
void ssc_set_switch_callback(SSCSwitchCallback callback);

// Called on the calling thread just before a switch is posted, with the zero-based index of the Space it goes to.
// Pass NULL to clear.
typedef void (*SSCSwitchWillPostCallback)(unsigned int targetSpaceIndex);
void ssc_set_switch_will_post_callback(SSCSwitchWillPostCallback callback);

typedef enum {
    SSCDeclineReasonBusy = 0,   // the previous switch is unconfirmed
    SSCDeclineReasonAtEdge = 1, // there is no Space on that side
    SSCDeclineReasonFailed = 2  // no space info, or posting failed
} SSCDeclineReason;

// Called on the calling thread each time ssc_switch returns false, a trackpad swipe's included. Pass NULL to clear.
typedef void (*SSCSwitchDeclinedCallback)(SSCDeclineReason reason);
void ssc_set_switch_declined_callback(SSCSwitchDeclinedCallback callback);

// Call from activeSpaceDidChangeNotification to confirm the in-flight switch. A change that comes more than a second
// after the switch was posted confirms nothing.
void ssc_space_did_change(void);

// Asked when a trackpad swipe begins, on the thread that handles events: whether App Exposé is on screen.
// A swipe made there is left to macOS. The core cannot tell by itself: see docs/research/spaces.md
// "Mission Control cannot be detected from the Dock on macOS 27".
typedef bool (*SSCExposeQuery)(void);
void ssc_set_expose_query(SSCExposeQuery query);

// Find the active space in one CGSCopyManagedDisplaySpaces entry, falling back to
// globalActiveSpace when the display has no current space. Public so tests can feed fixtures.
bool ssc_space_position_in_display(CFDictionaryRef display, uint64_t globalActiveSpace,
                                   unsigned int *outIndex, unsigned int *outCount);

#endif /* SPACE_SWITCH_CORE_H */
