#include "PrivateAPI.h"

#include <dispatch/dispatch.h>
#include <dlfcn.h>
#include <mach/mach.h>
#include <objc/message.h>
#include <objc/runtime.h>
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

// SkyLight's window management operations are Objective-C objects: each is made from plain values and run with
// -performWithWMBridgeDelegate. A class or method that is missing, or whose argument types differ from the ones
// below, leaves the whole direct switch off.
typedef struct {
    const char *className;
    const char *initSelector;
    const char *initSignature;
    Class cls;
} BridgedOperation;

static BridgedOperation showSpaces = {"SLSBridgedShowSpacesOperation", "initWithSpaces:", "@@:@", Nil};
static BridgedOperation hideSpaces = {"SLSBridgedHideSpacesOperation", "initWithSpaces:", "@@:@", Nil};
static BridgedOperation setCurrentSpace = {
    "SLSBridgedManagedDisplaySetCurrentSpaceOperation", "initWithDisplayIdentifier:spaceID:", "@@:@Q", Nil};

static const char *performSelector = "performWithWMBridgeDelegate";

// libobjc exports these two. C code has no @autoreleasepool.
extern void *objc_autoreleasePoolPush(void);
extern void objc_autoreleasePoolPop(void *pool);

// A method's type encoding carries stack offsets between the types ("@24@0:8@16"). They are skipped.
static bool encodingMatches(const char *encoding, const char *expected) {
    size_t matched = 0;
    for (const char *c = encoding; c && *c; c++) {
        if (*c >= '0' && *c <= '9') continue;
        if (expected[matched] != *c) return false;
        matched++;
    }
    return encoding && expected[matched] == '\0';
}

static bool methodMatches(Class cls, const char *selector, const char *signature) {
    Method method = class_getInstanceMethod(cls, sel_registerName(selector));
    return method && encodingMatches(method_getTypeEncoding(method), signature);
}

static bool resolve(BridgedOperation *operation) {
    Class cls = objc_getClass(operation->className);
    if (!cls || !methodMatches(cls, operation->initSelector, operation->initSignature)
        || !methodMatches(cls, performSelector, "v@:")) return false;
    operation->cls = cls;
    return true;
}

bool DirectSpaceSwitchCallsAreAvailable(void) {
    static bool available;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        available = resolve(&showSpaces) && resolve(&hideSpaces) && resolve(&setCurrentSpace);
    });
    return available;
}

// Each returns an object the caller owns, or nil. The init uses up what alloc returned.
static id operationWithSpaces(const BridgedOperation *operation, CFArrayRef spaces) {
    id allocated = ((id (*)(Class, SEL))objc_msgSend)(operation->cls, sel_registerName("alloc"));
    return ((id (*)(id, SEL, CFArrayRef))objc_msgSend)(allocated, sel_registerName(operation->initSelector), spaces);
}

static id operationWithDisplayAndSpace(const BridgedOperation *operation, CFStringRef display, CGSSpaceID space) {
    id allocated = ((id (*)(Class, SEL))objc_msgSend)(operation->cls, sel_registerName("alloc"));
    return ((id (*)(id, SEL, CFStringRef, uint64_t))objc_msgSend)(
        allocated, sel_registerName(operation->initSelector), display, space);
}

static void release(id operation) {
    if (operation) ((void (*)(id, SEL))objc_msgSend)(operation, sel_registerName("release"));
}

static void performAndRelease(id operation) {
    ((void (*)(id, SEL))objc_msgSend)(operation, sel_registerName(performSelector));
    release(operation);
}

bool MakeSpaceCurrent(CFStringRef displayIdentifier, CGSSpaceID space, CFArrayRef otherSpaces) {
    if (!DirectSpaceSwitchCallsAreAvailable() || !displayIdentifier || !otherSpaces) return false;
    void *pool = objc_autoreleasePoolPush();
    CFNumberRef target = CFNumberCreate(NULL, kCFNumberSInt64Type, &space);
    CFArrayRef shown = CFArrayCreate(NULL, (const void **)&target, 1, &kCFTypeArrayCallBacks);
    CFRelease(target);
    // All three are made before any is run, so that a failure leaves nothing half done.
    id show = operationWithSpaces(&showSpaces, shown);
    id hide = operationWithSpaces(&hideSpaces, otherSpaces);
    id setCurrent = operationWithDisplayAndSpace(&setCurrentSpace, displayIdentifier, space);
    CFRelease(shown);
    bool made = show && hide && setCurrent;
    if (made) {
        // The order matters: show the target, hide the others, then make it current.
        performAndRelease(show);
        performAndRelease(hide);
        performAndRelease(setCurrent);
    } else {
        release(show);
        release(hide);
        release(setCurrent);
    }
    objc_autoreleasePoolPop(pool);
    return made;
}
