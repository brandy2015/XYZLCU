#ifndef XYZLCU_AGENT_PERMISSION_REQUEST_BRIDGE_H
#define XYZLCU_AGENT_PERMISSION_REQUEST_BRIDGE_H

#include <ApplicationServices/ApplicationServices.h>

static inline void XYZLCUAgentRequestAccessibility(void) {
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
