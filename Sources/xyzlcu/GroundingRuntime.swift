import AppKit
import ApplicationServices
import CryptoKit
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// Keep the exact AX objects from this command. A second selector traversal
/// could choose a different control or silently change the input route.
private struct GroundedControl {
    let candidate: GroundingPolicy.Candidate
    let element: AXUIElement?
    let explicitlyEnabled: Bool
    var subrole: String?
}

private func groundedControl(_ element: AXUIElement, origin: CGRect) throws -> GroundedControl? {
    let node = try groundingNode(element)
    guard let frame = node.frame, let x = frame["x"], let y = frame["y"],
          let w = frame["w"], let h = frame["h"], w > 0, h > 0 else { return nil }
    let text = node.texts.prefix(3).compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
        .first { !$0.isEmpty } ?? ""
    let identifier = node.texts[3] ?? ""
    guard !text.isEmpty || !identifier.isEmpty else { return nil }
    let candidate = GroundingPolicy.Candidate(
        source: .ax, text: text, role: node.role, identifier: identifier, confidence: 1,
        x: Double(x) - origin.minX, y: Double(y) - origin.minY, w: Double(w), h: Double(h),
        enabled: node.enabled != false)
    return .init(candidate: candidate, element: element, explicitlyEnabled: node.enabled == true, subrole: node.sub)
}

private func groundingControls(_ t: BGTarget) throws -> [GroundedControl] {
    guard let window = t.axWin else { return [] }
    let origin = bgLiveFrame(t)
    var controls: [GroundedControl] = []
    var queue = [window]
    var seen = Set([window])
    var head = 0
    while head < queue.count {
        try checkCommandDeadline()
        if head.isMultiple(of: 32) { try checkQuickActionConnection() }
        let el = queue[head]
        head += 1
        guard sameWindow(el, t) else {
            try failPolicy("AX window ownership unavailable. Search incomplete.", code: 5, policy: "LOCATE_INCOMPLETE")
        }
        if let control = try groundedControl(el, origin: origin) { controls.append(control) }
        let kids = try boundedLegacyAttribute(el, kAXChildrenAttribute, remaining: 4_000 - queue.count,
                                              width: LegacyAXBudget.children, operation: "AX locate")
        for child in kids where seen.insert(child).inserted { queue.append(child) }
    }
    try checkCommandDeadline()
    return controls
}

func collectAXGroundingCandidates(_ t: BGTarget) throws -> [GroundingPolicy.Candidate] {
    try groundingControls(t).map(\.candidate)
}

func collectOCRGroundingCandidates(_ t: BGTarget) throws -> [GroundingPolicy.Candidate] {
    try checkQuickActionConnection()
    let blocks = try recognizeWindowText(t, languages: VisionOCRPolicy.defaultLanguages, region: nil,
                                         minConfidence: VisionOCRPolicy.defaultMinConfidence, privateMode: true,
                                         requireComplete: true, checkCancellation: quickPipeActive ? checkQuickActionConnection : nil)
    return blocks.map {
        .init(source: .ocr, text: $0.text, confidence: $0.confidence,
              x: $0.window.x, y: $0.window.y, w: $0.window.w, h: $0.window.h)
    }
}

private func locateControl(query: GroundingPolicy.Query, target: BGTarget, axOnly: Bool) throws -> GroundedControl {
    if case .failure(let error) = GroundingPolicy.admit(query) {
        try failPolicy("locate refused: \(error.rawValue)", code: 4, policy: error.rawValue)
    }
    let controls = try groundingControls(target)
    switch GroundingPolicy.pick(controls.map(\.candidate), query: query) {
    case .success(let hit):
        guard let match = controls.first(where: { $0.candidate == hit }) else { try groundingChanged() }
        return match
    case .failure(.notFound) where query.allowsOCR && !axOnly:
        let pixels = try collectOCRGroundingCandidates(target)
        switch GroundingPolicy.pick(pixels, query: query) {
        case .success(let hit): return .init(candidate: hit, element: nil, explicitlyEnabled: false)
        case .failure(let error):
            try failPolicy("locate found no unique target: \(error.rawValue)", code: 4, policy: error.rawValue)
        }
    case .failure(let error):
        try failPolicy("locate refused: \(error.rawValue)", code: 4, policy: error.rawValue)
    }
}

func locateTarget(query: GroundingPolicy.Query, target: BGTarget) throws -> GroundingPolicy.Candidate {
    try locateControl(query: query, target: target, axOnly: false).candidate
}

func groundingChanged() throws -> Never {
    try failPolicy("The window or control changed. Inspect the current target before acting.",
                   code: 4, policy: GroundingPolicy.Failure.changed.rawValue)
}

