import ApplicationServices
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// This route stays inside the existing focused value read, including its
/// publication check. No keyboard focus, selection, input or fallback.
func compareGuardedText(_ arguments: [String]) throws -> [String: Any] {
    guard let request = GuardedTextRequest(arguments: arguments) else {
        try failPolicy("Use value --ref REF --equals -- TEXT with one guarded ref and one literal.",
                       code: 4, policy: "GUARDED_COMPARISON_ARGUMENT")
    }
    guard daemonMode, let focus = commandFocusLock else {
        try failPolicy("Value verification requires the original focused executor.",
                       code: 4, policy: "REF_FOCUS_REQUIRED")
    }
    let ref = request.ref.token
    let (_, element, _) = try resolveCheckedCompactRef(ref, requireEnabled: false)
    let target = try bgTarget()
    func validateField() throws {
        try checkCommandDeadline()
        let (_, current, _) = try resolveCheckedCompactRef(ref, requireEnabled: false)
        guard CFEqual(current, element), sameWindow(element, target),
              let node = observationNode(element, includeValue: false),
              textRoles.contains(node.role), node.sub != "AXSecureTextField" else {
            try failPolicy("Only the original non-secure text field can be verified.",
                           code: 4, policy: "GUARDED_FIELD_REQUIRED")
        }
        try verifyFocusTarget(focus)
    }
    do {
        let outcome = try GuardedTextComparison.compare(expected: request.expected) { index in
            if index > 0 { try deadlineSleep("25") }
            try validateField()
            var raw: CFTypeRef?
            let status = AXUIElementCopyAttributeValue(element, kAXValueAttribute as CFString, &raw)
            try validateField()
            guard status == .success, let raw, CFGetTypeID(raw) == CFStringGetTypeID() else {
                try failPolicy("Exact AXValue read unavailable (AXError \(status.rawValue)).",
                               code: 5, policy: "TEXT_READ_UNAVAILABLE")
            }
            return raw as? String
        }
        try verifyFocusTarget(focus)
        var receipt = outcome.object
        receipt["pid"] = Int(focus.pid)
        receipt["windowId"] = Int(focus.windowId)
        return receipt
    } catch GuardedTextComparison.Failure.invalidExpected {
        try failPolicy("The expected value is invalid.", code: 4, policy: "GUARDED_COMPARISON_ARGUMENT")
    } catch GuardedTextComparison.Failure.valueUnavailable {
        try failPolicy("The field value is unavailable or outside the comparison budget.",
                       code: 5, policy: "TEXT_READ_UNAVAILABLE")
    }
}

/// Batch step labels previously included all arguments. Never echo text
/// supplied for a comparison or a guarded replacement in a step heading.
func privateAXStepLabel(_ argv: [String]) -> String? {
    let options = argv.prefix { $0 != "--" }
    if options.contains("--equals") { return "value --equals" }
    if let verb = commandVerb(argv), ["act", "set-text", "settext"].contains(verb),
       options.contains(where: { $0.contains("@") }) { return verb + " [guarded]" }
    // In required mode an unavailable executor can refuse any payload.
    // A failed batch heading must not copy it into the response.
    if ProcessInfo.processInfo.environment["XYZLCU_DAEMON"] == "1" { return "[shared]" }
    return nil
}
