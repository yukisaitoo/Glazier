#include "SpaceSwitchCore.h"
#include "event_serialize.h"

#include <PrivateAPI.h>

#include <mach/mach_time.h>
#include <os/log.h>
#include <stdlib.h>
#include <string.h>

// The space state of one display
typedef struct {
    unsigned int currentIndex;
    unsigned int spaceCount;
    CGSSpaceID currentSpace;
    CGSSpaceID leftSpace;  // 0 at the first space
    CGSSpaceID rightSpace; // 0 at the last space
} SSCSpaceInfo;

static os_log_t swipeLog = NULL;

static bool overlayDetectionEnabled = false;

static bool swipeOverrideEnabled = false;
static bool swipeTracking = false;
static bool swipeFired = false;

// Our macOS 27 swipes re-enter the tap with sourcePid == 0, so they carry this tag instead. Set by ssc_start.
// See docs/research/input.md "Faked events carry a tag so taps can tell them apart".
static int64_t syntheticEventTag = 0;

// A swipe whose ended event never reached us would otherwise swallow every later trackpad gesture
static const CFTimeInterval kStaleSwipeTimeout = 1.0;
static CFAbsoluteTime lastSwipeEventTime = 0;

static SSCSwitchCallback switchCallback = NULL;
static SSCSwitchWillPostCallback switchWillPostCallback = NULL;
static SSCSwitchDeclinedCallback switchDeclinedCallback = NULL;
static SSCExposeQuery exposeQuery = NULL;

// A switch is confirmed by a space-change notification, and only then does CGS
// report the new space. Switching again before that computes from the old space
// and can overshoot past the first or last one, which on macOS 27 shows a black
// space until the Dock bounces back. So only one switch is in flight; one still
// unconfirmed after kPendingSwitchTimeout is assumed dropped by the Dock.
// See docs/research/spaces.md "A switch is only finished when the active-space notification arrives".
static const CFTimeInterval kPendingSwitchTimeout = 1.0;
static CFAbsoluteTime pendingSwitchTime = 0; // 0 when no switch is in flight
// The display the last switch was made on, the one the pointer was on. The pointer can be on another by the time the
// switch lands. NULL when macOS doesn't name one.
static CFStringRef switchDisplay = NULL;

static bool cgs_symbols_available(void) {
    return (&CGSMainConnectionID != NULL) &&
           (&CGSGetActiveSpace != NULL) &&
           (&CGSCopyManagedDisplaySpaces != NULL);
}

static bool get_space_id(const void *spaceValue, CGSSpaceID *outID) {
    if (!spaceValue || CFGetTypeID(spaceValue) != CFDictionaryGetTypeID()) {
        return false;
    }
    CFNumberRef idNumber = CFDictionaryGetValue(spaceValue, CFSTR("id64"));
    return idNumber && CFGetTypeID(idNumber) == CFNumberGetTypeID() &&
           CFNumberGetValue(idNumber, kCFNumberSInt64Type, outID);
}

static bool extract_space_info_from_display(CFDictionaryRef displayDict,
                                            CGSSpaceID globalActiveSpace,
                                            SSCSpaceInfo *outInfo) {
    CFArrayRef spaces = CFDictionaryGetValue(displayDict, CFSTR("Spaces"));
    if (!spaces || CFGetTypeID(spaces) != CFArrayGetTypeID()) {
        return false;
    }

    // The display's own current space is more accurate than the global one
    CGSSpaceID activeSpace = 0;
    if (!get_space_id(CFDictionaryGetValue(displayDict, CFSTR("Current Space")), &activeSpace) ||
        activeSpace == 0) {
        activeSpace = globalActiveSpace;
    }

    unsigned int spaceCount = 0;
    bool foundActive = false;
    CGSSpaceID previousSpace = 0;
    for (CFIndex i = 0; i < CFArrayGetCount(spaces); i++) {
        CGSSpaceID spaceID = 0;
        if (!get_space_id(CFArrayGetValueAtIndex(spaces, i), &spaceID)) {
            continue;
        }
        if (!foundActive && spaceID == activeSpace) {
            outInfo->currentIndex = spaceCount;
            outInfo->currentSpace = spaceID;
            outInfo->leftSpace = previousSpace;
            foundActive = true;
        } else if (foundActive && outInfo->rightSpace == 0) {
            outInfo->rightSpace = spaceID;
        }
        previousSpace = spaceID;
        spaceCount++;
    }

    outInfo->spaceCount = spaceCount;
    return foundActive;
}

