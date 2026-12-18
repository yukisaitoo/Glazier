// Every private macOS symbol Glazier calls is declared in this module and nowhere else.
// What each one does and how it was checked: docs/research/private-api-inventory.md.

#ifndef GLAZIER_PRIVATE_API_H
#define GLAZIER_PRIVATE_API_H

#include <CoreFoundation/CoreFoundation.h>

typedef int CGSConnectionID;

/// This process's connection to the window server.
extern CGSConnectionID CGSMainConnectionID(void);

/// One dictionary per display, each listing that display's Spaces and its current Space.
extern CFArrayRef CGSCopyManagedDisplaySpaces(CGSConnectionID connection) CF_RETURNS_RETAINED;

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
