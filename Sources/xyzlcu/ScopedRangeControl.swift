import AppKit
import ApplicationServices
import Foundation

/// Semantic slider movement, not mouse drag. Only the exact bounded native
/// slider, readable numeric range and writable AXValue are accepted.
private struct ScopedRangeControl {
    let target: BGTarget
    let session: LockInfo
    let identifier: String

    private func childArray(_ node: AXUIElement) throws -> [AXUIElement] {
        var count: CFIndex = 0
        let status = AXUIElementGetAttributeValueCount(node, kAXChildrenAttribute as CFString, &count)
        if status == .attributeUnsupported || status == .noValue { return [] }
        guard status == .success, count >= 0, count <= 1000 else {
            try refuseFocusScope("Cannot establish bounded range control children.")
        }
        if count == 0 { return [] }
        var raw: CFArray?
        guard AXUIElementCopyAttributeValues(node, kAXChildrenAttribute as CFString, 0, count, &raw) == .success,
              let children = raw as? [AXUIElement], children.count == count else {
            try refuseFocusScope("Cannot read exact range control children.")
        }
        return children
    }

    private func resolve() throws -> AXUIElement {
        try verifyFocusTarget(session)
        guard !identifier.isEmpty, identifier.utf8.count <= 256,
              let root = target.axWin, axWindowId(root) == session.windowId else {
            try refuseFocusScope("Range control requires exact window and AXIdentifier.")
        }
        var queue = [root], seen = Set<AXUIElement>(), matches: [AXUIElement] = []
        var head = 0
        while head < queue.count {
        try checkCommandDeadline()
            guard head < 1800, queue.count <= 3600 else { try refuseFocusScope("Range discovery budget exhausted.") }
            let node = queue[head]; head += 1
            guard sameWindow(node, target) else { try refuseFocusScope("Range tree leaves original window.") }
            if !seen.insert(node).inserted { continue }
            let role = str(node, kAXRoleAttribute) ?? ""
            if role == "AXSlider", str(node, "AXIdentifier") == identifier { matches.append(node) }
            if !CFEqual(node, root), ["AXWindow", "AXSheet", "AXMenu", "AXMenuBar", "AXApplication", "AXTable", "AXOutline", "AXWebArea"].contains(role) { continue }
            queue += try childArray(node)
        }
        guard matches.count == 1, let match = matches.first else {
            try refuseFocusScope("Missing or ambiguous native AXSlider identifier.")
        }
        var current = match, path = Set<AXUIElement>()
        for _ in 0..<48 {
            guard sameWindow(current, target), path.insert(current).inserted else { break }
            if CFEqual(current, root) { return match }
            guard !["AXWindow", "AXSheet", "AXApplication", "AXMenu", "AXMenuBar", "AXWebArea"].contains(str(current, kAXRoleAttribute) ?? ""),
                  let parent = axElement(attr(current, kAXParentAttribute)), sameWindow(parent, target),
                  try childArray(parent).contains(where: { CFEqual($0, current) }) else { break }
            current = parent
        }
        try refuseFocusScope("Unproven reciprocal slider ancestry.")
    }

    private struct State: Equatable {
        let minimum: Double
        let maximum: Double
        let value: Double
        let enabled: Bool
        let writable: Bool
    }

    private func read(_ element: AXUIElement) throws -> State {
        func number(_ key: String) throws -> Double {
            guard let n = attr(element, key) as? NSNumber,
                  CFGetTypeID(n) != CFBooleanGetTypeID(), n.doubleValue.isFinite else {
                try refuseFocusScope("Range control does not expose finite numeric \(key).")
            }
            return n.doubleValue
        }
        let lo = try number(kAXMinValueAttribute), hi = try number(kAXMaxValueAttribute), value = try number(kAXValueAttribute)
        guard lo < hi, (lo...hi).contains(value),
              let enabled = attr(element, kAXEnabledAttribute) as? NSNumber,
              CFGetTypeID(enabled) == CFBooleanGetTypeID() else {
            try refuseFocusScope("Invalid or unproven slider range/enabled state.")
        }
        return State(minimum: lo, maximum: hi, value: value, enabled: enabled.boolValue,
                     writable: axSettable(element, kAXValueAttribute))
    }

    func run(expected: Double?, desired: Double?) throws -> [String: Any] {
        let control = try resolve()
        let initial = try read(control)
        var report: [String: Any] = ["controlId": identifier, "role": "AXSlider", "minimum": initial.minimum,
            "maximum": initial.maximum, "value": initial.value, "enabled": initial.enabled, "writable": initial.writable,
            "businessVerified": false, "verified": true, "changed": false, "action": "none"]
        guard let expected, let desired else {
            guard CFEqual(try resolve(), control), try read(control) == initial else {
                try refuseFocusScope("Slider changed during inspection.")
            }
            return report
        }
        guard expected.isFinite, desired.isFinite, initial.enabled, initial.writable,
              initial.value == expected, (initial.minimum...initial.maximum).contains(desired) else {
            try refuseFocusScope("Slider value changed, is disabled/read-only, or requested value is outside its range.")
        }
        if expected == desired { return report }
        let transaction = try ScopedAXTransaction(target: target, session: session)
        guard CFEqual(try resolve(), control), try read(control) == initial else {
            try refuseFocusScope("Slider changed before dispatch.")
        }
        let activity = try transaction.check()
        let result = try deadlineAXSet(control, kAXValueAttribute as CFString, NSNumber(value: desired))
        guard result == .success else {
            try fail("Slider AXValue returned \(result.rawValue); inspect before retrying.", code: 5)
        }
        for _ in 0..<20 {
            try verifyFocusTarget(session)
            guard CFEqual(try resolve(), control) else {
                try fail("Slider identity changed after dispatch; outcome uncertain.", code: 5)
            }
            let actual = try read(control)
            if actual.value == desired, actual.minimum == initial.minimum, actual.maximum == initial.maximum {
                report["value"] = actual.value; report["changed"] = true
                report["action"] = "AXValue"; report["scopedActivity"] = activity
                return report
            }
            sleepMs(25)
        }
        try fail("Slider dispatched but exact value readback failed; do not retry blindly.", code: 5)
    }
}

func scopedRangeControl(target: BGTarget, session: LockInfo, identifier: String,
                        expected: Double?, desired: Double?) throws -> [String: Any] {
    try ScopedRangeControl(target: target, session: session, identifier: identifier).run(expected: expected, desired: desired)
}
