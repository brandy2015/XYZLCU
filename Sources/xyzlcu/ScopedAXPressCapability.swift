import ApplicationServices
import Foundation
#if canImport(IdentityProof)
import IdentityProof
#endif

/// No mutation, focus change or synthetic input. Preserve the provider's
/// actual status rather than the legacy empty-array convenience result.
func checkedScopedPressCapability(_ element: AXUIElement, target: BGTarget,
                                  session: LockInfo) throws -> AXPressCapability {
    try verifyFocusTarget(session)
    guard sameWindow(element, target) else {
        try refuseFocusScope("Press capability target is outside the selected window.")
    }
    var names: CFArray?
    let actionStatus = AXUIElementCopyActionNames(element, &names)
    try checkCommandDeadline()
    var raw: CFTypeRef?
    let enabledStatus = AXUIElementCopyAttributeValue(element, kAXEnabledAttribute as CFString, &raw)
    let enabled: Bool?
    if enabledStatus == .success, let raw, CFGetTypeID(raw) == CFBooleanGetTypeID() {
        enabled = (raw as? NSNumber)?.boolValue
    } else {
        enabled = nil
    }
    let sample = AXPressCapability(actionStatus: actionStatus, actions: names as? [String],
                                   enabledStatus: enabledStatus, enabled: enabled)
    guard sameWindow(element, target) else {
        try refuseFocusScope("Press capability target changed during inspection.")
    }
    try verifyFocusTarget(session)
    return sample
}

func pressCapabilityFields(_ sample: AXPressCapability) -> [String: Any] {
    [
        "actionState": sample.actionState.rawValue,
        "enabledState": sample.enabledState.rawValue,
        "actionStatus": sample.actionStatus,
        "enabledStatus": sample.enabledStatus,
        "advertisedActions": sample.actions as Any? ?? NSNull(),
        "canAttemptPress": sample.canAttemptPress,
        "pointInTime": true
    ]
}

func requireScopedPressCapability(_ element: AXUIElement, target: BGTarget,
                                  session: LockInfo) throws {
    let sample = try checkedScopedPressCapability(element, target: target, session: session)
    guard sample.canAttemptPress else {
        throw XErr(msg: "No enabled AXPress action is exposed.",
                   code: 6,
                   hint: "AXPress capability: action=\(sample.actionState.rawValue) (AXError \(sample.actionStatus)); enabled=\(sample.enabledState.rawValue) (AXError \(sample.enabledStatus)). No press sent. Capability failure does not authorize another input route.",
                   policyCode: "FOCUS_SCOPE_REFUSED")
    }
}
