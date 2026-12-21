#include "PrivateAPI.h"

#include <dispatch/dispatch.h>
#include <dlfcn.h>
#include <mach/mach.h>
#include <stdbool.h>

bool SpaceCallsAreAvailable(void) {
    return &CGSMainConnectionID != NULL && &CGSCopyManagedDisplaySpaces != NULL
        && &CGSGetActiveSpace != NULL && &CGSCopySpacesForWindows != NULL;
}

bool WindowQueryCallsAreAvailable(void) {
    return &SLSWindowQueryWindows != NULL && &SLSWindowQueryResultCopyWindows != NULL && &SLSWindowIteratorAdvance != NULL
        && &SLSWindowIteratorGetWindowID != NULL && &SLSWindowIteratorGetParentID != NULL && &SLSWindowIteratorGetPID != NULL
        && &SLSWindowIteratorGetLevel != NULL && &SLSWindowIteratorGetAlpha != NULL && &SLSWindowIteratorGetBounds != NULL
        && &SLSWindowIteratorGetAttributes != NULL && &SLSWindowIteratorGetTags != NULL
        && &SLSWindowIteratorGetSpaceTypeMask != NULL && &SLSWindowIteratorCopyTitle != NULL;
}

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
