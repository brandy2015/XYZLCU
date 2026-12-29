import AppKit
import ApplicationServices
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

func menuCommandModifier(_ combo: String) -> Bool {
    combo.lowercased().split(separator: "+").contains { modMap[String($0)] == .maskCommand }
}

func validateMenuCombination(_ combo: String) throws {
    guard combo.utf8.count <= 128 else { try fail("Menu shortcut too long.", code: 4) }
    var mainKeys = 0
    var modifiers = CGEventFlags()
    for part in combo.lowercased().components(separatedBy: "+") {
        if let flag = modMap[part], !modifiers.contains(flag), flag != .maskSecondaryFn {
            modifiers.insert(flag)
        } else if keyMap[part] != nil {
            mainKeys += 1
        } else {
            try failPolicy("Invalid, duplicate or unsupported menu modifier.", code: 4, policy: "MENU_KEY_INVALID")
        }
    }
    guard mainKeys == 1 else {
        try failPolicy("Expected exactly one main key.", code: 4, policy: "MENU_KEY_INVALID")
    }
}

struct AXShortcutNode {
    let component: ResolvedAXMenuItem.Component
    let matches: Bool
    let enabled: Bool?

    private static func number(_ raw: AnyObject) throws -> Int? {
        guard let value = clean(raw), !(value is NSNull) else { return nil }
        guard CFGetTypeID(value) == CFNumberGetTypeID(), let number = value as? NSNumber,
              !["f", "d"].contains(String(cString: number.objCType)), let integer = Int(exactly: number) else {
            try failPolicy("Invalid AX shortcut number. Search incomplete.", code: 5, policy: "MENU_KEY_UNAVAILABLE")
        }
        return integer
    }

    private static func string(_ raw: AnyObject) throws -> String {
        guard let value = clean(raw), !(value is NSNull) else { return "" }
        guard let text = value as? String, text.utf8.count <= LegacyAXBudget.menuPathBytes else {
            try failPolicy("Invalid AX shortcut label. Search incomplete.", code: 5, policy: "MENU_KEY_UNAVAILABLE")
        }
        return text
    }

    static func read(_ el: AXUIElement, owner: AXMenuOwner, query: MenuShortcutPolicy) throws -> Self {
        try checkCommandDeadline()
        var pid: pid_t = 0
        guard AXUIElementGetPid(el, &pid) == .success, pid == owner.pid else {
            try fail("AX shortcut menu element belongs to an unproven process.", code: 5)
        }
        var raw: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(el, menuScanAttrs, AXCopyMultipleAttributeOptions(rawValue: 0), &raw) == .success,
              let v = raw as? [AnyObject], v.count == 7,
              let role = clean(v[0]) as? String, !role.isEmpty,
              legacyAXReadComplete(role == kAXMenuItemRole ? Array(v[1...6]) : [v[1]]) else {
            try failPolicy("AX shortcut menu metadata unavailable. Search incomplete.", code: 5, policy: "MENU_KEY_UNAVAILABLE")
        }
        let component = ResolvedAXMenuItem.Component(element: el, role: role, title: try string(v[1]))
        guard role == kAXMenuItemRole else { return Self(component: component, matches: false, enabled: nil) }
        let match = try query.match(character: string(v[2]), virtualKey: number(v[3]), glyph: number(v[6]), modifiers: number(v[4]))
        guard match != .unknown else {
            try failPolicy("Missing or unknown menu key modifiers. No shortcut sent.", code: 5, policy: "MENU_KEY_UNAVAILABLE")
        }
        let enabled = CFGetTypeID(v[5]) == CFBooleanGetTypeID() ? v[5] as? Bool : nil
        return Self(component: component, matches: match == .same, enabled: enabled)
    }
}

/// Only the original menu item is eligible. Never send a PID key after
/// an attempted menu press or a disabled, ambiguous or incomplete search.
struct ResolvedAXShortcut {
    let target: ResolvedAXMenuItem
    let query: MenuShortcutPolicy
    let path: String

    private func assignment() throws -> AXShortcutNode {
        let current = try AXShortcutNode.read(target.item, owner: target.owner, query: query)
        guard current.matches, let last = target.components.last,
              current.component.title.utf8.elementsEqual(last.title.utf8) else {
            try failPolicy("Shortcut assignment changed. No press sent.", code: 4, policy: "MENU_KEY_CHANGED")
        }
        return current
    }

