import AppKit
import ApplicationServices
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// Resolve a background click selector against clickable AX nodes in the
/// target window. This path never uses the editable-field `inputTarget`.
func resolveBackgroundClickSelector(_ t: BGTarget, role: String?, title: String?, identifier: String?,
                                    ref: String?, index: Int, contains: Bool) throws -> AXUIElement {
    switch BackgroundClickSelectorPolicy.parse(role: role, title: title, identifier: identifier,
                                               ref: ref, contains: contains, index: index) {
    case .failure(let error):
        try failPolicy("click selector refused: \(error.rawValue)", code: 4, policy: error.rawValue)
    case .success(let selector):
        if let ref = selector.ref {
            let checked = try resolveCheckedCompactRef(ref, requireEnabled: false)
            guard sameWindow(checked.1, t) else {
                try failPolicy("Background click ref resolved outside the target window", code: 4,
                               policy: "FOCUS_SCOPE_REFUSED")
            }
            return checked.1
        }
        var collected: [(AXUIElement, BackgroundClickSelectorPolicy.Candidate)] = []
        let names = [kAXRoleAttribute, kAXTitleAttribute, "AXIdentifier", kAXDescriptionAttribute,
                     kAXValueAttribute, kAXEnabledAttribute] as CFArray
        let visited = try visitTargetWindow(t, limit: 6_000) { el in
            let values = try checkedAXValues(el, names: names)
            guard let role = axs(clean(values[0])) else {
                try failPolicy("Element role unavailable.", code: 5, policy: "AX_OBSERVATION_INCOMPLETE")
            }
            var candidate = BackgroundClickSelectorPolicy.Candidate(
                role: role, title: axs(clean(values[1])) ?? "", identifier: axs(clean(values[2])) ?? "",
                description: axs(clean(values[3])) ?? "", value: clean(values[4]) as? String ?? "",
                enabled: (values[5] as? Bool) ?? true)
            if BackgroundClickSelectorPolicy.matches(candidate, selector: selector) {
                candidate.actions = axActions(el)
                collected.append((el, candidate))
            }
        }
        switch BackgroundClickSelectorPolicy.select(collected.map(\.1), selector: selector) {
        case .failure(let error):
            if error == .notFound {
                try failPolicy(BackgroundClickSelectorPolicy.notFoundMessage(selector: selector, visited: visited),
                               code: 4, policy: error.rawValue)
            }
            try failPolicy("click selector refused: \(error.rawValue)", code: 4, policy: error.rawValue)
        case .success(let index):
            return collected[index].0
        }
    }
}

/// A failed child read, missing window or exhausted budget is inconclusive.
/// Bound the entire queue including not-yet-visited nodes.
@discardableResult
func visitTargetWindow(_ t: BGTarget, limit: Int, _ visit: (AXUIElement) throws -> Void) throws -> Int {
    guard let window = t.axWin else {
        try failPolicy("Cannot resolve the target AX window.", code: 5, policy: "AX_OBSERVATION_INCOMPLETE")
    }
    var queue = [window]
    var seen = Set<AXUIElement>()
    var head = 0
    var lastCheck = try taskClockMs()
    while head < queue.count {
        try checkCommandDeadline()
        let now = try taskClockMs()
        if now - lastCheck >= 50 {
            try guardTaskControl(checkPointer: false)
            lastCheck = now
        }
        let element = queue[head]
        head += 1
        guard seen.insert(element).inserted else { continue }
        guard sameWindow(element, t) else {
            try failPolicy("Cannot prove target window ownership.", code: 5, policy: "AX_OBSERVATION_INCOMPLETE")
        }
        try visit(element)
        let kids = try boundedLegacyAttribute(element, kAXChildrenAttribute, remaining: limit - queue.count,
                                              width: LegacyAXBudget.children, operation: "AX window query")
        queue.append(contentsOf: kids)
    }
    try guardTaskControl(checkPointer: false)
    try checkCommandDeadline()
    return seen.count
}