func groundingWindowID(_ raw: String?) throws -> Int? {
    guard let raw else { return nil }
    guard let id = UInt32(raw), id > 0 else {
        try failPolicy("Expected a positive 32-bit window ID.", code: 4, policy: "ARGUMENT_ERROR")
    }
    return Int(id)
}

func groundingTarget(app: String?, title: String?, windowID: Int?) throws -> BGTarget {
    var hint = app
    if let id = windowID, hint == nil, commandTargetPid == nil {
        guard let row = cgWindowInfo(CGWindowID(id)),
              let owner = row[kCGWindowOwnerPID as String] as? Int32, owner > 0 else { try groundingChanged() }
        hint = "pid:\(owner)"
    }
    let target = try bgTarget(appHint: hint, titleHint: title, windowIdHint: windowID)
    if let window = target.axWin, axWindowId(window) != target.windowId { try groundingChanged() }
    return target
}

func groundingBirth(_ target: BGTarget) throws -> String {
    let (seconds, micros, uid) = try NativeProcessIdentity.start(target.pid)
    guard uid == getuid() else { try groundingChanged() }
    return "\(seconds).\(micros)"
}

/// The focused path already holds these leases in execute(). Pin the same
/// exclusion boundary for standalone clicks without creating a focus session.
func withGroundingTransaction<T>(_ target: BGTarget, click: Bool, birth: String, body: () throws -> T) throws -> T {
    if click { try guardUnlocked() }
    if !click { return try body() }
    if commandFocusLock != nil {
        guard activeFocusMutationFD != nil, activeAppMutationFD != nil else { try groundingChanged() }
        return try body()
    }
    let session = try acquireLockMutation()
    defer { close(session) }
    let app = try acquireAppTransaction(target.pid)
    defer { close(app) }
    try guardLockFailure()
    let lock = readLock()
    guard lock?.focusSession == nil,
          target.locked ? lock?.windowId == target.windowId && lock?.pid == target.pid :
            !FileManager.default.fileExists(atPath: lockPath()) else { try groundingChanged() }
    try guardUnreservedGroundingWindow(target, birth: birth)
    return try body()
}

func verifyGroundingWindow(_ target: BGTarget, birth: String, origin: CGRect) throws {
    try checkCommandDeadline()
    try checkQuickActionConnection()
    if let focus = commandFocusLock {
        try verifyFocusTarget(focus)
    } else {
        try guardLockFailure()
        let lock = readLock()
        guard lock?.focusSession == nil,
              target.locked ? lock?.pid == target.pid && lock?.windowId == target.windowId :
                !FileManager.default.fileExists(atPath: lockPath()) else { try groundingChanged() }
    }
    guard try groundingBirth(target) == birth, let info = cgWindowInfo(target.windowId),
          info[kCGWindowOwnerPID as String] as? Int32 == target.pid,
          info[kCGWindowLayer as String] as? Int == 0, cgBounds(info) == origin else { try groundingChanged() }
    try guardSessionScope(bundleId: target.app?.bundleIdentifier)
}

/// Standalone Quick Actions retains the write end while the user is reviewing
/// an action. Closing it stops future guarded dispatches, never an AX call in flight.
private var quickPipeActive: Bool { !daemonMode && envv("XYZLCU_QUICK_PIPE") == "1" }

private func checkQuickActionConnection() throws {
    guard quickPipeActive else { return }
    var fd = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
    var info = stat()
    guard fstat(STDIN_FILENO, &info) == 0, info.st_mode & S_IFMT == S_IFIFO,
          poll(&fd, 1, 0) == 0 else {
        try failPolicy("The Quick Actions request was stopped.", code: 6, policy: "QUICK_ACTION_STOPPED")
    }
}

func guardOngoingAgentMutation() throws {
    try guardTaskControl(checkPointer: true)
}

/// Reads and waits cannot own a pressed button. In a task that already
/// moved the shared pointer, also yield to a press within the movement
/// threshold. In-flight gestures check their own button sets separately.
func guardTaskControl(checkPointer: Bool) throws {
    // The daemon's passive Escape monitor runs on this same run loop. Process
    // queued signals before another input, including during long press waits.
    drainRunLoop()
    try guardUserTakeover(mutating: checkPointer)
    if !checkPointer, lastAgentPostedPointer != nil { try guardPointerFree() }
    // The command already consumed any one-shot permission at admission.
    // Check for a new stop, denial or takeover without consuming a second grant.
    let path = agentControlPath()
    try guardGlobalAgentControl(localPath: path)
    switch loadAgentControlFile(path) {
    case .corrupt: throw agentControlUnreadable(path)
    case .valid(let record) where [.stopped, .denied, .takeover].contains(record.mode):
        if case .refuse(let code) = AgentControlCenterState.admit(mutation: true, record: record) {
            throw XErr(msg: agentAdmissionMessage(code), code: 6, policyCode: code)
        }
    default: break
    }
}

