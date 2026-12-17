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

#endif
