import AppKit
import ApplicationServices
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// Explicit alternate AX route. Never reached automatically after an AXValue
/// write. Only the provider's own range and text setters are used, with no
/// focus, activation, shared clipboard, synthesized events or other fallback.
func namedAXSelectionReplace(_ element: AXUIElement, text: String,
                             target: BGTarget, session: LockInfo) throws -> [String: Any] {
    try verifyFocusTarget(session)
    let transaction = try ScopedAXTransaction(target: target, session: session)
    let role = str(element, kAXRoleAttribute) ?? ""
    let subrole = str(element, kAXSubroleAttribute) ?? ""
    guard sameWindow(element, target), textRoles.contains(role),
          subrole != "AXSecureTextField",
          (attr(element, kAXEnabledAttribute) as? NSNumber)?.boolValue == true,
          let original = axStringValue(element) else {
        try refuseFocusScope("Expected a readable, enabled non-secure text control.")
    }
    func check(_ value: String) throws {
        try verifyFocusTarget(session)
        guard sameWindow(element, target),
              (attr(element, kAXEnabledAttribute) as? NSNumber)?.boolValue == true,
              AXTextReadback.exact(axStringValue(element), value) else {
            try refuseFocusScope("Text control identity, enabled state or contents changed.")
        }
        _ = try transaction.check()
    }
    try check(original)
    if AXTextReadback.exact(original, text) {
        return ["method": "ax-selected-text", "route": "ax-selection-replace", "verified": true,
                "changed": false, "length": text.count]
    }
    guard axSettable(element, kAXSelectedTextRangeAttribute),
          axSettable(element, kAXSelectedTextAttribute) else {
        try refuseFocusScope("Provider does not expose writable selection range and selected text.")
    }
    var fullRange = CFRange(location: 0, length: original.utf16.count)
    guard let selection = AXValueCreate(.cfRange, &fullRange) else {
        try fail("Could not encode selection.", code: 4)
    }
    let status = try deadlineAXSet(element, kAXSelectedTextRangeAttribute as CFString, selection)
    guard status == .success else {
        try fail("Selection write returned \(status.rawValue); inspect before retrying.", code: 5)
    }
    var selectionVerified = false
    for _ in 0..<20 {
        try check(original)
        if axSelectionRange(element).map({ $0.location == 0 && $0.length == fullRange.length }) == true,
           AXTextReadback.exact(attr(element, kAXSelectedTextAttribute) as? String, original) {
            selectionVerified = true
            break
        }
        sleepMs(25)
    }
    guard selectionVerified else {
        try fail("Full selection readback failed. No text replacement sent.", code: 5)
    }
    try check(original)
    guard axSelectionRange(element).map({ $0.location == 0 && $0.length == fullRange.length }) == true,
          AXTextReadback.exact(attr(element, kAXSelectedTextAttribute) as? String, original),
          axSettable(element, kAXSelectedTextAttribute) else {
        try refuseFocusScope("Selection changed before text replacement.")
    }
    let result = try deadlineAXSet(element, kAXSelectedTextAttribute as CFString, text as CFString)
    guard result == .success else {
        try fail("SelectedText write returned \(result.rawValue); inspect before retrying.", code: 5)
    }
    var readback = AXTextReadback(expected: text)
    for _ in 0..<40 {
        try verifyFocusTarget(session)
        guard sameWindow(element, target),
              (attr(element, kAXEnabledAttribute) as? NSNumber)?.boolValue == true else {
            try refuseFocusScope("Target changed after dispatch; outcome uncertain.")
        }
        let actual = axStringValue(element)
        guard sameWindow(element, target) else {
            try refuseFocusScope("Target changed during readback; outcome uncertain.")
        }
        try verifyFocusTarget(session)
        switch readback.observe(actual) {
        case .pending:
            sleepMs(25)
        case .unstable, .unavailable:
            try fail("SelectedText readback became unstable or unavailable; outcome uncertain; no fallback sent.", code: 5)
        case .verified:
            _ = try transaction.check()
            return ["method": "ax-selected-text", "route": "ax-selection-replace", "verified": true,
                    "changed": true, "length": text.count]
        }
    }
    try fail("SelectedText dispatched without stable exact value readback; no fallback sent.", code: 5)
}
