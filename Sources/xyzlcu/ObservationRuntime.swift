import AppKit
import ApplicationServices
import CryptoKit
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// Runs inside the caller's transaction and deadline. The publishing caller
/// must revalidate the same focus after the last AX read.
func observeWindow(appName: String?, limit: Int, snapshot: Bool, prior: String?,
                   guarded: Bool, delta: Bool) throws -> [String: Any] {
    let scope = guarded || delta ? try focusedRefGeneration() : nil
    let generation = guarded ? scope : nil
    var appHint = appName, bgT: BGTarget? = nil
    if bgMode { let t = try bgTarget(appHint: appHint); bgT = t; appHint = "pid:\(t.pid)"; coordOrigin = t.frame.origin }
    let (root, app) = try axRoot(appHint)
    let birth = snapshot && !delta ? try? NativeProcessIdentity.start(app.processIdentifier) : nil
    let win = bgT?.axWin ?? axElement(attr(root, kAXFocusedWindowAttribute)) ?? axElement(attr(root, kAXMainWindowAttribute))
    if bgT != nil && bgT?.axWin == nil { try fail("Cannot resolve the locked AX window", code: 4) }
    resetCompactRefs(pid: app.processIdentifier, generation: generation)
    let windowID = win.flatMap(axWindowId).map(Int.init)
    if let scope, windowID != scope.windowID {
        try refuseFocusScope("Cannot confirm the focused AX window for guarded references.")
    }
    let summary = try compactDump([win ?? root], maxDepth: 30, maxItems: limit, withText: true, windowID: windowID, strictDepth: delta || guarded)
    let title: String
    if delta, let win {
        var raw: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(win, kAXTitleAttribute as CFString, &raw)
        if status == .success, let text = raw as? String { title = text }
        else if status == .noValue || status == .attributeUnsupported { title = "" }
        else { try failPolicy("Cannot read window title for comparison.", code: 5, policy: "OBSERVATION_INCOMPLETE") }
    } else {
        title = win.flatMap { str($0, kAXTitleAttribute) } ?? ""
    }
    let contents = summary.lines.joined(separator: "\n")
    var observation: [String: Any] = ["frontmost": frontmostInfo(), "app": app.xName ?? "", "pid": Int(app.processIdentifier),
        "window": title, "summary": contents,  "visited": summary.visited, "truncated": summary.truncated, "resourcePartial": summary.partial, "route": "ax-observe"]
    observation.merge(compactElementsPayload(window: title, windowID: windowID, resourcePartial: summary.partial, truncated: summary.truncated)) { _, new in new }
    if guarded {
        observation["guardedRefs"] = true
        observation["refsAvailable"] = !summary.truncated && !summary.partial && !axRefSnapshots.isEmpty
        if !delta && (summary.truncated || summary.partial) {
            // The visible prefix can still be read. No token or usable slot
            // from it survives this command.
            observation["elements"] = axRefSnapshots.map { $0.object.filter { $0.key != "ref" } }
            resetCompactRefs(pid: 0)
        }
    }
    if delta {
        guard let focus = commandFocusLock else { try refuseFocusScope("Observation deltas require focus.") }
        try addObservationDelta(&observation, prior: prior, focus: focus, limit: limit, title: title,
                                lines: summary.lines,
                                complete: !summary.truncated && !summary.partial)
    } else {
        lastObservationBaseline = nil
    }
    if snapshot && !delta {
        observation["unchanged"] = false
        if !summary.partial, (!guarded || !summary.truncated), let birth, let id = win.flatMap(axWindowId),
           let now = try? NativeProcessIdentity.start(app.processIdentifier), now == birth {
            // Scope the digest to the observed projection and current window.
            // Keep no AX trees, tokens or window contents between calls.
            let fields = ["observe-v1", String(app.processIdentifier), String(birth.0), String(birth.1), String(id),
                          commandFocusLock?.focusSession ?? "", String(limit), String(summary.visited), title, contents]
            let digest = SHA256.hash(data: try JSONEncoder().encode(fields))
            let token = Data(digest).map { String(format: "%02x", $0) }.joined()
            observation["windowId"] = Int(id)
            observation["snapshot"] = token
            if prior == token {
                observation["unchanged"] = true
                observation.removeValue(forKey: "summary")
            }
        }
    }
    try checkCommandDeadline()
    return observation
}
