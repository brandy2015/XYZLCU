import AppKit
import ApplicationServices
import Foundation

/// Choose a button in an already-open, explicitly labelled group inside one
/// document AXWebArea. No browser scripting, native popup fallback, or HID.
/// The caller supplies the exact old/new title of the separate state button.
private struct ScopedWebChoice {
    let target: BGTarget
    let session: LockInfo

    func role(_ e: AXUIElement) -> String { str(e, kAXRoleAttribute) ?? "" }
    func hasName(_ e: AXUIElement, _ name: String) -> Bool {
        [str(e, kAXTitleAttribute), str(e, kAXDescriptionAttribute)].compactMap { $0 }.contains(name)
    }

    func descendants(_ root: AXUIElement, stopAtWebArea: Bool = false) throws -> [AXUIElement] {
        var nodes = [root], seen = Set<AXUIElement>(), result: [AXUIElement] = []
        var head = 0
        while head < nodes.count {
            guard head < 1500, nodes.count <= 3000 else { try refuseFocusScope("Web choice traversal budget exhausted.") }
            let node = nodes[head]; head += 1
            guard sameWindow(node, target) else {
                try refuseFocusScope("Unproven web choice node.")
            }
            if !seen.insert(node).inserted { continue }
            let kind = role(node)
            result.append(node)
            if !CFEqual(node, root), (["AXWindow", "AXSheet", "AXMenu", "AXMenuBar", "AXApplication"].contains(kind) ||
                (stopAtWebArea && kind == "AXWebArea")) { continue }
            var count: CFIndex = 0
            let status = AXUIElementGetAttributeValueCount(node, kAXChildrenAttribute as CFString, &count)
            if status == .attributeUnsupported || status == .noValue { continue }
            guard status == .success, count >= 0, count <= 1000 else { try refuseFocusScope("Cannot establish bounded web children.") }
            if count == 0 { continue }
            var raw: CFArray?
            guard AXUIElementCopyAttributeValues(node, kAXChildrenAttribute as CFString, 0, count, &raw) == .success,
                  let children = raw as? [AXUIElement], children.count == count else {
                try refuseFocusScope("Cannot read exact web child array.")
            }
            for child in children {
                guard sameWindow(child, target) else {
                    try refuseFocusScope("Web children refer outside the original window.")
                }
            }
            nodes.append(contentsOf: children)
        }
        return result
    }

    /// WebKit can flatten non-actionable wrapper nodes. Discovery still
    /// visits only same-window children; actionable nodes additionally
    /// require a reciprocal, bounded AXParent path to their exact scope.
    func provesAncestry(_ element: AXUIElement, to root: AXUIElement) -> Bool {
        var current = element
        var seen = Set<AXUIElement>()
        for _ in 0..<48 {
            guard sameWindow(current, target), seen.insert(current).inserted else { return false }
            if CFEqual(current, root) { return true }
            if ["AXWindow", "AXSheet", "AXApplication", "AXMenu", "AXMenuBar"].contains(role(current)) { return false }
            guard let parent = axElement(attr(current, kAXParentAttribute)), sameWindow(parent, target) else { return false }
            var count: CFIndex = 0
            guard AXUIElementGetAttributeValueCount(parent, kAXChildrenAttribute as CFString, &count) == .success,
                  count > 0, count <= 1000 else { return false }
            var raw: CFArray?
            guard AXUIElementCopyAttributeValues(parent, kAXChildrenAttribute as CFString, 0, count, &raw) == .success,
                  let siblings = raw as? [AXUIElement], siblings.count == count,
                  siblings.contains(where: { CFEqual($0, current) }) else { return false }
            current = parent
        }
        return false
    }

    func document() throws -> AXUIElement {
        try verifyFocusTarget(session)
        guard let window = target.axWin, axWindowId(window) == session.windowId else { try refuseFocusScope("Missing original document.") }
        let areas = try descendants(window, stopAtWebArea: true).filter { role($0) == "AXWebArea" }
        guard areas.count == 1, let area = areas.first, provesAncestry(area, to: window) else { try refuseFocusScope("Web choice requires one unique webpage area.") }
        return area
    }