bool ssc_space_position_in_display(CFDictionaryRef display, uint64_t globalActiveSpace,
                                   unsigned int *outIndex, unsigned int *outCount) {
    SSCSpaceInfo info;
    memset(&info, 0, sizeof(info));
    if (!display || CFGetTypeID(display) != CFDictionaryGetTypeID() ||
        !extract_space_info_from_display(display, globalActiveSpace, &info)) {
        return false;
    }
    *outIndex = info.currentIndex;
    *outCount = info.spaceCount;
    return true;
}

static CFStringRef copy_cursor_display_uuid(void) {
    CGEventRef event = CGEventCreate(NULL);
    if (!event) {
        return NULL;
    }
    CGPoint cursorLocation = CGEventGetLocation(event);
    CFRelease(event);

    CGDirectDisplayID display = 0;
    uint32_t displayCount = 0;
    if (CGGetDisplaysWithPoint(cursorLocation, 1, &display, &displayCount) != kCGErrorSuccess || displayCount == 0) {
        return NULL;
    }

    CFUUIDRef uuid = CGDisplayCreateUUIDFromDisplayID(display);
    if (!uuid) {
        return NULL;
    }
    CFStringRef uuidString = CFUUIDCreateString(NULL, uuid);
    CFRelease(uuid);
    return uuidString;
}

static CFDictionaryRef find_display_dict(CFArrayRef displays, CFStringRef identifier) {
    CFDictionaryRef firstDisplay = NULL;
    for (CFIndex i = 0; i < CFArrayGetCount(displays); i++) {
        CFDictionaryRef displayDict = CFArrayGetValueAtIndex(displays, i);
        if (!displayDict || CFGetTypeID(displayDict) != CFDictionaryGetTypeID()) {
            continue;
        }
        if (!firstDisplay) {
            firstDisplay = displayDict;
        }
        if (!identifier) {
            break;
        }

        CFStringRef displayIdentifier = CFDictionaryGetValue(displayDict, CFSTR("Display Identifier"));
        if (displayIdentifier && CFGetTypeID(displayIdentifier) == CFStringGetTypeID() &&
            CFEqual(displayIdentifier, identifier)) {
            return displayDict;
        }
    }
    return firstDisplay;
}

static bool load_space_info(CFStringRef displayIdentifier, SSCSpaceInfo *info) {
    memset(info, 0, sizeof(*info));

    if (!cgs_symbols_available()) {
        os_log_error(swipeLog, "required CGS symbols missing");
        return false;
    }

    CGSConnectionID connection = CGSMainConnectionID();
    if (connection == 0) {
        os_log_error(swipeLog, "CGSMainConnectionID returned 0");
        return false;
    }

    // Only a fallback for a display without its own current space, so 0 isn't fatal
    CGSSpaceID activeSpace = CGSGetActiveSpace(connection);
    if (activeSpace == 0) {
        os_log_debug(swipeLog, "CGSGetActiveSpace returned 0");
    }

    CFArrayRef displays = CGSCopyManagedDisplaySpaces(connection);

    bool success = false;
    if (displays) {
        CFDictionaryRef display = find_display_dict(displays, displayIdentifier);
        success = display && extract_space_info_from_display(display, activeSpace, info);
        CFRelease(displays);
    }
    return success;
}

// Rounds to the smallest non-zero 16.16 fixed-point value: it keeps the direction but
// leaves nothing to animate, and the velocity still commits the switch. Full progress
// switches too, but the previous space flashes before it lands.
// See docs/research/spaces.md "An instant switch is a faked trackpad swipe sent to the Dock".
static const double kMinimalSwipeProgress = 0.000016;

// The fling on the ended phase is what commits the switch on macOS 27. The payload
// field is 16.16 fixed point, so it must stay under 32767. Same entry as above.
static const double kFlingVelocity = 9999.0;

// A window that shows on every space (FaceTime's call window) still belongs to
// the space it was created on. Landing on that home space with minimal progress
// leaves the window hidden until the next switch, so those landings use real
// progress. More progress flickers more.
// See docs/research/spaces.md "A window that shows on every Space can break the instant switch".
static const double kFloatingWindowProgress = 0.25;

