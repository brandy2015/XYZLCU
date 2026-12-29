import Foundation
import ApplicationServices
#if SWIFT_PACKAGE
import IdentityProof
#endif

var axRefSnapshots: [CompactElementSnapshot] = []
var compactObservationIncomplete = true

func resetCompactRefs(pid: pid_t) {
    compactObservationIncomplete = true
    axRefs = []
    axRefSnapshots = []
    axRefsPid = pid
}

func rememberCompactSnapshot(role: String, title: String, enabled: Bool?, focused: Bool?,
                             frame: [String: Int]?, pid: pid_t, windowID: Int?) {
    guard let ref = CompactElementRef(index: axRefs.count) else { return }
    let compactFrame = frame.flatMap { values -> CompactFrame? in
        guard let x = values["x"], let y = values["y"], let w = values["w"], let h = values["h"] else { return nil }
        return CompactFrame(x: x, y: y, w: w, h: h)
    }
    axRefSnapshots.append(CompactElementSnapshot(ref: ref, role: role, title: title, enabled: enabled,
                                                 focused: focused, frame: compactFrame, pid: Int(pid), windowID: windowID))
}

func parseCompactRef(_ raw: String) throws -> CompactElementRef {
    guard let ref = CompactElementRef.parse(raw) else {
        try fail("Invalid compact ref \(raw). Use #N from the latest observe or ax --compact.", code: 4)
    }
    return ref
}

/// Window ID of the window that currently contains the live element, read the
/// same way observation records it (axWindowId of the containing AX window).
func liveCompactWindowID(_ el: AXUIElement) -> Int? {
    if str(el, kAXRoleAttribute) == (kAXWindowRole as String), let id = axWindowId(el) { return Int(id) }
    if let window = axElement(attr(el, kAXWindowAttribute)), let id = axWindowId(window) { return Int(id) }
    return axWindowId(el).map(Int.init)
}

func liveCompactSnapshot(_ el: AXUIElement, ref: CompactElementRef, planned: CompactElementSnapshot? = nil) -> CompactElementSnapshot? {
    guard let node = observationNode(el), node.role != "?" else { return nil }
    var livePid: pid_t = 0
    if AXUIElementGetPid(el, &livePid) != .success { livePid = 0 }
    var windowID = liveCompactWindowID(el)
    // Menu bar items live outside any window; observation labels them with the
    // observed window. Keep that label only when the live element has no window,
    // so unreadable window identity does not masquerade as a window change.
    if windowID == nil, node.role == "AXMenuBarItem" || node.role == "AXMenuBar" { windowID = planned?.windowID }
    let title = node.texts.compactMap { $0 }.first.map { short($0) } ?? ""
    let frame = node.frame.flatMap { values -> CompactFrame? in
        guard let x = values["x"], let y = values["y"], let w = values["w"], let h = values["h"] else { return nil }
        return CompactFrame(x: x, y: y, w: w, h: h)
    }
    return CompactElementSnapshot(ref: ref, role: node.role, title: title, enabled: node.enabled,
                                  focused: node.focused, frame: frame, pid: Int(livePid), windowID: windowID)
}

func resolveCheckedCompactRef(_ raw: String, requireEnabled: Bool) throws -> (CompactElementRef, AXUIElement, CompactElementSnapshot) {
    let ref = try parseCompactRef(raw)
    guard daemonMode else { try fail("--ref needs a daemon or MCP process; numbers come from the latest observe or ax --compact") }
    guard ref.index <= axRefs.count, ref.index <= axRefSnapshots.count else {
        try fail("No compact ref \(ref.token) (latest numbering has \(axRefs.count) controls)", code: 4)
    }
    let planned = axRefSnapshots[ref.index - 1]
    let el = axRefs[ref.index - 1]
    if bgMode {
        let target = try bgTarget()
        guard axRefsPid == target.pid, sameWindow(el, target) else {
            try fail("AX reference is outside the locked window; refresh observe", code: 4)
        }
    }
    let live = liveCompactSnapshot(el, ref: ref, planned: planned)
    if let failure = CompactElementContract.recheck(planned: planned, live: live, requireEnabled: requireEnabled) {
        throw XErr(msg: "Pre-action re-check failed for \(ref.token): \(failure.rawValue). Refresh observe.",
                   code: 4, policyCode: failure.rawValue)
    }
    return (ref, el, planned)
}

func compactElementsPayload(window: String, windowID: Int?, resourcePartial: Bool, truncated: Bool) -> [String: Any] {
    CompactElementContract.observeEnvelope(pid: Int(axRefsPid), window: window, windowID: windowID,
                                           elements: axRefSnapshots, resourcePartial: resourcePartial, truncated: truncated)
}