func guardGroundingDispatch(_ target: BGTarget, birth: String, origin: CGRect) throws {
    try verifyGroundingWindow(target, birth: birth, origin: origin)
    try guardUnlocked()
    try guardGuideSession("locate-click")
    try guardOngoingAgentMutation()
    try checkCommandDeadline()
    try guardQuickActionReview()
}

func guardQuickActionReview() throws {
    try checkQuickActionConnection()
    // Even with an open pipe, review time may have run out in AX traversal
    // or while the Mac was asleep. Recheck after all blocking guard work.
    if quickPipeActive && !QuickActionPolicy.permitsReviewStamp(
        envv(QuickActionPolicy.reviewStartVariable), now: QuickActionPolicy.continuousSeconds
    ) {
        try failPolicy("The Quick Actions review expired. Review the target again.",
                       code: 6, policy: "QUICK_ACTION_EXPIRED")
    }
}

/// Comparison only. This digest cannot authorize a press or restore a session.
private func groundingMatch(_ hit: GroundingPolicy.Candidate, target: BGTarget,
                            birth: String, origin: CGRect) throws -> String {
    let axTitle = target.axWin.flatMap { str($0, kAXTitleAttribute) } ?? ""
    let fields = [birth, String(target.pid), String(target.windowId), target.title, axTitle, activeLane,
                  commandFocusLock?.focusSession ?? "", target.locked ? "locked" : "direct",
                  String(Double(origin.minX)), String(Double(origin.minY)), String(Double(origin.width)),
                  String(Double(origin.height)), hit.role, hit.identifier, hit.text,
                  String(hit.x), String(hit.y), String(hit.w), String(hit.h)]
    return SHA256.hash(data: try JSONEncoder().encode(fields)).map { String(format: "%02x", $0) }.joined()
}

/// Offer a small set of discoverable native buttons. No snapshots, references
/// or reviews are created. A selection always starts a new exact lookup.
private func listGroundingButtons(_ target: BGTarget, birth: String, origin: CGRect) throws {
    guard target.axWin != nil else {
        try failPolicy("Cannot inspect the selected window.", code: 5, policy: "LOCATE_INCOMPLETE")
    }
    let controls = try groundingControls(target)
    var counts: [String: Int] = [:]
    func key(_ text: String) -> String { text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }
    for control in controls {
        let label = control.candidate.text
        if QuickActionPolicy.validLabel(label) { counts[key(label), default: 0] += 1 }
    }
    var titles = [String]()
    var inspected = 0
    var limited = false
    for control in controls {
        let hit = control.candidate
        guard hit.role == "AXButton", control.explicitlyEnabled, let element = control.element,
              !["AXCloseButton", "AXMinimizeButton", "AXZoomButton", "AXFullScreenButton"].contains(control.subrole ?? ""),
              QuickActionPolicy.validLabel(hit.text), counts[key(hit.text)] == 1,
              hit.centerX >= 0, hit.centerX < origin.width, hit.centerY >= 0, hit.centerY < origin.height else { continue }
        guard inspected < 24, titles.count < QuickActionPolicy.maxButtons else { limited = true; break }
        try checkCommandDeadline()
        try checkQuickActionConnection()
        inspected += 1
        if axActions(element).contains(kAXPressAction) { titles.append(hit.text) }
    }
    try verifyGroundingWindow(target, birth: birth, origin: origin)
    out(["ok": true, "schema": GroundingPolicy.schema, "pid": Int(target.pid), "windowId": Int(target.windowId),
         "source": "ax", "buttonLabels": titles, "resultLimitMayTruncate": limited])
}

