import AppKit
import ApplicationServices
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

func legacyAXPositiveInt(_ raw: String, maximum: Int) throws -> Int {
    guard let value = LegacyAXBudget.positiveInt(raw, maximum: maximum) else {
        try fail("AX search budget/index must be an integer in 1...\(maximum).", code: 4)
    }
    return value
}

// Read exactly the declared array count; never use an incomplete prefix
// to decide absence, ordinal selection, or a shortcut fallback.
func boundedLegacyAttribute(_ element: AXUIElement, _ attribute: String, remaining: Int,
                            width: Int, operation: String, requireCount: Bool = false) throws -> [AXUIElement] {
    try checkCommandDeadline()
    var count: CFIndex = 0
    let status = AXUIElementGetAttributeValueCount(element, attribute as CFString, &count)
    if !requireCount && (status == .attributeUnsupported || status == .noValue) { return [] }
    guard status == .success, count >= 0 else {
        try fail("\(operation) array count unavailable; search incomplete.", code: 5)
    }
    guard count <= width, count <= remaining else {
        try fail("\(operation) search budget exhausted; search incomplete.", code: 5)
    }
    guard count > 0 else { return [] }
    try checkCommandDeadline()
    var raw: CFArray?
    guard AXUIElementCopyAttributeValues(element, attribute as CFString, 0, count, &raw) == .success,
          let nodes = raw as? [AXUIElement], nodes.count == count else {
        try fail("\(operation) array slice unavailable; search incomplete.", code: 5)
    }
    return nodes
}

func boundedLegacyWindows(_ root: AXUIElement, selected: AXUIElement?, remaining: Int) throws -> [AXUIElement] {
    if let selected { return [selected] }
    var windows = try boundedLegacyAttribute(root, kAXWindowsAttribute, remaining: remaining,
                                              width: LegacyAXBudget.children, operation: "AX find windows")
    if let focused = try boundedLegacyOptionalElement(root, kAXFocusedWindowAttribute, operation: "AX find windows") {
        windows.removeAll { CFEqual($0, focused) }
        windows.insert(focused, at: 0)
    }
    return windows
}

func legacyAXMenuMetadata(_ element: AXUIElement, pid: pid_t) throws -> (role: String, title: String) {
    var actual: pid_t = 0
    guard AXUIElementGetPid(element, &actual) == .success, actual == pid else {
        try fail("AX menu element belongs to an unproven process.", code: 5)
    }
    var raw: CFArray?
    let names = [kAXRoleAttribute, kAXTitleAttribute] as CFArray
    guard AXUIElementCopyMultipleAttributeValues(element, names, AXCopyMultipleAttributeOptions(rawValue: 0), &raw) == .success,
          let values = raw as? [AnyObject], values.count == 2, legacyAXReadComplete(values), let role = axs(clean(values[0])) else {
        try fail("AX menu metadata unavailable; search incomplete.", code: 5)
    }
    return (role, axs(clean(values[1])) ?? "")
}


/// AXCopyMultipleAttributeValues can succeed while individual attributes
/// contain AXError placeholders. Unsupported/absent attributes are legitimate;
/// transport failures and invalid objects are not evidence of absence.
func legacyAXReadComplete(_ values: [AnyObject]) -> Bool {
    for value in values where CFGetTypeID(value) == AXValueGetTypeID() {
        let axValue = value as! AXValue
        guard AXValueGetType(axValue) == .axError else { continue }
        var error: AXError = .success
        guard AXValueGetValue(axValue, .axError, &error),
              error == .attributeUnsupported || error == .noValue || error == .notImplemented else { return false }
    }
    return true
}

func boundedLegacyOptionalElement(_ element: AXUIElement, _ attribute: String,
                                  operation: String) throws -> AXUIElement? {
    var raw: CFTypeRef?
    let status = AXUIElementCopyAttributeValue(element, attribute as CFString, &raw)
    if status == .attributeUnsupported || status == .noValue || status == .notImplemented { return nil }
    guard status == .success, let raw, CFGetTypeID(raw) == AXUIElementGetTypeID() else {
        try fail("\(operation) attribute unavailable; search incomplete.", code: 5)
    }
    let elementValue = raw as! AXUIElement
    return elementValue
}
