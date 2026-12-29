import AppKit
import Foundation
import Darwin
import ScreenCaptureKit
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// Runtime wiring for the absorbed-upgrade policies: overlay capture hiding,
/// user-takeover abort, loop breaker, latency telemetry, private capture,
/// session scope, guide session mode, and hybrid-route receipts.

func absorbedStateDir() -> String {
    NSHomeDirectory() + "/.xyzlcu"
}

func applyOverlayCaptureSharing(_ panel: NSPanel) {
    let include = OverlayCapturePolicy.includeInCapture(envv("XYZLCU_OVERLAY_IN_CAPTURE"))
    panel.sharingType = include ? .readOnly : .none
}

func isXYZLCUHelperProcess(_ pid: pid_t) -> Bool {
    let path = pathOf(pid)
    let selfPath = selfExecutablePath()
    return path == selfPath || path.hasSuffix("/xyzlcu-core") || path.hasSuffix("/xyzlcu")
}

/// Display/region ScreenCaptureKit filters must exclude XYZLCU helper windows.
/// `sharingType = .none` is kept as defense-in-depth; SCK can still capture
/// those windows on current macOS.
func displayCaptureFilter(display: SCDisplay, content: SCShareableContent) -> SCContentFilter {
    let include = OverlayCapturePolicy.includeInCapture(envv("XYZLCU_OVERLAY_IN_CAPTURE"))
    guard OverlayCapturePolicy.excludeHelperWindowsFromDisplayCapture(includeInCapture: include) else {
        return SCContentFilter(display: display, excludingWindows: [])
    }
    let apps = content.applications.filter { isXYZLCUHelperProcess($0.processID) }
    if !apps.isEmpty {
        return SCContentFilter(display: display, excludingApplications: apps, exceptingWindows: [])
    }
    let windows = content.windows.filter { window in
        guard let pid = window.owningApplication?.processID else { return false }
        return isXYZLCUHelperProcess(pid)
    }
    return SCContentFilter(display: display, excludingWindows: windows)
}

func stampPIDTarget(_ event: CGEvent?, pid: pid_t, windowId: CGWindowID?) {
    event?.setIntegerValueField(.eventTargetUnixProcessID, value: Int64(pid))
    if let windowId {
        event?.setIntegerValueField(.mouseEventWindowUnderMousePointer, value: Int64(windowId))
        event?.setIntegerValueField(.mouseEventWindowUnderMousePointerThatCanHandleThisEvent, value: Int64(windowId))
    }
}

// MARK: - Takeover / loop state

var commandPointerStart: CGPoint? = nil
// Commands and MCP batches are serial on the main thread. Receipts belong
// to one step. This anchor belongs to a single outer request, including
// nested local plan actions and MCP steps captured in this process.
var lastAgentPostedPointer: CGPoint? = nil
var inMCPPointerSequence = false
var agentMovedSharedPointer = false
var daemonEscapeDetector = DoubleEscapeDetector()
var daemonEscapeTap: CFMachPort? = nil

func takeoverPath() -> String { absorbedStateDir() + "/user-takeover.json" }
func loopBreakerPath() -> String { absorbedStateDir() + "/action-loop.json" }
func telemetryPath() -> String { absorbedStateDir() + "/latency.jsonl" }
func sessionScopePath() -> String { absorbedStateDir() + "/session-scope.json" }

private var pendingDaemonEscape = false
private var stopPublicationFailed = false

func noteTakeoverReset() {
    // A new pending double Esc still takes priority on the next checkpoint.
    stopPublicationFailed = false
}

