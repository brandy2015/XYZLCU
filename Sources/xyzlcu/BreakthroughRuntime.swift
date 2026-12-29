import AppKit
import ApplicationServices
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// Runtime wiring for the 0.15.3-dev.1 breakthrough commands: Guide-mode file,
/// background restore, OCR / DOM / mobile dispatch, and Agent menu helpers.

var unminimizeRestoreFlag = false
var backgroundRestoreActive = false

func guideModePath() -> String { absorbedStateDir() + "/" + GuideModeState.fileName }

func loadGuideModeFile() throws -> Bool {
    do { return try AgentControlStorage.readGuideMode(at: guideModePath()) }
    catch {
        try failPolicy("Cannot verify Guide mode. Inspect its configuration before changing it.",
                       policy: "GUIDE_MODE_UNREADABLE")
    }
}

func saveGuideMode(_ enabled: Bool) throws {
    try FileManager.default.createDirectory(atPath: absorbedStateDir(), withIntermediateDirectories: true,
                                            attributes: [.posixPermissions: 0o700])
    let record = GuideModeState.Record(enabled: enabled, updatedAt: Int(Date().timeIntervalSince1970))
    let data = try JSONSerialization.data(withJSONObject: record.object, options: [.prettyPrinted, .sortedKeys])
    try AgentControlStorage.publishPrivateRecord(data, to: guideModePath(), beforeCommit: checkCommandDeadline)
}

func currentGuideMode() throws -> Bool {
    try GuideModeState.isEnabled(env: envv("XYZLCU_MODE"), fileEnabled: loadGuideModeFile())
}

func failPolicy(_ message: String, code: Int32 = 6, policy: String) throws -> Never {
    throw XErr(msg: message, code: code, policyCode: policy)
}

func windowIsMinimized(_ t: BGTarget) -> Bool {
    guard let w = t.axWin else { return false }
    return (attr(w, kAXMinimizedAttribute) as? Bool) == true
}

func setWindowMinimized(_ t: BGTarget, _ minimized: Bool) throws {
    guard let w = t.axWin else {
        try failPolicy("Cannot resolve the AX window for unminimize-restore", code: 4,
                       policy: BackgroundControlPolicy.Failure.restoreFailed.rawValue)
    }
    let value: CFBoolean = minimized ? kCFBooleanTrue : kCFBooleanFalse
    guard try optionalDeadlineAXSet(w, kAXMinimizedAttribute as CFString, value) else {
        try failPolicy(minimized ? "Could not re-minimize the target window" : "Could not restore the Dock-minimized window",
                       code: 4, policy: minimized
                       ? BackgroundControlPolicy.Failure.reminimizeFailed.rawValue
                       : BackgroundControlPolicy.Failure.restoreFailed.rawValue)
    }
    for _ in 0..<25 {
        let now = (attr(w, kAXMinimizedAttribute) as? Bool) ?? minimized
        if now == minimized { return }
        sleepMs(20)
    }
}

/// Temporarily restore a Dock-minimized window when `--unminimize-restore` is
/// set, run `body`, then re-minimize. Default policy still refuses minimized
/// windows. Named sessions keep the same restore gate.
func withBackgroundWindowRestore<T>(_ t: BGTarget, _ body: () throws -> T) throws -> T {
    let minimized = windowIsMinimized(t)
    switch BackgroundControlPolicy.planRestore(minimized: minimized, restoreRequested: unminimizeRestoreFlag) {
    case .failure(let error):
        try failPolicy("Dock-minimized windows stay refused unless --unminimize-restore is set",
                       code: 4, policy: error.rawValue)
    case .success(let plan):
        if plan.needsRestore {
            try setWindowMinimized(t, false)
            backgroundRestoreActive = true
        }
        defer {
            if plan.reMinimizeAfter {
                try? setWindowMinimized(t, true)
                backgroundRestoreActive = false
            }
        }
        return try body()
    }
}

func backgroundHasSelector() -> Bool {
    optionPeek("--role") != nil || optionPeek("--title") != nil || optionPeek("--id") != nil || optionPeek("--ref") != nil
}

func optionPeek(_ name: String) -> String? {
    guard let i = argumentOptionIndex(name), i + 1 < args.count else { return nil }
    return args[i + 1]
}

func resolveBackgroundSelector(_ t: BGTarget, role: String?, title: String?, identifier: String?,
                               ref: String?, index: Int, contains: Bool) throws -> AXUIElement {
    let wantedTitle = title ?? identifier
    let (el, _) = try inputTarget("pid:\(t.pid)", role: role, subrole: nil, title: wantedTitle,
                                  window: nil, index: index, contains: contains, ref: ref)
    guard sameWindow(el, t) else {
        try failPolicy("Background selector resolved outside the target window", code: 4,
                       policy: "FOCUS_SCOPE_REFUSED")
    }
    return el
}