func executeLocateCommand(click: Bool) throws {
    try checkQuickActionConnection()
    let text = option("--text") ?? option("--query")
    let title = option("--title")
    let role = option("--role")
    let identifier = option("--id")
    let containsFlag = flag("--contains")
    let exact = flag("--exact")
    let axOnly = flag("--ax-only")
    let point = !click && flag("--point")
    let buttons = !click && flag("--buttons")
    let expected = click ? option("--expect-match") : nil
    let windowTitle = option("--window-title")
    let windowID = try groundingWindowID(option("--window-id"))
    let appHint = option("--app") ?? explicitGlobalApp
    try rejectUnknownOptions(click ? "locate-click" : "locate")
    guard args.isEmpty, !(exact && containsFlag), !(unminimizeRestoreFlag && (!click || expected != nil)),
          !buttons || (!point && !exact && !containsFlag && text == nil && title == nil && role == nil && identifier == nil),
          expected.map(QuickActionPolicy.validMatch) ?? true else {
        try failPolicy("Invalid or conflicting locate options.", code: 4, policy: "ARGUMENT_ERROR")
    }
    let query = GroundingPolicy.Query(text: text, role: role, title: title, identifier: identifier,
                                      contains: containsFlag || (!click && !exact))
    if !buttons, case .failure(let error) = GroundingPolicy.admit(query) {
        try failPolicy("Invalid locate query.", code: 4, policy: error.rawValue)
    }
    if !bgMode {
        bgFront0 = frontPid()
        bgCur0 = cursorPos()
        bgBt0 = Date()
    }
    bgMode = true
    bgCaptureOnly = true
    bgAllowOffscreenAX = true
    if axOnly || buttons || expected != nil { try requirePermission(.accessibility) }
    let t = try groundingTarget(app: appHint, title: windowTitle, windowID: windowID)
    let birth = try groundingBirth(t)
    try withGroundingTransaction(t, click: click, birth: birth) {
        try withBackgroundWindowRestore(t) {
            let origin = bgLiveFrame(t)
            if buttons { return try listGroundingButtons(t, birth: birth, origin: origin) }
            let control = try locateControl(query: query, target: t, axOnly: axOnly || expected != nil)
            let hit = control.candidate
            try verifyGroundingWindow(t, birth: birth, origin: origin)
            let g = try bgGlobal(t, hit.centerX, hit.centerY)
            var match: String?
            if let el = control.element {
                guard sameWindow(el, t), let live = try groundedControl(el, origin: origin),
                      live.candidate == hit, live.explicitlyEnabled == control.explicitlyEnabled else { try groundingChanged() }
                if live.explicitlyEnabled && axActions(el).contains(kAXPressAction) {
                    match = try groundingMatch(hit, target: t, birth: birth, origin: origin)
                }
            }
            var receipt = hit.object
            receipt["ok"] = true
            receipt["schema"] = GroundingPolicy.schema
            receipt["global"] = ["x": g.x, "y": g.y]
            receipt["pid"] = Int(t.pid)
            receipt["windowId"] = Int(t.windowId)
            receipt["lane"] = activeLane
            receipt["canPress"] = match != nil
            if let match { receipt["match"] = match }
            if !click {
                if point {
                    let box = CGRect(x: origin.minX + hit.x, y: origin.minY + hit.y, width: hit.w, height: hit.h).intersection(origin)
                    guard !box.isNull, box.width > 0, box.height > 0 else { try groundingChanged() }
                    try verifyGroundingWindow(t, birth: birth, origin: origin)
                    let frame = CompactFrame(x: Int(box.minX), y: Int(box.minY), w: Int(box.width), h: Int(box.height))
                    receipt["pointed"] = showTargetMark(frame, circle: false, label: nil, holdMs: 3_500)
                }
                try verifyGroundingWindow(t, birth: birth, origin: origin)
                out(receipt)
                return
            }
            if let expected, match != expected { try groundingChanged() }
            let route: String
            let info: [String: Any]
            if let el = control.element {
                guard control.explicitlyEnabled else { try groundingChanged() }
                if expected != nil || axOnly || namedAgentSession != nil {
                    if let focus = commandFocusLock { try requireScopedPressCapability(el, target: t, session: focus) }
                    guard match != nil, sameWindow(el, t), axActions(el).contains(kAXPressAction),
                          let latest = try groundedControl(el, origin: origin),
                          latest.explicitlyEnabled, latest.candidate == hit else { try groundingChanged() }
                    try guardGroundingDispatch(t, birth: birth, origin: origin)
                    guard try performOptionalAXAction(kAXPressAction, on: el) else {
                        try failPolicy("AXPress unavailable.", code: 4, policy: "LOCATE_ACTION_UNAVAILABLE")
                    }
                    route = "ax-press"
                    info = [:]
                } else {
                    (route, info) = try backgroundClickElement(t, el, right: false, confirm: false) {
                        guard sameWindow(el, t), let current = try groundedControl(el, origin: origin),
                              current.explicitlyEnabled, current.candidate == hit else { try groundingChanged() }
                        try guardGroundingDispatch(t, birth: birth, origin: origin)
                    }
                }
            } else {
                guard !axOnly, expected == nil, namedAgentSession == nil else { try groundingChanged() }
                try guardGroundingDispatch(t, birth: birth, origin: origin)
                (route, info) = try bgClick(t, g, right: false, double: false, via: "auto") {
                    try guardGroundingDispatch(t, birth: birth, origin: origin)
                }
            }
            receipt["clicked"] = true
            receipt["windowBox"] = receipt["window"]
            receipt["route"] = route
            receipt["effectVerified"] = false
            receipt["matchChecked"] = expected != nil
            receipt["globalEventsCreated"] = globalEventsCreated
            receipt["globalEventsPosted"] = globalEventsPosted
            receipt.merge(info) { _, new in new }
            bgOut(t, route, receipt)
        }
    }
}
