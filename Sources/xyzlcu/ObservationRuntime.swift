import AppKit
import ApplicationServices
import CryptoKit
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// One exact PID, never a name-based selection. A transient nil from AppKit
/// can be cross-checked against a single workspace sample only. A conflicting
/// direct sample, two matching rows or a changed bundle must fail closed.
func observationApplication(_ direct: NSRunningApplication?, pid: pid_t, bundleID: String,
                            listed: @autoclosure () -> [NSRunningApplication]) -> NSRunningApplication? {
    guard pid > 0 else { return nil }
    var match = direct
    if direct == nil {
        for candidate in listed() where candidate.processIdentifier == pid {
            guard match == nil else { return nil }
            match = candidate
        }
    }
    guard let app = match, app.processIdentifier == pid, !app.isTerminated,
          bundleID.isEmpty || app.bundleIdentifier == bundleID else { return nil }
    return app
}

/// Runs inside the caller's transaction and deadline. The publishing caller
/// must revalidate the same focus after the last AX read.
func observeWindow(appName: String?, limit: Int, snapshot: Bool, prior: String?,
                   guarded: Bool, delta: Bool, profile: ObservationProfile = .init(), webRead: WebReadPolicy? = nil) throws -> [String: Any] {
    let scope = guarded || delta || profile.custom ? try focusedRefGeneration() : nil
    let generation = guarded ? scope : nil
    var appHint = appName, bgT: BGTarget? = nil
    if bgMode { let t = try bgTarget(appHint: appHint); bgT = t; appHint = "pid:\(t.pid)"; coordOrigin = t.frame.origin }
    let root: AXUIElement, app: NSRunningApplication
    if let target = bgT, let focus = commandFocusLock {
        // bgTarget just checked the process birth and window owner. Never
        // replace a conflicting result or retarget by name.
        try requirePermission(.accessibility)
        guard target.locked, target.pid == focus.pid, target.windowId == focus.windowId,
              let sampled = observationApplication(target.app, pid: focus.pid, bundleID: focus.bundleId,
                                                   listed: NSWorkspace.shared.runningApplications) else {
            try failPolicy("Focused application identity is unavailable.", code: 4,
                           policy: "FOCUS_TARGET_UNAVAILABLE")
        }
        if target.app == nil { try verifyFocusTarget(focus) }
        root = target.axApp
        app = sampled
    } else {
        (root, app) = try axRoot(appHint)
    }
    let pid = app.processIdentifier
    let birth = snapshot && !delta ? try? NativeProcessIdentity.start(pid) : nil
    let win: AXUIElement?
    if let target = bgT {
        guard let exact = target.axWin, target.pid == pid else {
            try fail("Cannot resolve the locked AX window", code: 4)
        }
        win = exact
    } else {
        win = axElement(attr(root, kAXFocusedWindowAttribute)) ?? axElement(attr(root, kAXMainWindowAttribute))
    }
    resetCompactRefs(pid: pid, generation: generation)
    let windowID = win.flatMap(axWindowId).map(Int.init)
    if let scope, windowID != scope.windowID {
        try refuseFocusScope("Cannot confirm the focused AX window for guarded references.")
    }
    let webResult = try webRead.map { try WebReadRuntime.wait($0, focus: WebReadRuntime.binding()) }
    let summary = try compactDump([win ?? root], maxDepth: 30, maxItems: limit, withText: true,
                                  windowID: windowID, strictDepth: scope != nil, controlsOnly: profile.controlsOnly)
    compactObservationIncomplete = summary.partial || summary.truncated
    let title: String
    if delta || profile.custom, let win {
        var raw: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(win, kAXTitleAttribute as CFString, &raw)
        if status == .success, let text = raw as? String { title = text }
        else if status == .noValue || status == .attributeUnsupported { title = "" }
        else { try failPolicy("Cannot read window title for comparison.", code: 5, policy: "OBSERVATION_INCOMPLETE") }
    } else {
        title = win.flatMap { str($0, kAXTitleAttribute) } ?? ""
    }
    let contents = summary.lines.joined(separator: "\n")
    var observation: [String: Any] = ["frontmost": frontmostInfo(), "app": app.xName ?? "", "pid": Int(pid),
        "window": title, "summary": contents,  "visited": summary.visited, "truncated": summary.truncated, "resourcePartial": summary.partial, "route": "ax-observe"]
    if let webResult { observation["web"] = webResult }
    observation.merge(compactElementsPayload(window: title, windowID: windowID, resourcePartial: summary.partial, truncated: summary.truncated)) { _, new in new }
    if guarded { observation["guardedRefs"] = true }
    if profile.controlsOnly { observation["controlsOnly"] = true }
    if profile.hints {
        let available = !summary.truncated && !summary.partial
        observation["hintsAvailable"] = available
        if available {
            let hints = ObservationHint.make(axRefSnapshots, window: bgT?.frame ?? .null)
            observation["elements"] = zip(axRefSnapshots, hints).map { element, hint -> [String: Any] in
                var row = element.object
                if let hint { row["hint"] = hint.object }
                return row
            }
        }
    }
    if guarded || profile.custom {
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
                                lines: summary.lines, profile: profile,
                                complete: !summary.truncated && !summary.partial)
    } else {
        lastObservationBaseline = nil
    }
    if snapshot && !delta {
        observation["unchanged"] = false
        if !summary.partial, (scope == nil || !summary.truncated), let birth, let id = win.flatMap(axWindowId),
           let now = try? NativeProcessIdentity.start(pid), now == birth {
            // Scope the digest to the observed projection and current window.
            // Keep no AX trees, tokens or window contents between calls.
            var fields = ["observe-v1", String(pid), String(birth.0), String(birth.1), String(id),
                          commandFocusLock?.focusSession ?? "", String(limit), String(summary.visited), title, contents]
                         + profile.scopeFields
            if let texts = webResult?["texts"] as? [String] { fields += ["web-v1"] + texts }
            if profile.custom, let rows = observation["elements"] as? [[String: Any]] {
                let stable = rows.map { row in row.filter { $0.key != "ref" } }
                let data = try JSONSerialization.data(withJSONObject: stable, options: [.sortedKeys])
                fields.append(Data(SHA256.hash(data: data)).base64EncodedString())
            }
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
    if commandFocusLock != nil, app.isTerminated || app.processIdentifier != pid {
        try refuseFocusScope("Application identity changed during observation.")
    }
    try checkCommandDeadline()
    return observation
}
