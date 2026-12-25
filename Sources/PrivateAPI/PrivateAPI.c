#include "PrivateAPI.h"

#include <dispatch/dispatch.h>
#include <dlfcn.h>
#include <mach/mach.h>
#include <stdbool.h>

bool SpaceCallsAreAvailable(void) {
    return &CGSMainConnectionID != NULL && &CGSCopyManagedDisplaySpaces != NULL
        && &CGSGetActiveSpace != NULL && &CGSCopySpacesForWindows != NULL;
}

bool WindowTrackingCallsAreAvailable(void) {
    return &CGSManagedDisplayGetCurrentSpace != NULL && &CGSCopyWindowsWithOptionsAndTags != NULL && &CGSCopyWindowProperty != NULL
        && &SLSRegisterConnectionNotifyProc != NULL && &SLSRequestNotificationsForWindows != NULL
        && &_SLPSSetFrontProcessWithOptions != NULL && &SLSSpaceSetFrontPSN != NULL && &SLPSPostEventRecordTo != NULL
        && &_AXUIElementGetWindow != NULL && &_AXUIElementCreateWithRemoteToken != NULL
        && &SLSWindowQueryWindows != NULL && &SLSWindowQueryResultCopyWindows != NULL && &SLSWindowIteratorAdvance != NULL
        && &SLSWindowIteratorGetWindowID != NULL && &SLSWindowIteratorGetParentID != NULL && &SLSWindowIteratorGetPID != NULL
        && &SLSWindowIteratorGetLevel != NULL && &SLSWindowIteratorGetAlpha != NULL && &SLSWindowIteratorGetBounds != NULL
        && &SLSWindowIteratorGetAttributes != NULL && &SLSWindowIteratorGetTags != NULL
        && &SLSWindowIteratorGetSpaceTypeMask != NULL && &SLSWindowIteratorCopyTitle != NULL;
}

bool MenuBarDisplayCallIsAvailable(void) {
    return &CGSCopyActiveMenuBarDisplayIdentifier != NULL && &CGSMainConnectionID != NULL;
}

bool SystemShortcutCallsAreAvailable(void) {
    return &CGSSetSymbolicHotKeyEnabled != NULL && &CGSIsSymbolicHotKeyEnabled != NULL;
}

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

OSStatus ProcessSerialNumberForPID(pid_t pid, ProcessSerialNumber *psn) {
    return GetProcessForPID(pid, psn);
}

OSErr ProcessInformationForSerialNumber(const ProcessSerialNumber *psn, ProcessInfoRec *info) {
    return GetProcessInformation(psn, info);
}

#pragma clang diagnostic pop

static void *tccSymbol(const char *name) {
    static void *framework;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        framework = dlopen("/System/Library/PrivateFrameworks/TCC.framework/TCC", RTLD_LAZY);
    });
    return framework ? dlsym(framework, name) : NULL;
}

int TccCheckOwnAccess(CFStringRef service) {
    bool (*check)(CFStringRef, audit_token_t, CFDictionaryRef) = tccSymbol("TCCAccessCheckAuditToken");
    if (!check) return TccUnavailable;
    // The audit token is how the daemon identifies the process it is asked about.
    audit_token_t token;
    mach_msg_type_number_t count = TASK_AUDIT_TOKEN_COUNT;
    if (task_info(mach_task_self(), TASK_AUDIT_TOKEN, (task_info_t)&token, &count) != KERN_SUCCESS) return TccUnavailable;
    return check(service, token, NULL) ? 1 : 0;
}

int TccPreflight(CFStringRef service) {
    int (*preflight)(CFStringRef, CFDictionaryRef) = tccSymbol("TCCAccessPreflight");
    return preflight ? preflight(service, NULL) : TccUnavailable;
}

bool AxIsTrustedForEveryApp(bool asks) {
    CFStringRef *targetOption = dlsym(RTLD_DEFAULT, "kAXTrustedCheckOptionTargetBundleIdentifier");
    CFStringRef *everyApp = dlsym(RTLD_DEFAULT, "kAXTrustedCheckTargetAllApplications");
    const void *keys[2] = {kAXTrustedCheckOptionPrompt}, *values[2] = {asks ? kCFBooleanTrue : kCFBooleanFalse};
    CFIndex count = 1;
    if (targetOption && everyApp) {
        keys[count] = *targetOption;
        values[count] = *everyApp;
        count++;
    }
    CFDictionaryRef options = CFDictionaryCreate(
        NULL, keys, values, count, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    bool isTrusted = AXIsProcessTrustedWithOptions(options);
    CFRelease(options);
    return isTrusted;
}
