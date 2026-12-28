import AppKit
import ApplicationServices
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// PID alone is insufficient across menu traversal, activation and readback.
struct AXMenuOwner {
    let pid: pid_t
    let app: NSRunningApplication
    private let birth: (UInt64, UInt64, UInt32)

    init(app: NSRunningApplication) throws {
        let pid = app.processIdentifier
        guard !app.isTerminated, let start = try? NativeProcessIdentity.start(pid) else {
            try failPolicy("Menu process identity unavailable.", code: 5, policy: "MENU_OWNER_UNAVAILABLE")
        }
        try guardSessionScope(bundleId: app.bundleIdentifier)
        self.pid = pid
        self.app = app
        birth = start
    }

    init(name: String, exact: Bool) throws {
        let selector: String
        if exact && !name.hasPrefix("pid:") {
            selector = "pid:\(try exactApplicationPID(name))"
        } else if name.hasPrefix("pid:") {
            guard let pid = Int32(name.dropFirst(4)), pid > 0 else { try fail("Invalid menu pid.", code: 4) }
            selector = "pid:\(pid)"
        } else { selector = name }
        guard let application = findApp(selector) else {
            try failPolicy("Menu application unavailable.", code: 4, policy: "MENU_APP_UNAVAILABLE")
        }
        try self.init(app: application)
    }

    func check() throws {
        try checkCommandDeadline()
        guard !app.isTerminated, let current = try? NativeProcessIdentity.start(pid), current == birth else {
            try failPolicy("Menu process identity changed. Inspect the application.", code: 5, policy: "MENU_OWNER_CHANGED")
        }
    }

    func checkBar(_ bar: AXUIElement) throws {
        try check()
        let identity = try legacyAXMenuMetadata(bar, pid: pid)
        guard identity.role == kAXMenuBarRole else {
            try failPolicy("Unproven AX menu bar.", code: 5, policy: "MENU_OWNER_UNAVAILABLE")
        }
    }
}

/// Never turn a malformed number, missing attribute or transport error into
/// permission to press. AXEnabled is specified as a CFBoolean.
func menuItemEnabled(_ item: AXUIElement) throws -> Bool? {
    try checkCommandDeadline()
    var raw: CFTypeRef?
    let result = AXUIElementCopyAttributeValue(item, kAXEnabledAttribute as CFString, &raw)
    guard result == .success, let raw, CFGetTypeID(raw) == CFBooleanGetTypeID() else { return nil }
    return raw as? Bool
}

func requireEnabledMenuItem(_ enabled: Bool?) throws {
    guard let enabled else {
        try failPolicy("Cannot confirm AXEnabled. No menu press sent.", code: 5, policy: "MENU_ENABLED_UNAVAILABLE")
    }
    lastMenuWasDisabled = !enabled
    if lastMenuWasDisabled {
        try failPolicy("Menu item is disabled. No menu press sent. Check the app and document state.",
                       code: 4, policy: "MENU_DISABLED")
    }
}

private func readMenuMark(_ item: AXUIElement) throws -> MenuMarkObservation {
    try checkCommandDeadline()
    var raw: CFTypeRef?
    let result = AXUIElementCopyAttributeValue(item, kAXMenuItemMarkCharAttribute as CFString, &raw)
    if result == .noValue { return .unmarked }
    guard result == .success, let value = raw as? String else { return .unavailable }
    return .fromProvider(value)
}

struct ResolvedAXMenuItem {
    struct Component {
        let element: AXUIElement
        let role: String
        let title: String
    }

    let owner: AXMenuOwner
    let components: [Component]
    let item: AXUIElement
    let exact: Bool
    var picked: [String] { components.map(\.title) }
    var app: NSRunningApplication { owner.app }

    func validate() throws {
        try owner.check()
        for component in components {
            try checkCommandDeadline()
            let node = try legacyAXMenuMetadata(component.element, pid: owner.pid)
            guard node.role == component.role, node.title.utf8.elementsEqual(component.title.utf8) else {
                try failPolicy("Menu identity changed. Inspect the application.", code: 5, policy: "MENU_TARGET_CHANGED")
            }
        }
        try owner.check()
    }

    func inspection() throws -> [String: Any] {
        let mark = try readMenuMark(item)
        let enabled = try menuItemEnabled(item)
        try validate()
        var result: [String: Any] = [
            "app": app.xName ?? "", "pid": Int(owner.pid), "inspected": picked.joined(separator: ">"),
            "exact": exact, "readOnly": true, "activated": false, "dispatched": false,
            "enabledKnown": enabled != nil, "mark": mark.object, "route": "ax-menu-inspect"
        ]
        if let enabled { result["enabled"] = enabled }
        return result
    }

    /// Clipboard helpers need only the provider result. Explicit CLI presses
    /// sample the same menu object twice, without repeating an action or
    /// searching for a similarly named replacement after dispatch.
    func press(observe: Bool, beforePress: () throws -> Void = {}) throws -> [String: Any] {
        let before: MenuMarkObservation = observe ? try readMenuMark(item) : .unavailable
        try validate()
        try beforePress()
        let enabled = try menuItemEnabled(item)
        try owner.check()
        try requireEnabledMenuItem(enabled)
        let status = try deadlineAXPerform(item, kAXPressAction as CFString)
        var result = GuardedDispatch(action: "menu", status: status).metadata
        result["pid"] = Int(owner.pid)
        result["app"] = app.xName ?? ""
        result["exact"] = exact
        result["enabledBefore"] = true
        result["markBefore"] = before.object
        do {
            guard status == .success else {
                try failPolicy("AX menu press returned \(status.rawValue). Inspect the target before retrying.",
                               code: 5, policy: "MENU_PRESS_UNVERIFIED")
            }
            guard observe else { return result }
            let (first, second) = try followUpMarks()
            let outcome = before.compare(first: first, second: second)
            result["markAfter"] = second.object
            result["markObservation"] = outcome.rawValue
            result["verificationScope"] = "menu_mark"
            result["verified"] = outcome == .changed
            if outcome == .changed || outcome == .unchanged { result["markChanged"] = outcome == .changed }
            if outcome != .changed {
                result["reason"] = "No stable menu mark change observed. Inspect the application's actual state."
            }
            try checkCommandDeadline()
            return result
        } catch {
            if observe {
                let failure = error as? XErr
                result["verified"] = false
                result["ok"] = false
                result["code"] = failure?.policyCode ?? "MENU_PRESS_UNVERIFIED"
                result["error"] = failure?.msg ?? "Menu outcome uncertain. Inspect the application."
                out(result)
            }
            throw error
        }
    }

    private func followUpMarks() throws -> (MenuMarkObservation, MenuMarkObservation) {
        do {
            let first = try readMenuMark(item)
            try validate()
            guard first != .unavailable else { return (.unavailable, .unavailable) }
            try deadlineSleep("25")
            let second = try readMenuMark(item)
            try validate()
            return (first, second)
        } catch let error as XErr where error.code == 5 && error.policyCode != "MENU_OWNER_CHANGED" {
            // A rebuilt or closed menu is common after successful AXPress.
            // Never compare marks across different items, even with equal titles.
            try owner.check()
            return (.unavailable, .unavailable)
        }
    }
}