func backgroundClickElement(_ t: BGTarget, _ el: AXUIElement, right: Bool, confirm: Bool,
                            beforeDispatch: () throws -> Void = {}) throws -> (String, [String: Any]) {
    let actions = axActions(el)
    let chosen = BackgroundControlPolicy.clickAction(right: right, confirm: confirm, actions: actions)
    var info: [String: Any] = ["element": describe(el), "actions": actions]
    try beforeDispatch()
    switch chosen {
    case .press:
        guard try performOptionalAXAction(kAXPressAction, on: el) else {
            try failPolicy("AXPress is unavailable on the resolved element", code: 4,
                           policy: BackgroundControlPolicy.Failure.actionUnavailable.rawValue)
        }
        return ("ax-press", info)
    case .showMenu:
        guard try performOptionalAXAction("AXShowMenu", on: el) else {
            try failPolicy("AXShowMenu is unavailable on the resolved element", code: 4,
                           policy: BackgroundControlPolicy.Failure.actionUnavailable.rawValue)
        }
        return ("ax-showmenu", info)
    case .confirm:
        guard try performOptionalAXAction("AXConfirm", on: el) else {
            try failPolicy("AXConfirm is unavailable on the resolved element", code: 4,
                           policy: BackgroundControlPolicy.Failure.actionUnavailable.rawValue)
        }
        return ("ax-confirm", info)
    case .unavailable:
        if namedAgentSession != nil || commandFocusLock != nil {
            try failPolicy("Named/focus sessions refuse PID fallback when the element has no AX action",
                           code: 4, policy: BackgroundControlPolicy.Failure.namedAXOnly.rawValue)
        }
        guard let rect = bgElementRect(el) else {
            try failPolicy("Resolved element has no frame and no AX click action", code: 4,
                           policy: BackgroundControlPolicy.Failure.actionUnavailable.rawValue)
        }
        let center = CGPoint(x: rect.midX, y: rect.midY)
        try pidMouse(t, center, right: right, double: false, beforeDispatch: beforeDispatch)
        info["at"] = ["x": Int(center.x - t.frame.minX), "y": Int(center.y - t.frame.minY)]
        info["note"] = "PID mouse events were posted without moving the shared pointer"
        return ("pid-mouse", info)
    }
}

func executeGuideModeCommand(_ argv: [String]) throws {
    let verb = argv.first ?? "status"
    switch verb {
    case "status":
        let enabled = try loadGuideModeFile()
        out([
            "ok": true,
            "schema": GuideModeState.schema,
            "enabled": GuideModeState.isEnabled(env: envv("XYZLCU_MODE"), fileEnabled: enabled),
            "env": envv("XYZLCU_MODE") as Any,
            "file": enabled,
        ])
    case "on", "off", "enable", "disable":
        // This explicit setting can repair an unreadable record. No other
        // operation guesses whether Guide mode should be enabled.
        guard argv.count == 1 else { try fail("guide-mode on|off") }
        guard let next = GuideModeState.apply(verb == "enable" ? "on" : (verb == "disable" ? "off" : verb),
                                              to: GuideModeState.Record(),
                                              now: Int(Date().timeIntervalSince1970)) else {
            try fail("guide-mode status|on|off")
        }
        try withAgentControlLock(at: globalAgentControlPath()) { try saveGuideMode(next.enabled) }
        out(["ok": true, "schema": GuideModeState.schema, "enabled": next.enabled])
    default:
        try fail("guide-mode status|on|off")
    }
}

func executeLoopResetCommand() throws {
    let next = try withAgentControlLock {
        try checkCommandDeadline()
        guard let record = AgentControlCenterState.apply("resume", to: readAgentControlRecord(),
                                                         now: Int(Date().timeIntervalSince1970)) else {
            try failPolicy("Cannot resume after reset.", policy: "AGENT_RESET_FAILED")
        }
        try writeAgentControlRecord(record, resetting: absorbedStateDir())
        noteTakeoverReset()
        return record
    }
    out(next.object)
}

func runProcess(_ executable: String, _ arguments: [String], timeout: TimeInterval = 15) throws -> (Int32, Data, Data) {
    let task = Process()
    if executable.hasPrefix("/") {
        task.executableURL = URL(fileURLWithPath: executable)
    } else {
        task.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        task.arguments = [executable] + arguments
        let pipeOut = Pipe(), pipeErr = Pipe()
        task.standardOutput = pipeOut
        task.standardError = pipeErr
        do { try task.run() } catch {
            try failPolicy("Cannot launch \(executable)", code: 4, policy: MobileControlPolicy.Failure.toolMissing.rawValue)
        }
        let deadline = Date().addingTimeInterval(timeout)
        while task.isRunning && Date() < deadline { sleepMs(20) }
        if task.isRunning { task.terminate(); try fail("\(executable) timed out", code: 75) }
        return (task.terminationStatus, pipeOut.fileHandleForReading.readDataToEndOfFile(),
                pipeErr.fileHandleForReading.readDataToEndOfFile())
    }
    task.arguments = arguments
    let pipeOut = Pipe(), pipeErr = Pipe()
    task.standardOutput = pipeOut
    task.standardError = pipeErr
    do { try task.run() } catch {
        try failPolicy("Cannot launch \(executable)", code: 4, policy: MobileControlPolicy.Failure.toolMissing.rawValue)
    }
    let deadline = Date().addingTimeInterval(timeout)
    while task.isRunning && Date() < deadline { sleepMs(20) }
    if task.isRunning { task.terminate(); try fail("\(executable) timed out", code: 75) }
    return (task.terminationStatus, pipeOut.fileHandleForReading.readDataToEndOfFile(),
            pipeErr.fileHandleForReading.readDataToEndOfFile())
}