    func inspection(_ combo: String) throws -> [String: Any] {
        var result = try target.inspection()
        let current = try assignment()
        try target.owner.check()
        guard current.enabled == (result["enabled"] as? Bool) else {
            try failPolicy("Menu availability changed during inspection.", code: 4, policy: "MENU_KEY_CHANGED")
        }
        result["shortcut"] = combo
        result["inspected"] = path
        result["route"] = "ax-menu-shortcut-inspect"
        return result
    }

    func press(background: BGTarget? = nil) throws -> [String: Any] {
        let evidence = try target.press(observe: false) {
            let current = try assignment()
            try requireEnabledMenuItem(current.enabled)
            if let background {
                guard background.pid == target.owner.pid, commandFocusLock == nil, scopedShortcutMenuAllowed(path) else {
                    try fail("Menu shortcut is not confined to the locked document.", code: 6)
                }
                try bgEnsureKeyWindow(background) {
                    try failPolicy("Menu window changed. No shortcut sent.", code: 4, policy: "MENU_WINDOW_CHANGED")
                }
            }
        }
        var fields: [String: Any] = ["menuItem": path, "enabledBefore": true]
        for key in ["providerAccepted", "providerStatus", "dispatched", "retrySafe", "businessEffectVerified"] {
            fields[key] = evidence[key]
        }
        return fields
    }
}

func uniqueMenuShortcut(_ bar: AXUIElement, owner: AXMenuOwner, query: MenuShortcutPolicy,
                        inspect: Bool) throws -> ResolvedAXShortcut? {
    var remaining = LegacyAXBudget.menuNodes
    var seen = Set<AXUIElement>([bar])
    var queue: [(element: AXUIElement, parent: Int?, pathBytes: Int)] = []
    var samples: [AXShortcutNode] = []
    func enqueue(_ element: AXUIElement, parent: Int?, pathBytes: Int, container: Bool) throws {
        let children = try boundedLegacyAttribute(element, kAXChildrenAttribute, remaining: remaining,
                                                  width: LegacyAXBudget.children, operation: "AX shortcut menu",
                                                  requireCount: container)
        remaining -= children.count
        for child in children where seen.insert(child).inserted { queue.append((child, parent, pathBytes)) }
    }
    try enqueue(bar, parent: nil, pathBytes: 0, container: true)
    var match: Int?
    while samples.count < queue.count {
        let head = samples.count
        let entry = queue[head]
        let sample = try AXShortcutNode.read(entry.element, owner: owner, query: query)
        let title = sample.component.title
        let bytes = entry.pathBytes + title.utf8.count + (title.isEmpty || entry.pathBytes == 0 ? 0 : 1)
        guard bytes <= LegacyAXBudget.menuPathBytes else {
            try fail("AX shortcut menu path budget exhausted. Search incomplete.", code: 5)
        }
        samples.append(sample)
        if sample.matches {
            guard match == nil else {
                try failPolicy("Menu shortcut is ambiguous. No shortcut sent.", code: 4, policy: "MENU_KEY_AMBIGUOUS")
            }
            match = head
        }
        try enqueue(entry.element, parent: head, pathBytes: bytes, container: sample.component.role == kAXMenuRole)
    }
    try owner.check()
    guard let match else { return nil }
    if !inspect { try requireEnabledMenuItem(samples[match].enabled) }
    var components: [ResolvedAXMenuItem.Component] = []
    var index: Int? = match
    while let i = index {
        let component = samples[i].component
        guard !component.title.contains(">"), !component.title.unicodeScalars.contains(where: CharacterSet.newlines.contains) else {
            try failPolicy("Ambiguous menu path delimiter.", code: 4, policy: "MENU_KEY_AMBIGUOUS")
        }
        components.append(component)
        index = queue[i].parent
    }
    guard components.first?.title.isEmpty == false else {
        try failPolicy("Menu shortcut has no title.", code: 4, policy: "MENU_KEY_UNAVAILABLE")
    }
    let target = ResolvedAXMenuItem(owner: owner, components: components.reversed(), item: queue[match].element, exact: false)
    let path = target.picked.filter { !$0.isEmpty }.joined(separator: ">")
    return ResolvedAXShortcut(target: target, query: query, path: path)
}
