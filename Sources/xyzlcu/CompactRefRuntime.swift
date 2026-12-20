import Foundation
import ApplicationServices
#if SWIFT_PACKAGE
import IdentityProof
#endif

var axRefSnapshots: [CompactElementSnapshot] = []

func resetCompactRefs(pid: pid_t) {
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

func liveCompactSnapshot(_ el: AXUIElement, ref: CompactElementRef, pid: pid_t, windowID: Int?) -> CompactElementSnapshot? {
    guard let node = observationNode(el), node.role != "?" else { return nil }
    let title = node.texts.compactMap { $0 }.first.map { short($0) } ?? ""
    let frame = node.frame.flatMap { values -> CompactFrame? in
        guard let x = values["x"], let y = values["y"], let w = values["w"], let h = values["h"] else { return nil }
        return CompactFrame(x: x, y: y, w: w, h: h)
    }
    return CompactElementSnapshot(ref: ref, role: node.role, title: title, enabled: node.enabled,
                                  focused: node.focused, frame: frame, pid: Int(pid), windowID: windowID)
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
    let live = liveCompactSnapshot(el, ref: ref, pid: axRefsPid, windowID: planned.windowID)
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
