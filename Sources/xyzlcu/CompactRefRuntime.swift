import Foundation
import ApplicationServices
import CryptoKit
#if SWIFT_PACKAGE
import IdentityProof
#endif

var axRefSnapshots: [CompactElementSnapshot] = []
var compactObservationIncomplete = true

// Owned by the same serialized command loop as axRefs. A new numbering pass
// retires the previous generation even if the visible summary is identical.
struct CompactRefGeneration {
    let id = UUID()
    let lane: String
    let session: String
    let windowID: Int
    let processStart: String
    var usedForMutation = false
    var dispatch: GuardedDispatch?
    var postObservationRequested = false
}
var axRefGeneration: CompactRefGeneration?

func resetCompactRefs(pid: pid_t, generation: CompactRefGeneration? = nil) {
    compactObservationIncomplete = true
    axRefs = []
    axRefSnapshots = []
    axRefsPid = pid
    axRefGeneration = generation
}

func focusedRefGeneration() throws -> CompactRefGeneration {
    guard daemonMode, let focus = commandFocusLock, let session = focus.focusSession,
          let birth = focus.processStart else {
        try failPolicy("Guarded refs, deltas, hints and controls-only reads need an active focus in the same MCP process or daemon.",
                       code: 4, policy: "REF_FOCUS_REQUIRED")
    }
    try verifyFocusTarget(focus)
    return CompactRefGeneration(lane: activeLane, session: session, windowID: Int(focus.windowId), processStart: birth)
}

/// Guarded refs opt in to exact, focused AX routes only. Check the request
/// before any route could treat a failed ref as an optional selector.
func checkGuardedRefRoute(_ cmd: String, options: ArraySlice<String>) throws {
    let indices = options.indices.filter { options[$0] == "--ref" }
    guard indices.contains(where: { $0 + 1 < options.endIndex && options[$0 + 1].contains("@") }) else { return }
    guard indices.count == 1, ["click-el", "set-text", "settext", "value"].contains(cmd),
          Set(options).isDisjoint(with: ["--role", "--subrole", "--title", "--id", "--index", "--contains",
                                        "--click", "--double", "--right", "--unminimize-restore"]) else {
        try failPolicy("Use the complete guarded ref alone with act, click-el, set-text or value.",
                       code: 4, policy: "GUARDED_REF_ROUTE")
    }
    if let i = options.firstIndex(of: "--via") {
        guard i + 1 < options.endIndex, ["ax", "auto"].contains(options[i + 1]) else {
            try failPolicy("Guarded references require AX.", code: 4, policy: "GUARDED_REF_ROUTE")
        }
    }
}

extension AXNode {
    var compactLabel: String? { ObservationText.label(texts[0], texts[1], texts[3]) }

    var compactTitle: String {
        compactLabel.map { short(ObservationText.excerpt($0, limit: 60), 60) } ?? ""
    }

    var compactLabelDigest: Data? {
        let fields = [sub, texts[0], texts[1], texts[3]]
        guard fields.allSatisfy({ ($0?.utf8.count ?? 0) <= 8192 }),
              let data = try? JSONEncoder().encode(fields) else { return nil }
        return Data(SHA256.hash(data: data))
    }
}

func rememberCompactSnapshot(role: String, title: String, enabled: Bool?, focused: Bool?,
                             frame: [String: Int]?, pid: pid_t, windowID: Int?, labelDigest: Data? = nil) {
    guard let ref = CompactElementRef(index: axRefs.count, generation: axRefGeneration?.id) else { return }
    let compactFrame = frame.flatMap { values -> CompactFrame? in
        guard let x = values["x"], let y = values["y"], let w = values["w"], let h = values["h"] else { return nil }
        return CompactFrame(x: x, y: y, w: w, h: h)
    }
    axRefSnapshots.append(CompactElementSnapshot(ref: ref, role: role, title: title, enabled: enabled,
                                                 focused: focused, frame: compactFrame, pid: Int(pid), windowID: windowID,
                                                 labelDigest: labelDigest))
}

func parseCompactRef(_ raw: String) throws -> CompactElementRef {
    guard let ref = CompactElementRef.parse(raw) else {
        try fail("Invalid compact ref. Copy the complete ref from the latest observe or ax --compact.", code: 4)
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
    guard let node = observationNode(el, includeValue: ref.generation == nil), node.role != "?" else { return nil }
    var livePid: pid_t = 0
    if AXUIElementGetPid(el, &livePid) != .success { livePid = 0 }
    var windowID = liveCompactWindowID(el)
    // Menu bar items live outside any window; observation labels them with the
    // observed window. Keep that label only when the live element has no window,
    // so unreadable window identity does not masquerade as a window change.
    if windowID == nil, node.role == "AXMenuBarItem" || node.role == "AXMenuBar" { windowID = planned?.windowID }
    let title = node.compactTitle
    let frame = node.frame.flatMap { values -> CompactFrame? in
        guard let x = values["x"], let y = values["y"], let w = values["w"], let h = values["h"] else { return nil }
        return CompactFrame(x: x, y: y, w: w, h: h)
    }
    return CompactElementSnapshot(ref: ref, role: node.role, title: title, enabled: node.enabled,
                                  focused: node.focused, frame: frame, pid: Int(livePid), windowID: windowID,
                                  labelDigest: ref.generation != nil ? node.compactLabelDigest : nil)
}

func resolveCheckedCompactRef(_ raw: String, requireEnabled: Bool) throws -> (CompactElementRef, AXUIElement, CompactElementSnapshot) {
    let ref = try parseCompactRef(raw)
    guard daemonMode else { try fail("--ref needs a daemon or MCP process; numbers come from the latest observe or ax --compact") }
    if ref.generation != nil || axRefGeneration != nil {
        guard let current = axRefGeneration, ref.generation == current.id,
              let focus = commandFocusLock, focus.focusSession == current.session,
              focus.pid == axRefsPid, Int(focus.windowId) == current.windowID,
              focus.processStart == current.processStart, activeLane == current.lane else {
            try failPolicy("Reference belongs to a different observation. Inspect the current window.",
                           code: 4, policy: "STALE_OBSERVATION")
        }
        try verifyFocusTarget(focus)
        if activeFocusMutationFD != nil { axRefGeneration?.usedForMutation = true }
    }
    guard ref.index <= axRefs.count, ref.index <= axRefSnapshots.count else {
        try fail("No compact ref \(ref.token) (latest numbering has \(axRefs.count) controls)", code: 4)
    }
    let planned = axRefSnapshots[ref.index - 1]
    let el = axRefs[ref.index - 1]
    if let generation = axRefGeneration {
        guard planned.windowID == generation.windowID, planned.ref == ref else {
            try refuseFocusScope("Guarded reference is outside the original focused window.")
        }
    }
    if bgMode || ref.generation != nil {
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