func writeTakeoverFlag(reason: String) {
    let payload: [String: Any] = [
        "schema": UserTakeoverPolicy.schema,
        "reason": reason,
        "at": Date().timeIntervalSince1970,
    ]
    do {
        try FileManager.default.createDirectory(atPath: absorbedStateDir(), withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try publishPrivateRecord(JSONSerialization.data(withJSONObject: payload), to: takeoverPath())
    } catch {
        FileHandle.standardError.write(Data("Cannot publish the user takeover marker.\n".utf8))
    }
    do {
        // The user's stop is independent of the interrupted command's deadline.
        _ = try updateAgentControl("emergency-stop", checkDeadline: false)
        stopPublicationFailed = false
    } catch {
        // A busy or unwritable control path must never let this process
        // dispatch further actions after consuming a single marker.
        stopPublicationFailed = true
        do { try AgentControlStorage.latchStop(in: absorbedStateDir()) }
        catch { FileHandle.standardError.write(Data("Cannot persist a shared stop marker.\n".utf8)) }
        FileHandle.standardError.write(Data("Cannot persist emergency stop. Local dispatch blocked.\n".utf8))
    }
}

private func publishPendingEscape() {
    guard pendingDaemonEscape else { return }
    pendingDaemonEscape = false
    writeTakeoverFlag(reason: "double-escape")
}

func consumeTakeoverFlag() throws -> String? {
    let path = takeoverPath()
    let unreadable = XErr(msg: "Cannot validate the takeover marker. Inspect the stop state before resetting.",
                          code: 6, policyCode: "USER_TAKEOVER_UNREADABLE")
    let fd = open(path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
    guard fd >= 0 else {
        if errno == ENOENT { return nil }
        throw unreadable
    }
    let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    defer { file.closeFile() }
    var info = stat()
    guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG, info.st_uid == getuid(),
          info.st_nlink == 1, info.st_size > 0, info.st_size <= 8_192,
          let data = try? file.read(upToCount: 8_193), data.count == info.st_size,
          let reason = try? AgentControlStorage.takeoverReason(data)
    else { throw unreadable }
    if reason == "emergency-stop" {
        throw XErr(msg: "Emergency stop is latched. Use loop-reset after verifying the current state.",
                   code: 6, policyCode: "AGENT_EMERGENCY_STOP")
    }
    // If another request observed the same marker, both must still stop.
    // Do not intentionally consume a newer marker at the same path.
    var current = stat()
    if lstat(path, &current) == 0, current.st_ino == info.st_ino, current.st_dev == info.st_dev {
        guard unlink(path) == 0 || errno == ENOENT else { throw unreadable }
    }
    return reason
}

func loadLoopBreaker() -> ActionLoopBreaker {
    var breaker = ActionLoopBreaker()
    guard let data = FileManager.default.contents(atPath: loopBreakerPath()),
          let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return breaker }
    if let typed = obj["typed"] as? [String] {
        for text in typed { _ = breaker.admit(.init(kind: "type", text: text)) }
    }
    if let rows = obj["clicks"] as? [[String: Any]] {
        for row in rows {
            let kind = row["kind"] as? String ?? "click"
            let x = (row["x"] as? NSNumber)?.doubleValue
            let y = (row["y"] as? NSNumber)?.doubleValue
            _ = breaker.admit(.init(kind: kind, x: x, y: y))
        }
    }
    return breaker
}

func saveLoopBreaker(_ breaker: ActionLoopBreaker) {
    let clicks: [[String: Any]] = breaker.history.compactMap { action in
        guard let x = action.x, let y = action.y else { return nil }
        return ["kind": action.kind, "x": x, "y": y]
    }
    let payload: [String: Any] = ["typed": breaker.typedTexts, "clicks": clicks]
    try? FileManager.default.createDirectory(atPath: absorbedStateDir(), withIntermediateDirectories: true,
                                             attributes: [.posixPermissions: 0o700])
    if let data = try? JSONSerialization.data(withJSONObject: payload) {
        try? data.write(to: URL(fileURLWithPath: loopBreakerPath()), options: .atomic)
        chmod(loopBreakerPath(), 0o600)
    }
}

func loadSessionScope() throws -> SessionScopePolicy.Scope {
    do { return try AgentControlStorage.readSessionScope(at: sessionScopePath()) }
    catch {
        try failPolicy("Cannot verify the session scope. Inspect the configured applications and clipboard permissions.",
                       policy: "SESSION_SCOPE_UNREADABLE")
    }
}

func saveSessionScope(_ scope: SessionScopePolicy.Scope, clearingHistory: Bool = false) throws {
    try FileManager.default.createDirectory(atPath: absorbedStateDir(), withIntermediateDirectories: true,
                                            attributes: [.posixPermissions: 0o700])
    let data = try JSONSerialization.data(withJSONObject: SessionScopePolicy.jsonObject(scope),
                                          options: [.prettyPrinted, .sortedKeys])
    try AgentControlStorage.publishPrivateRecord(data, to: sessionScopePath()) {
        try checkCommandDeadline()
        guard clearingHistory else { return }
        // Stage the new scope before touching the history. A failed cleanup
        // must not relax the existing allowlist or remove a directory tree.
        guard unlink(loopBreakerPath()) == 0 || errno == ENOENT else {
            try failPolicy("Cannot clear loop history. Session scope unchanged.",
                           policy: "SESSION_HISTORY_RESET_FAILED")
        }
        try checkCommandDeadline()
    }
}

func currentPointerSample() -> UserTakeoverPolicy.Sample {
    let p = cursorPos()
    return .init(x: Double(p.x), y: Double(p.y))
}

func noteAgentPointer(_ point: CGPoint) {
    lastAgentPostedPointer = point
    agentMovedSharedPointer = true
}

func guardGuideSession(_ verb: String?, argv: [String] = []) throws {
    guard let verb else { return }
    let sub = argv.dropFirst().first { !$0.hasPrefix("-") }
    // Status, emergency stop and explicit repair must stay available even
    // when the Guide file cannot be read. Check only restricted commands.
    guard !GuideSessionPolicy.permits(command: verb, subcommand: sub, guideMode: true) else { return }
    if try currentGuideMode() {
        throw XErr(msg: "Guide mode refuses mutating commands. Use xyzlcu guide --ref #N to point.",
                   code: 6, policyCode: "GUIDE_REFUSES_MUTATION")
    }
}

func commandIsReadOnly(_ argv: [String]) -> Bool {
    guard let verb = commandVerb(argv) ?? argv.first else { return true }
    if readOnlyCommands.contains(verb) || verb == "ocr" || verb == "guide-mode" { return true }
    let sub = argv.dropFirst().first { !$0.hasPrefix("-") }
    if verb == "dom" { return GuideSessionPolicy.readOnlyDOM.contains(sub ?? "status") }
    if verb == "mobile" { return GuideSessionPolicy.readOnlyMobile.contains(sub ?? "devices") }
    if verb == "stream" { return ["status", "frame"].contains(sub ?? "status") }
    if verb == "speed" { return sub == nil || sub == "get" || sub == "status" }
    if verb == "status" { return true }
    return false
}

func guardSessionScope(bundleId: String?) throws {
    try guardSessionScope(bundleId: bundleId, scope: loadSessionScope())
}

func guardSessionScope(bundleId: String?, scope: SessionScopePolicy.Scope) throws {
    if case .failure(let error) = SessionScopePolicy.admitTarget(bundleId: bundleId, scope: scope) {
        throw XErr(msg: "Session scope refused app \(bundleId ?? "(unknown)")",
                   code: 6, policyCode: error.rawValue)
    }
}

func guardClipboardScope(write: Bool) throws {
    let strict = inputPolicy.strict && !inputPolicy.permitsGlobal
    if case .failure(let error) = SessionScopePolicy.admitClipboard(
        write: write, namedSession: namedAgentSession != nil, strictLock: strict,
        allowGlobal: allowGlobalInput, scope: try loadSessionScope()) {
        throw XErr(msg: "Clipboard route refused by session/lock policy",
                   code: 6, policyCode: error.rawValue)
    }
}

func guardUserTakeover(mutating: Bool) throws {
    publishPendingEscape()
    if stopPublicationFailed {
        // Repeat only the stop publication, never the interrupted action.
        do { _ = try updateAgentControl("emergency-stop", checkDeadline: false) }
        catch { try failPolicy("Cannot persist emergency stop. Dispatch blocked.", policy: "AGENT_EMERGENCY_STOP") }
        stopPublicationFailed = false
        throw XErr(msg: agentAdmissionMessage("AGENT_EMERGENCY_STOP"), code: 6, policyCode: "AGENT_EMERGENCY_STOP")
    }
    if let reason = try consumeTakeoverFlag() {
        throw XErr(msg: "User takeover (\(reason)); later dispatch refused. Already sent actions are not undone.",
                   code: 6, policyCode: reason == "double-escape" ? "USER_DOUBLE_ESCAPE" : "USER_MOUSE_OVERRIDE")
    }
    // A wait after a real shared move is part of the same gesture sequence.
    // Ordinary pointer movement during a pure AX/PID task stays independent.
    guard mutating || lastAgentPostedPointer != nil,
          UserTakeoverPolicy.isEnabled(envv("XYZLCU_TAKEOVER_GUARD")),
          let start = lastAgentPostedPointer ?? commandPointerStart else { return }
    let current = cursorPos()
    let threshold = UserTakeoverPolicy.mouseThreshold(envv("XYZLCU_TAKEOVER_PX"))
    let decision = UserTakeoverPolicy.evaluate(
        enabled: true, background: bgMode && lastAgentPostedPointer == nil,
        agentMovedPointer: lastAgentPostedPointer != nil,
        start: .init(x: Double(start.x), y: Double(start.y)),
        current: .init(x: Double(current.x), y: Double(current.y)),
        lastAgent: lastAgentPostedPointer.map { .init(x: Double($0.x), y: Double($0.y)) },
        threshold: threshold)
    if decision == .mouseOverride {
        writeTakeoverFlag(reason: "mouse-override")
        throw XErr(msg: "User mouse override (>\(Int(threshold)) px); later dispatch refused.",
                   code: 6, policyCode: "USER_MOUSE_OVERRIDE")
    }
}

/// Options of `TYP` that take a value; their values are not typed text.
private let loopTypeValuedOptions: Set<String> = [
    "--app", "--window", "--window-title", "--window-id", "--pid", "--via", "--role", "--subrole",
    "--title", "--id", "--ref", "--index", "--expect-front", "--delay", "--speed", "--hold", "--timeout",
]

/// Extracts the literal text of a `TYP` invocation, skipping option names and values.
func loopTypedText(_ argv: [String]) -> String {
    var tokens: [String] = []
    var i = 1
    while i < argv.count {
        let token = argv[i]
        if token == "--" { tokens.append(contentsOf: argv[(i + 1)...]); break }
        if token.hasPrefix("-"), token.count > 1, Double(token) == nil {
            i += loopTypeValuedOptions.contains(token) ? 2 : 1
            continue
        }
        tokens.append(token)
        i += 1
    }
    return tokens.joined(separator: " ")
}

/// Action admitted by the loop breaker for the current command. It is only
/// written to the persisted history after the command actually succeeds, so
/// refused attempts (lock, global-input, permission refusals) never count.
var pendingLoopAction: ActionLoopBreaker.Action? = nil

func guardActionLoop(verb: String, argv: [String]) throws {
    pendingLoopAction = nil
    guard ActionLoopBreaker.isEnabled(envv("XYZLCU_LOOP_BREAKER")) else { return }
    let mutating: Set<String> = ["click", "click-el", "type", "key", "act"]
    guard mutating.contains(verb) else { return }
    var breaker = loadLoopBreaker()
    let action: ActionLoopBreaker.Action
    if verb == "type" {
        let text = loopTypedText(argv)
        guard !text.isEmpty else { return }
        action = .init(kind: "type", text: text)
    } else if verb == "click" {
        let nums = argv.dropFirst().compactMap { Double($0) }
        guard nums.count >= 2 else { return }
        action = .init(kind: argv.contains("--double") ? "double_click" : (argv.contains("--right") ? "right_click" : "click"),
                       x: nums[0], y: nums[1])
    } else {
        // click-el / act are semantic AX actions. Do not key the loop breaker
        // on the shared cursor, which named sessions never move.
        return
    }
    let verdict = breaker.admit(action)
    if verdict != .allow {
        throw XErr(msg: "Duplicate-action loop breaker stopped further dispatch (\(verdict.rawValue)).",
                   code: 6, policyCode: verdict.rawValue)
    }
    pendingLoopAction = action
}

/// Persists the admitted action once the command completed successfully.
func commitActionLoop() {
    guard let action = pendingLoopAction else { return }
    pendingLoopAction = nil
    var breaker = loadLoopBreaker()
    _ = breaker.admit(action)
    saveLoopBreaker(breaker)
}

func appendLatencySample(_ sample: LatencyTelemetry.Sample) {
    try? FileManager.default.createDirectory(atPath: absorbedStateDir(), withIntermediateDirectories: true,
                                             attributes: [.posixPermissions: 0o700])
    guard let data = try? JSONSerialization.data(withJSONObject: LatencyTelemetry.jsonObject(sample)),
          var line = String(data: data, encoding: .utf8) else { return }
    line += "\n"
    let path = telemetryPath()
    // O_APPEND keeps concurrent writers from overwriting each other; the same
    // exclusive flock guards the size check and trim below.
    let fd = open(path, O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC, 0o600)
    guard fd >= 0 else { return }
    _ = flock(fd, LOCK_EX)
    let bytes = Array(line.utf8)
    bytes.withUnsafeBufferPointer { buffer in
        var offset = 0
        while offset < buffer.count {
            let n = write(fd, buffer.baseAddress! + offset, buffer.count - offset)
            if n <= 0 { break }
            offset += n
        }
    }
    var st = stat()
    let overBudget = fstat(fd, &st) == 0 && Int64(st.st_size) > Int64(CacheCleanupPolicy.maxLatencyBytes)
    _ = flock(fd, LOCK_UN)
    close(fd)
    chmod(path, 0o600)
    // Bound the log: once it passes 512 KB, atomically keep only the newest 1000 samples.
    if overBudget { CacheCleanupPolicy.trimLatencyIfNeeded(directory: absorbedStateDir()) }
}

func executeBenchCommand(_ argv: [String]) throws {
    var runs = 8
    if let i = argv.firstIndex(of: "--runs"), i + 1 < argv.count, let n = Int(argv[i + 1]) {
        runs = min(50, max(1, n))
    }
    var samples: [LatencyTelemetry.Sample] = []
    for i in 0..<runs {
        let t0 = ProcessInfo.processInfo.systemUptime
        _ = OverlayCapturePolicy.includeInCapture(nil)
        let t1 = ProcessInfo.processInfo.systemUptime
        _ = HybridRoutePolicy.plan(.init(namedSession: false, background: true, strictLock: true, via: "auto"))
        let t2 = ProcessInfo.processInfo.systemUptime
        var breaker = ActionLoopBreaker()
        _ = breaker.admit(.init(kind: "click", x: Double(i), y: 1))
        let t3 = ProcessInfo.processInfo.systemUptime
        _ = UserTakeoverPolicy.mouseMovedBeyond(fromX: 0, fromY: 0, toX: 1, toY: 1)
        let t4 = ProcessInfo.processInfo.systemUptime
        samples.append(.init(command: "policy",
                             observeMs: (t1 - t0) * 1000,
                             transportMs: (t2 - t1) * 1000,
                             dispatchMs: (t3 - t2) * 1000,
                             appResponseMs: (t4 - t3) * 1000,
                             verifyMs: 0,
                             totalMs: (t4 - t0) * 1000))
    }
    if let text = try? String(contentsOfFile: telemetryPath(), encoding: .utf8) {
        samples.append(contentsOf: LatencyTelemetry.parseJSONL(text).suffix(20))
    }
    let table = LatencyTelemetry.formatTable(samples)
    out([
        "ok": true,
        "schema": LatencyTelemetry.schema,
        "runs": runs,
        "table": table,
        "aggregate": [
            "count": LatencyTelemetry.aggregate(samples).count,
            "p50": LatencyTelemetry.aggregate(samples).p50,
            "p95": LatencyTelemetry.aggregate(samples).p95,
        ],
        "note": "Policy timings always run. Live GUI samples appear after commands have written ~/.xyzlcu/latency.jsonl.",
    ])
    emit(table)
}

func executeLatencyReplay(_ path: String?) throws {
    let file = path ?? telemetryPath()
    guard let text = try? String(contentsOfFile: file, encoding: .utf8) else {
        try fail("读不到延迟记录: \(file)。先运行若干命令或 xyzlcu bench。", code: 4)
    }
    let samples = LatencyTelemetry.parseJSONL(text)
    let table = LatencyTelemetry.formatTable(samples)
    out(["ok": true, "schema": LatencyTelemetry.schema, "path": file, "steps": samples.count, "table": table])
    emit(table)
}

func executeSessionScope(_ argv: [String]) throws {
    let verb = argv.first ?? "status"
    if verb == "status" {
        out(SessionScopePolicy.jsonObject(try loadSessionScope()).merging(["ok": true]) { _, new in new })
        return
    }
    let receipt: [String: Any] = try withAgentControlLock(at: globalAgentControlPath()) {
        if verb == "clear" {
            guard argv.count == 1 else { try fail("session-scope clear") }
            try saveSessionScope(.init(), clearingHistory: true)
            return ["ok": true, "cleared": true]
        }
        var scope = try loadSessionScope()
        switch verb {
        case "allow":
            let ids = Array(argv.dropFirst())
            guard !ids.isEmpty else { try fail("session-scope allow BUNDLE_ID...") }
            guard ids.allSatisfy(SessionScopePolicy.looksLikeBundleId) else {
                try failPolicy("Invalid application identifier.", code: 4,
                               policy: SessionScopePolicy.Failure.invalidBundle.rawValue)
            }
            switch SessionScopePolicy.normalize(scope.allowedBundleIds + ids) {
            case .failure(let error):
                throw XErr(msg: "session-scope refused: \(error.rawValue)", code: 4, policyCode: error.rawValue)
            case .success(let merged): scope.allowedBundleIds = merged
            }
        case "clipboard":
            guard argv.count == 2, ["on", "off"].contains(argv[1]) else { try fail("session-scope clipboard on|off") }
            let on = argv[1] == "on"
            scope.clipboardRead = on
            scope.clipboardWrite = on
        default:
            try fail("session-scope status|allow|clipboard|clear")
        }
        try saveSessionScope(scope)
        return SessionScopePolicy.jsonObject(scope).merging(["ok": true]) { _, new in new }
    }
    out(receipt)
}

func startDaemonSafetyMonitors() {
    guard daemonEscapeTap == nil else { return }
    let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
    let callback: CGEventTapCallBack = { _, type, event, _ in
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            daemonEscapeDetector.reset()
            if let tap = daemonEscapeTap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        guard type == .keyDown else { return Unmanaged.passUnretained(event) }
        let key = event.getIntegerValueField(.keyboardEventKeycode)
        guard key == 53 else { return Unmanaged.passUnretained(event) }
        if event.getIntegerValueField(.keyboardEventAutorepeat) != 0 {
            return Unmanaged.passUnretained(event)
        }
        // The main run loop may have been inside AX or a wait. Count when
        // the key was pressed, not when the queued callbacks were drained.
        let now = Int64(event.timestamp / 1_000_000)
        if daemonEscapeDetector.noteEscape(at: now), !pendingDaemonEscape {
            // The listen-only tap never waits on file IO or a process lock.
            // A running command also drains the flag at its next checkpoint.
            pendingDaemonEscape = true
            DispatchQueue.main.async { publishPendingEscape() }
        }
        return Unmanaged.passUnretained(event)
    }
    guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap,
                                      options: .listenOnly, eventsOfInterest: mask,
                                      callback: callback, userInfo: nil) else { return }
    daemonEscapeTap = tap
    let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
    CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
    CGEvent.tapEnable(tap: tap, enable: true)
}

func hybridReceiptForCurrentCommand(via: String, text: String?) -> [String: Any] {
    HybridRoutePolicy.receipt(.init(
        namedSession: namedAgentSession != nil,
        background: bgMode,
        strictLock: inputPolicy.strict,
        via: via,
        text: text,
        axWritable: true,
        clipboardAllowed: !inputPolicy.strict || allowGlobalInput))
}