static bool window_spaces_contain(CFArrayRef spaces, CGSSpaceID space) {
    for (CFIndex i = 0; i < CFArrayGetCount(spaces); i++) {
        CFNumberRef number = CFArrayGetValueAtIndex(spaces, i);
        CGSSpaceID value = 0;
        if (number && CFGetTypeID(number) == CFNumberGetTypeID() &&
            CFNumberGetValue(number, kCFNumberSInt64Type, &value) && value == space) {
            return true;
        }
    }
    return false;
}

static bool dict_double(CFDictionaryRef dict, CFStringRef key, double *out) {
    CFNumberRef number = dict ? CFDictionaryGetValue(dict, key) : NULL;
    return number && CFGetTypeID(number) == CFNumberGetTypeID() &&
           CFNumberGetValue(number, kCFNumberDoubleType, out);
}

// Visible windows below the menu bar level. Menu bar and system overlay layers, invisible
// helpers and tiny windows can't be a call window and shouldn't slow switches.
static bool is_floating_window_candidate(CFDictionaryRef info) {
    double layer = 0, alpha = 0;
    CGRect bounds;
    CFDictionaryRef boundsDict = CFDictionaryGetValue(info, kCGWindowBounds);
    return dict_double(info, kCGWindowLayer, &layer) && layer < kCGMainMenuWindowLevel &&
           dict_double(info, kCGWindowAlpha, &alpha) && alpha > 0 &&
           boundsDict && CGRectMakeWithDictionaryRepresentation(boundsDict, &bounds) &&
           bounds.size.width >= 50 && bounds.size.height >= 50;
}

static CFArrayRef copy_spaces_for_windows(CGSConnectionID connection, const void **ids, CFIndex count) {
    CFArrayRef idArray = CFArrayCreate(NULL, ids, count, &kCFTypeArrayCallBacks);
    if (!idArray) {
        return NULL;
    }
    CFArrayRef spaces = CGSCopySpacesForWindows(connection, kCGSAllSpacesMask, idArray);
    CFRelease(idArray);
    return spaces;
}

// Returns an on-screen window whose home is `target` but that isn't listed on
// `current` (so it shows on every space), or 0.
static CGWindowID floating_window_with_home(CGSSpaceID target, CGSSpaceID current) {
    if (&CGSCopySpacesForWindows == NULL || target == 0) {
        return 0;
    }
    CFArrayRef windows = CGWindowListCopyWindowInfo(
        kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID);
    if (!windows) {
        return 0;
    }
    CFIndex windowCount = CFArrayGetCount(windows);
    const void **ids = calloc((size_t)(windowCount > 0 ? windowCount : 1), sizeof(void *));
    CFIndex idCount = 0;
    for (CFIndex i = 0; ids && i < windowCount; i++) {
        CFDictionaryRef info = CFArrayGetValueAtIndex(windows, i);
        CFNumberRef idNumber = CFDictionaryGetValue(info, kCGWindowNumber);
        if (idNumber && is_floating_window_candidate(info)) {
            ids[idCount++] = idNumber;
        }
    }

    CGSConnectionID connection = CGSMainConnectionID();
    CGWindowID found = 0;
    // One call for all candidates; per-window lookups only if one of them lives on the target
    CFArrayRef allSpaces = idCount > 0 ? copy_spaces_for_windows(connection, ids, idCount) : NULL;
    bool targetHasCandidate = allSpaces && window_spaces_contain(allSpaces, target);
    if (allSpaces) {
        CFRelease(allSpaces);
    }
    for (CFIndex i = 0; targetHasCandidate && i < idCount && found == 0; i++) {
        CFArrayRef spaces = copy_spaces_for_windows(connection, &ids[i], 1);
        if (!spaces) {
            continue;
        }
        if (window_spaces_contain(spaces, target) && !window_spaces_contain(spaces, current)) {
            CFNumberGetValue(ids[i], kCFNumberSInt32Type, &found);
        }
        CFRelease(spaces);
    }
    free(ids);
    CFRelease(windows);
    return found;
}

// Cached natural scrolling preference; -1 means re-read it
static int naturalScrolling = -1;

void ssc_natural_scrolling_changed(void) {
    CFPreferencesAppSynchronize(kCFPreferencesAnyApplication);
    naturalScrolling = -1;
}

