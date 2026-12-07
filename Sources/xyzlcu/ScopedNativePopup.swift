import AppKit
import ApplicationServices
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

private func popupPIDMatches(_ element: AXUIElement, _ target: BGTarget) -> Bool {
    var pid: pid_t = 0
    return AXUIElementGetPid(element, &pid) == .success && pid == target.pid
}

/// A native popup can have its own transient AX window or no AXWindow.
/// A different normal window is always a contradiction, even within the PID.
private func popupNodeAllowed(_ element: AXUIElement, target: BGTarget) -> Bool {
    guard popupPIDMatches(element, target) else { return false }
    if let id = axWindowId(element), id != target.windowId {
        guard let info = cgWindowInfo(id),
              info[kCGWindowOwnerPID as String] as? Int == Int(target.pid),
              let layer = info[kCGWindowLayer as String] as? Int, layer > 0 else { return false }
    }
    if let window = axElement(attr(element, kAXWindowAttribute)),
       let bound = target.axWin, !CFEqual(window, bound) {
        guard let id = axWindowId(window), let info = cgWindowInfo(id),
              info[kCGWindowOwnerPID as String] as? Int == Int(target.pid),
              let layer = info[kCGWindowLayer as String] as? Int, layer > 0 else { return false }
    }
    return true
}

private func popupExplicitMenus(_ popup: AXUIElement) throws -> [AXUIElement] {
    let shown = axElement(attr(popup, "AXShownMenuUIElement")).map { [$0] } ?? []
    let direct = try scopedPressChildren(popup, remaining: ScopedPressSearchBudget.maximumChildren,
                                        width: ScopedPressSearchBudget.maximumChildren, operation: "Scoped popup")
    var menus: [AXUIElement] = []
    for element in shown + direct {
        let node = try scopedPressNode(element, operation: "Scoped popup")
        if node.role == "AXMenu" { menus.append(element) }
    }
    return menus
}

/// Enumerate only menu roots reachable via AXChildren from the exact bound
/// window. Do not walk application siblings, the menu bar or other windows.
/// Missing ancestry on a transient menu does not invalidate that child edge.
private func popupWindowMenus(_ target: BGTarget) throws -> [AXUIElement] {
    guard let window = target.axWin, axWindowId(window) == target.windowId else {
        try refuseFocusScope("Cannot prove the popup's original window.")
    }
    var queue = [window], seen = Set<AXUIElement>([window]), head = 0, menus: [AXUIElement] = []
    while head < queue.count {
        try checkCommandDeadline()
        let node = queue[head]; head += 1
        guard popupPIDMatches(node, target) else { continue }
        let n = try scopedPressNode(node, operation: "Scoped popup")
        if n.role == "AXMenu" {
            if popupNodeAllowed(node, target: target) { menus.append(node) }
            continue
        }
        if n.role == "AXMenuBar" || n.role == "AXMenuItem" ||
           (n.role == "AXWindow" && !CFEqual(node, window)) { continue }
        guard sameWindow(node, target) else { continue }
        let direct = try scopedPressChildren(node, remaining: ScopedPressSearchBudget.maximumNodes - queue.count,
                                             width: ScopedPressSearchBudget.maximumChildren, operation: "Scoped popup")
        for child in direct where seen.insert(child).inserted { queue.append(child) }
    }
    return menus
}

private func popupAnchored(_ menu: AXUIElement, to popup: AXUIElement) -> Bool {
    guard let a = frame(popup), let b = frame(menu),
          let ax = a["x"], let ay = a["y"], let aw = a["w"], let ah = a["h"],
          let bx = b["x"], let by = b["y"], let bw = b["w"], let bh = b["h"],
          aw > 0, ah > 0, bw > 0, bh > 0 else { return false }
    let control = CGRect(x: ax, y: ay, width: aw, height: ah)
    let transient = CGRect(x: bx, y: by, width: bw, height: bh)
    // Native menus may be offset or extend outside the window. Require
    // overlap with the control or its immediately adjacent anchor region.
    return control.insetBy(dx: -24, dy: -24).intersects(transient)
}

private func scopedPopupRoot(_ popup: AXUIElement, target: BGTarget,
                             before: [AXUIElement]) throws -> AXUIElement? {
    guard sameWindow(popup, target) else { try refuseFocusScope("Popup left the selected window.") }
    let explicit = try popupExplicitMenus(popup)
    guard explicit.allSatisfy({ popupNodeAllowed($0, target: target) }) else {
        try refuseFocusScope("Popup menu refers to another window or process.")
    }
    // Explicit association does not require scanning the entire page.
    let after = explicit.isEmpty ? try popupWindowMenus(target) : []
    return ScopedPopupMenu.root(explicit: explicit, before: before, after: after,
                               equal: { CFEqual($0, $1) },
                               anchored: { popupAnchored($0, to: popup) })
}