    func unique(_ candidates: [AXUIElement], _ name: String) throws -> AXUIElement {
        guard candidates.count == 1, let candidate = candidates.first else { try refuseFocusScope("Missing or ambiguous exact \(name).") }
        return candidate
    }

    func selection(in area: AXUIElement, groupName: String, itemName: String,
                   before: String, after: String) throws -> (AXUIElement, AXUIElement, AXUIElement) {
        let tree = try descendants(area)
        guard tree.filter({ role($0) == "AXWebArea" }).count == 1 else { try refuseFocusScope("Nested web areas are unsupported.") }
        let group = try unique(tree.filter { role($0) == "AXGroup" && hasName($0, groupName) }, "web group")
        let members = try descendants(group)
        let item = try unique(members.filter { role($0) == "AXButton" && hasName($0, itemName) }, "group button")
        let marker = try unique(tree.filter { role($0) == "AXButton" && str($0, kAXTitleAttribute) == before }, "state button")
        guard provesAncestry(group, to: area), provesAncestry(item, to: group), provesAncestry(marker, to: area),
              !members.contains(where: { CFEqual($0, marker) }),
              !tree.contains(where: { role($0) == "AXButton" && str($0, kAXTitleAttribute) == after }),
              (attr(item, kAXEnabledAttribute) as? NSNumber)?.boolValue == true,
              axActions(item).contains(kAXPressAction),
              let box = frame(item), box["w", default: 0] > 0, box["h", default: 0] > 0 else {
            try refuseFocusScope("Web item is disabled, state is ambiguous, or no enabled AXPress is exposed.")
        }
        return (group, item, marker)
    }

    func choose(group: String, item: String, before: String, after: String) throws -> [String: Any] {
        guard [group, item, before, after].allSatisfy({ !$0.isEmpty && $0.utf8.count <= 512 }),
              before != after else { try fail("Expected distinct exact before/after titles and bounded group/item labels.", code: 4) }
        let area = try document()
        let (container, choice, marker) = try selection(in: area, groupName: group, itemName: item, before: before, after: after)
        let transaction = try ScopedAXTransaction(target: target, session: session)
        guard CFEqual(try document(), area) else { try refuseFocusScope("Web document changed before dispatch.") }
        let (liveGroup, liveChoice, liveMarker) = try selection(in: area, groupName: group, itemName: item, before: before, after: after)
        guard CFEqual(container, liveGroup), CFEqual(choice, liveChoice), CFEqual(marker, liveMarker) else {
            try refuseFocusScope("Web choice changed before dispatch.")
        }
        let activity = try transaction.check()
        let status = AXUIElementPerformAction(liveChoice, kAXPressAction as CFString)
        guard status == .success else { try fail("Web choice AXPress returned \(status.rawValue); inspect before retrying.", code: 5) }
        for _ in 0..<20 {
            guard CFEqual(try document(), area) else { try fail("Web document changed after dispatch; outcome uncertain.", code: 5) }
            let tree = try descendants(area)
            let matching = tree.filter { role($0) == "AXButton" && str($0, kAXTitleAttribute) == after }
            if matching.count == 1, CFEqual(matching[0], marker), provesAncestry(marker, to: area),
               !tree.contains(where: { role($0) == "AXGroup" && hasName($0, group) }) {
                return ["group": group, "item": item, "beforeTitle": before, "afterTitle": after,
                        "groupClosed": true, "verified": true, "businessVerified": false,
                        "action": "AXPress", "scopedActivity": activity]
            }
            sleepMs(50)
        }
        try fail("Web choice dispatched but exact marker change and group closure not verified; inspect before retrying.", code: 5)
    }
}

func scopedWebChoice(target: BGTarget, session: LockInfo, group: String, item: String, before: String, after: String) throws -> [String: Any] {
    try ScopedWebChoice(target: target, session: session).choose(group: group, item: item, before: before, after: after)
}