// On macOS 27 right is negative, and the Dock reads the posted sign through the
// natural scrolling preference, so it flips again with natural scrolling off.
// See docs/research/spaces.md "Swipe direction follows the natural scrolling setting".
static double swipe_sign(SSCDirection direction) {
    if (naturalScrolling < 0) {
        Boolean valid = false;
        Boolean natural = CFPreferencesGetAppBooleanValue(CFSTR("com.apple.swipescrolldirection"),
                                                          kCFPreferencesAnyApplication, &valid);
        naturalScrolling = (!valid || natural) ? 1 : 0;
    }
    const double sign = (direction == SSCDirectionRight) ? -1.0 : 1.0;
    return naturalScrolling ? sign : -sign;
}

static CGEventRef create_dock_swipe_event(CGSGesturePhase phase) {
    CGEventRef event = CGEventCreate(NULL);
    if (!event) {
        return NULL;
    }
    CGEventSetIntegerValueField(event, kCGSEventTypeField, kCGSEventDockControl);
    CGEventSetIntegerValueField(event, kCGEventGestureHIDType, kIOHIDEventTypeDockSwipe);
    CGEventSetIntegerValueField(event, kCGEventGesturePhase, phase);
    CGEventSetIntegerValueField(event, kCGEventGestureSwipeMotion, kCGGestureMotionHorizontal);
    return event;
}

static bool post_dock_swipe(CGSGesturePhase phase, SSCDirection direction, double progress, double velocity) {
    const double sign = swipe_sign(direction);

    CGEventRef event = create_dock_swipe_event(phase);
    if (!event) {
        return false;
    }
    CGEventSetDoubleValueField(event, kCGEventGestureSwipeProgress, sign * progress);
    // Fields a real trackpad swipe carries (from FasterSwiper's traces).
    CGEventSetIntegerValueField(event, kCGEventGesturePhaseAlias, phase);
    CGEventSetDoubleValueField(event, kCGEventGestureZoomDeltaY, 3.0);
    CGEventSetDoubleValueField(event, kCGEventGestureSwipeMachTimestamp, (double)mach_absolute_time());
    CGEventSetDoubleValueField(event, kCGEventGestureSwipePositionX, 0.1);
    // Set before augmenting, which rebuilds the event from its serialized fields
    CGEventSetIntegerValueField(event, kCGEventSourceUserData, syntheticEventTag);
    // Match FasterSwiper: only the Ended event carries velocity.
    if (phase == kCGSGesturePhaseEnded) {
        CGEventSetDoubleValueField(event, kCGEventGestureSwipeVelocityX, sign * velocity);
    }

    CGEventRef augmented = ssc_create_augmented_dock_swipe_event(event);
    CFRelease(event);
    if (!augmented) {
        return false;
    }

    // The Dock ignores a DockControl event without a companion gesture event.
    // See docs/research/spaces.md "An instant switch is a faked trackpad swipe sent to the Dock".
    CGEventRef companion = CGEventCreate(NULL);
    if (!companion) {
        CFRelease(augmented);
        return false;
    }
    CGEventSetIntegerValueField(companion, kCGSEventTypeField, kCGSEventGesture);
    CGEventSetIntegerValueField(companion, kCGEventSourceUserData, syntheticEventTag);
    CGEventPost(kCGSessionEventTap, augmented);
    CGEventPost(kCGSessionEventTap, companion);
    CFRelease(augmented);
    CFRelease(companion);
    return true;
}

// Began always carries minimal progress so no intermediate frame is drawn;
// `progress` applies to Changed and Ended. All phases go out back to back: a
// delay before Ended makes FaceTime's call window flicker.
// See docs/research/spaces.md "A window that shows on every Space can break the instant switch".
static bool perform_switch_gesture(SSCDirection direction, double progress, double velocity) {
    // All three phases are needed; with only two, Mission Control doesn't work.
    return post_dock_swipe(kCGSGesturePhaseBegan,   direction, kMinimalSwipeProgress, velocity)
        && post_dock_swipe(kCGSGesturePhaseChanged, direction, progress, velocity)
        && post_dock_swipe(kCGSGesturePhaseEnded,   direction, progress, velocity);
}

static bool is_at_edge(const SSCSpaceInfo *info, SSCDirection direction) {
    return direction == SSCDirectionLeft ? info->currentIndex == 0 : info->currentIndex + 1 >= info->spaceCount;
}