private func scopedPopupItem(_ menu: AXUIElement, item: String, target: BGTarget) throws -> AXUIElement? {
    var remaining = 1023 // root is already admitted
    return try ScopedPopupMenu.item(in: menu, title: item, equal: { CFEqual($0, $1) }) { element in
        guard popupNodeAllowed(element, target: target) else { return nil }
        let n = try scopedPressNode(element, operation: "Scoped popup item")
        let direct = n.role == "AXMenu"
            ? try scopedPressChildren(element, remaining: remaining, width: remaining, operation: "Scoped popup item")
            : []
        remaining -= direct.count
        return .init(node: element, role: n.role, title: n.texts[0] ?? n.texts[1] ?? "",
                     enabled: n.enabled == true, children: direct)
    }
}

/// The only scoped exception is an AXPress of one exact, enabled menu item
/// whose relationship to the named popup is re-proved immediately before use.
/// No global input, app-wide search, or general sameWindow exception.
func selectScopedNativePopup(context: DeepAXContext, popup: AXUIElement,
                             popupName: String, item: String, timeout: Double,
                             target: BGTarget, session: LockInfo) throws -> [String: Any] {
    try verifyFocusTarget(session)
    guard sameWindow(popup, target),
          [str(popup, kAXTitleAttribute), str(popup, kAXDescriptionAttribute)]
            .compactMap({ $0 }).contains(where: { $0.caseInsensitiveCompare(popupName) == .orderedSame }),
          (attr(popup, kAXEnabledAttribute) as? NSNumber)?.boolValue == true else {
        try refuseFocusScope("Specify the exact title of an enabled popup in the selected window.")
    }
    let transaction = try ScopedAXTransaction(target: target, session: session)
    let start = ProcessInfo.processInfo.systemUptime
    let deadline = start + min(timeout, 15)
    let valueBefore = axStringValue(popup)
    if valueBefore?.caseInsensitiveCompare(item) == .orderedSame {
        return ["popup": popupName, "item": item, "verified": true, "changed": false,
                "action": "none", "reason": "Popup already has the requested value"]
    }
    let before = try popupWindowMenus(target)
    let explicit = try popupExplicitMenus(popup)
    if explicit.isEmpty && !before.isEmpty {
        try refuseFocusScope("Another menu is already open; close it before selecting this popup.")
    }
    if explicit.isEmpty {
        var query = DeepAXQuery(); query.title = popupName
        _ = try transaction.check()
        guard sameWindow(popup, target), axStringValue(popup) == valueBefore else {
            try refuseFocusScope("Popup value changed before opening.")
        }
        _ = try deepAXPress(context, query, el: popup, asynchronous: true)
    }
    repeat {
        try verifyFocusTarget(session)
        if let menu = try scopedPopupRoot(popup, target: target, before: before),
           let selection = try scopedPopupItem(menu, item: item, target: target) {
            // Re-resolve both ownership and exact item identity. Refuse stale
            // or ambiguous menus instead of replaying an uncertain action.
            guard let liveMenu = try scopedPopupRoot(popup, target: target, before: before),
                  CFEqual(liveMenu, menu),
                  let liveItem = try scopedPopupItem(liveMenu, item: item, target: target),
                  CFEqual(liveItem, selection) else {
                try refuseFocusScope("Popup changed before selection; no input sent.")
            }
            try verifyFocusTarget(session)
            try guardLockFailure()
            guard let f = frame(liveMenu), let x = f["x"], let y = f["y"],
                  let w = f["w"], let h = f["h"], w > 0, h > 0 else {
                try refuseFocusScope("Cannot verify the transient menu exclusion region.")
            }
            let activity = try transaction.check(additionalBounds: [
                CGRect(x: x, y: y, width: w, height: h).insetBy(dx: -12, dy: -12)
            ])
            guard axStringValue(popup) == valueBefore else {
                try refuseFocusScope("Popup value changed during the transaction.")
            }
            let status = try deadlineAXPerform(liveItem, kAXPressAction as CFString)
            guard status == .success else {
                try fail("Popup AXPress returned \(status.rawValue); check the value before retrying.", code: 5)
            }
            for _ in 0..<40 {
                try verifyFocusTarget(session)
                if axStringValue(popup)?.caseInsensitiveCompare(item) == .orderedSame {
                    return ["popup": popupName, "item": item, "verified": true, "changed": true,
                            "action": "AXPress", "scopedActivity": activity, "ms": Int((ProcessInfo.processInfo.systemUptime - start) * 1000)]
                }
                sleepMs(25)
            }
            try fail("Popup AXPress dispatched, but exact value readback failed; do not retry blindly.", code: 5)
        }
        if ProcessInfo.processInfo.systemUptime >= deadline { break }
        sleepMs(50)
    } while true
    try fail("Cannot prove a unique enabled popup item in the locked window: \(item)", code: 4)
}
