#ifndef XYZLCU_PROBE_PERMISSION_REQUEST_BRIDGE_H
#define XYZLCU_PROBE_PERMISSION_REQUEST_BRIDGE_H

#include <ApplicationServices/ApplicationServices.h>

// The SDK exposes kAXTrustedCheckOptionPrompt as a C global. Keep that
// access in C rather than relaxing Swift 6 concurrency checking.
// Called only by the guide's explicit user-action handler.
static inline void XYZLCUProbeRequestAccessibility(void) {
    const void *keys[] = { kAXTrustedCheckOptionPrompt };
    const void *values[] = { kCFBooleanTrue };
    CFDictionaryRef options = CFDictionaryCreate(
        kCFAllocatorDefault, keys, values, 1,
        &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    if (options == NULL) {
        return;
    }
    (void)AXIsProcessTrustedWithOptions(options);
    CFRelease(options);
}

#endif