static bool decline(SSCDeclineReason reason) {
    if (switchDeclinedCallback) {
        switchDeclinedCallback(reason);
    }
    return false;
}

bool ssc_switch(SSCDirection direction) {
    const char *name = direction == SSCDirectionLeft ? "left" : "right";

    if (pendingSwitchTime != 0) {
        CFTimeInterval waited = CFAbsoluteTimeGetCurrent() - pendingSwitchTime;
        if (waited < kPendingSwitchTimeout) {
            os_log_debug(swipeLog, "switch %{public}s: busy, previous switch unconfirmed for %.0fms",
                         name, waited * 1000.0);
            return decline(SSCDeclineReasonBusy);
        }
        os_log_debug(swipeLog, "switch %{public}s: previous switch was dropped", name);
        pendingSwitchTime = 0;
    }

    if (switchDisplay) {
        CFRelease(switchDisplay);
    }
    switchDisplay = copy_cursor_display_uuid();

    SSCSpaceInfo info;
    if (!load_space_info(switchDisplay, &info)) {
        os_log_error(swipeLog, "switch %{public}s: no space info", name);
        return decline(SSCDeclineReasonFailed);
    }
    if (is_at_edge(&info, direction)) {
        os_log_debug(swipeLog, "switch %{public}s: at edge (cgs=%u count=%u)", name, info.currentIndex, info.spaceCount);
        return decline(SSCDeclineReasonAtEdge);
    }

    unsigned int target = direction == SSCDirectionLeft ? info.currentIndex - 1 : info.currentIndex + 1;
    CGSSpaceID targetSpace = direction == SSCDirectionLeft ? info.leftSpace : info.rightSpace;
    CGWindowID floatingWindow = floating_window_with_home(targetSpace, info.currentSpace);
    double progress = floatingWindow ? kFloatingWindowProgress : kMinimalSwipeProgress;
    os_log_debug(swipeLog, "switch %{public}s: cgs=%u target=%u count=%u velocity=%.0f progress=%f floatingWindow=%u",
                 name, info.currentIndex, target, info.spaceCount, kFlingVelocity, progress, floatingWindow);
    if (switchWillPostCallback) {
        switchWillPostCallback(target);
    }
    if (!perform_switch_gesture(direction, progress, kFlingVelocity)) {
        os_log_error(swipeLog, "switch %{public}s: posting the swipe failed", name);
        return decline(SSCDeclineReasonFailed);
    }
    pendingSwitchTime = CFAbsoluteTimeGetCurrent();
    return true;
}

static void reset_swipe_state(void) {
    swipeTracking = false;
    swipeFired = false;
}

static bool is_gesture_event(CGSEventType eventType) {
    return eventType == kCGSEventDockControl || eventType == kCGSEventGesture;
}

// A physical swipe's sign ignores natural scrolling; only the posted swipe is flipped (see swipe_sign)
static void fire_once(double value) {
    if (swipeFired || value == 0.0) {
        return;
    }
    swipeFired = true;
    ssc_switch(value > 0.0 ? SSCDirectionRight : SSCDirectionLeft);
}

static CGEventRef handle_dock_swipe(CGEventRef event) {
    uint32_t hidType = (uint32_t)CGEventGetIntegerValueField(event, kCGEventGestureHIDType);
    uint16_t motion = (uint16_t)CGEventGetIntegerValueField(event, kCGEventGestureSwipeMotion);
    if (hidType != kIOHIDEventTypeDockSwipe || motion != kCGGestureMotionHorizontal) {
        return event;
    }
    lastSwipeEventTime = CFAbsoluteTimeGetCurrent();

    switch ((CGSGesturePhase)CGEventGetIntegerValueField(event, kCGEventGesturePhase)) {
    case kCGSGesturePhaseBegan:
        if (overlayDetectionEnabled && exposeQuery && exposeQuery()) {
            os_log_debug(swipeLog, "began: App Expose detected, passing swipe through");
            // A stuck state from a missed ended event would otherwise swallow this swipe
            reset_swipe_state();
            return event;
        }
        swipeTracking = true;
        swipeFired = false;
        return NULL;

    case kCGSGesturePhaseChanged:
        if (!swipeTracking) {
            return event;
        }
        fire_once(CGEventGetDoubleValueField(event, kCGEventGestureSwipeProgress));
        return NULL;

    case kCGSGesturePhaseEnded:
        if (!swipeTracking) {
            return event;
        }
        fire_once(CGEventGetDoubleValueField(event, kCGEventGestureSwipeVelocityX));
        reset_swipe_state();
        // On macOS 27 the Dock needs the real ended event to close its gesture
        // state; zero the motion so it doesn't switch a second time.
        // See docs/research/spaces.md "A swallowed swipe still needs its ended event to reach the Dock".
        CGEventSetDoubleValueField(event, kCGEventGestureSwipeProgress, 0.0);
        CGEventSetDoubleValueField(event, kCGEventGestureSwipeVelocityX, 0.0);
        CGEventSetDoubleValueField(event, kCGEventGestureSwipeVelocityY, 0.0);
        return event;

    case kCGSGesturePhaseCancelled:
        if (!swipeTracking) {
            return event;
        }
        reset_swipe_state();
        return NULL;

    default:
        return swipeTracking ? NULL : event;
    }
}

