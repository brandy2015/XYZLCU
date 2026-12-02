import AppKit
import ApplicationServices
import Foundation

enum MacPermission: String, CaseIterable {
    case accessibility
    case screenRecording = "screen-recording"
    case inputMonitoring = "input-monitoring"

    var field: String {
        switch self {
        case .accessibility: return "accessibility"
        case .screenRecording: return "screenRecording"
        case .inputMonitoring: return "inputMonitoring"
        }
    }

    var name: String {
        switch self {
        case .accessibility: return "辅助功能"
        case .screenRecording: return "屏幕录制"
        case .inputMonitoring: return "输入监控"
        }
    }

    var settingsPane: String {
        switch self {
        case .accessibility: return "Privacy_Accessibility"
        case .screenRecording: return "Privacy_ScreenCapture"
        case .inputMonitoring: return "Privacy_ListenEvent"
        }
    }

    var requestCommand: String { "xyzlcu request --permission \(rawValue)" }

    func settingsGuidance(host: String) -> String {
        let pane = self == .screenRecording ? "屏幕与系统音频录制（屏幕录制）" : name
        return "请在「系统设置 → 隐私与安全性 → \(pane)」中为「\(host)」开启权限。回到原会话复查。终端运行 xyzlcu check --permission \(rawValue)，MCP 调用 check（permission=\(rawValue)）。"
    }

    var granted: Bool {
        switch self {
        case .accessibility: return AXIsProcessTrusted()
        case .screenRecording: return CGPreflightScreenCaptureAccess()
        case .inputMonitoring: return CGPreflightListenEventAccess()
        }
    }

    func requestAccess() -> Bool {
        switch self {
        case .accessibility:
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            return AXIsProcessTrustedWithOptions(options)
        case .screenRecording: return CGRequestScreenCaptureAccess()
        case .inputMonitoring: return CGRequestListenEventAccess()
        }
    }
}

/// Legacy check and request responses report all three booleans. A scoped
/// read checks only the requested feature and never calls a request API.
func permissionRequestReport(_ selected: MacPermission?,
                             checking permissions: [MacPermission] = MacPermission.allCases,
                             backgroundHost: String? = nil,
                             preflight: (MacPermission) -> Bool = { $0.granted },
                             request: (MacPermission) -> Bool = { $0.requestAccess() }) -> [String: Any] {
    var report: [String: Any] = [:]
    var requested: [String] = []
    var commands: [String: String] = [:]
    var settings: [String: String] = [:]
    for permission in permissions {
        var granted = preflight(permission)
        if permission == selected && !granted {
            requested.append(permission.rawValue)
            granted = request(permission)
        }
        report[permission.field] = granted
        if !granted {
            if let backgroundHost { settings[permission.rawValue] = permission.settingsGuidance(host: backgroundHost) }
            else { commands[permission.rawValue] = permission.requestCommand }
        }
    }
    report["checkedPermissions"] = permissions.map(\.rawValue)
    report["requestedPermissions"] = requested
    report["requestCommands"] = commands
    if !settings.isEmpty { report["settingsGuidance"] = settings }
    return report
}

func permissionOption() throws -> MacPermission? {
    guard let value = option("--permission") else { return nil }
    guard let permission = MacPermission(rawValue: value) else {
        try fail("--permission: accessibility | screen-recording | input-monitoring")
    }
    return permission
}

func backgroundPermissionHost(_ responsible: [String: Any]) -> String? {
    // A separate request command would inherit a persisted lock even when the
    // current command explicitly bypassed it. Failed selections also keep a lock file.
    guard bgMode || FileManager.default.fileExists(atPath: lockPath()) else { return nil }
    return responsible["name"] as? String ?? "当前宿主"
}

func requirePermission(_ permission: MacPermission) throws {
    guard !permission.granted else { return }
    let info = responsibleProcessInfo()
    let host = info["name"] as? String ?? "当前宿主"
    let hint = backgroundPermissionHost(info).map { permission.settingsGuidance(host: $0) } ?? permission.requestCommand
    throw XErr(msg: "\(host) 缺少「\(permission.name)」权限。\(hint)", code: 2, hint: hint)
}
