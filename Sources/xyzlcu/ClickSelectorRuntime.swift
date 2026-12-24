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
        guard let window = t.axWin else {
            try failPolicy("Cannot resolve the AX window for a background click selector", code: 4,
                           policy: BackgroundClickSelectorPolicy.Failure.notFound.rawValue)
        }
        var collected: [(AXUIElement, BackgroundClickSelectorPolicy.Candidate)] = []
        var queue: [AXUIElement] = [window]
        var seen = Set<AXUIElement>()
        var visited = 0
        while !queue.isEmpty && visited < 6_000 {
            try checkCommandDeadline()
            let el = queue.removeFirst()
            guard seen.insert(el).inserted else { continue }
            visited += 1
            if sameWindow(el, t) {
                let candidate = BackgroundClickSelectorPolicy.Candidate(
                    role: str(el, kAXRoleAttribute) ?? "",
                    title: str(el, kAXTitleAttribute) ?? "",
                    identifier: str(el, "AXIdentifier") ?? "",
                    description: str(el, kAXDescriptionAttribute) ?? "",
                    value: axStringValue(el) ?? "",
                    enabled: (attr(el, kAXEnabledAttribute) as? Bool) ?? true,
                    actions: axActions(el)
                )
                if BackgroundClickSelectorPolicy.matches(candidate, selector: selector) {
                    collected.append((el, candidate))
                }
            }
            let kids = (try? boundedLegacyAttribute(el, kAXChildrenAttribute, remaining: 6_000 - visited,
                                                    width: LegacyAXBudget.children, operation: "AX click selector")) ?? []
            queue.append(contentsOf: kids)
        }
        switch BackgroundClickSelectorPolicy.select(collected.map(\.1), selector: selector) {
        case .failure(let error):
            if error == .notFound {
                try fail(BackgroundClickSelectorPolicy.notFoundMessage(selector: selector, visited: visited), code: 4)
            }
            try failPolicy("click selector refused: \(error.rawValue)", code: 4, policy: error.rawValue)
        case .success(let index):
            return collected[index].0
        }
    }
}