CGEventRef ssc_handle_event(CGEventType type, CGEventRef event) {
    if (type == kCGEventTapDisabledByTimeout || type == kCGEventTapDisabledByUserInput) {
        // Keep a swipe that's still going, so the rest of it (including the real ended
        // event, which would switch again) stays neutralized. If its ended event slipped
        // past while disabled, the next Began resets the state and the stale check
        // below frees companion events.
        if (CFAbsoluteTimeGetCurrent() - lastSwipeEventTime > kStaleSwipeTimeout) {
            reset_swipe_state();
        }
        return event;
    }

    if (CGEventGetIntegerValueField(event, kCGEventSourceUserData) == syntheticEventTag) {
        return event;
    }

    CGSEventType eventType = (CGSEventType)CGEventGetIntegerValueField(event, kCGSEventTypeField);
    if (!swipeOverrideEnabled || !is_gesture_event(eventType)) {
        return event;
    }

    // Real trackpad gestures come from the HID system (sourcePid 0)
    pid_t sourcePid = (pid_t)CGEventGetIntegerValueField(event, kCGEventSourceUnixProcessID);
    if (sourcePid != 0) {
        return event;
    }

    if (eventType == kCGSEventDockControl) {
        return handle_dock_swipe(event);
    }

    // Keep tracking so a late ended event is still neutralized; the next Began resets it
    bool stale = CFAbsoluteTimeGetCurrent() - lastSwipeEventTime > kStaleSwipeTimeout;
    return swipeTracking && !stale ? NULL : event;
}

void ssc_start(int64_t eventTag, const char *logSubsystem) {
    syntheticEventTag = eventTag;
    if (!swipeLog) {
        swipeLog = os_log_create(logSubsystem, "swipe");
    }
    naturalScrolling = -1;
}

void ssc_set_swipe_override(bool enabled) {
    swipeOverrideEnabled = enabled;
    if (!enabled) {
        reset_swipe_state();
    }
}

void ssc_set_overlay_detection_enabled(bool enabled) {
    overlayDetectionEnabled = enabled;
}

void ssc_space_did_change(void) {
    // A switch the Dock dropped leaves its time behind. The change that comes after it is the user's own.
    bool confirmsSwitch = pendingSwitchTime != 0 && CFAbsoluteTimeGetCurrent() - pendingSwitchTime < kPendingSwitchTimeout;
    pendingSwitchTime = 0;
    if (!confirmsSwitch) {
        os_log_debug(swipeLog, "space changed: external");
        return;
    }

    SSCSpaceInfo info;
    bool loaded = load_space_info(switchDisplay, &info);
    os_log_debug(swipeLog, "space changed: cgs=%d confirms switch", loaded ? (int)info.currentIndex : -1);
    if (loaded && switchCallback) {
        switchCallback(info.currentIndex, switchDisplay);
    }
}

void ssc_set_switch_callback(SSCSwitchCallback callback) {
    switchCallback = callback;
}

void ssc_set_expose_query(SSCExposeQuery query) {
    exposeQuery = query;
}

void ssc_set_switch_will_post_callback(SSCSwitchWillPostCallback callback) {
    switchWillPostCallback = callback;
}

void ssc_set_switch_declined_callback(SSCSwitchDeclinedCallback callback) {
    switchDeclinedCallback = callback;
}
