import Foundation

/// Daemon state shown by the Agent control center menu.
public enum AgentDaemonDisplayState: String, Equatable, Sendable {
    case checking
    case running
    case restarting
    case stopped
}

/// Pure presentation helpers for the XYZLCU Agent menu-bar menu: status pill,
/// session badge, compact activity rows, speed hints and the app relaunch command.
/// Kept free of AppKit so they can be unit-tested.
public enum AgentControlMenuPresentation {
    /// Header pill: (text, tone) where tone is one of green / orange / red / gray.
    public enum Tone: String, Equatable, Sendable { case green, orange, red, gray }

    public static func daemonPill(_ state: AgentDaemonDisplayState, keepalive: Bool = true,
                                  agentGranted: Bool = true) -> (text: String, tone: Tone) {
        switch state {
        case .checking: return ("检查中", .gray)
        case .running: return ("运行中", .green)
        case .restarting: return ("重启中…", .orange)
        case .stopped:
            if keepalive && !agentGranted { return ("待启动", .gray) }
            return keepalive ? ("已停止", .red) : ("已停止", .gray)
        }
    }

    /// Short Chinese badge for the session control mode.
    public static func sessionBadge(mode: AgentControlMode, allowOnce: Bool) -> (text: String, tone: Tone) {
        switch mode {
        case .open: return ("开放", .green)
        case .confirm: return allowOnce ? ("已允许", .green) : ("待确认", .orange)
        case .denied: return ("已拒绝", .red)
        case .takeover: return ("接管", .orange)
        case .stopped: return ("已停", .red)
        }
    }

    public struct DetailRow: Equatable, Sendable {
        public var label: String
        public var value: String
        public init(label: String, value: String) { self.label = label; self.value = value }
    }

    /// True when the record carries no session, window, action or result.
    public static func isIdle(_ record: AgentControlRecord) -> Bool {
        record.session.isEmpty && record.app.isEmpty && record.windowID == nil
            && record.lastAction.isEmpty && record.lastResult.isEmpty
    }

    /// Compact rows for the fields that are set; empty when idle.
    public static func detailRows(_ record: AgentControlRecord) -> [DetailRow] {
        var rows: [DetailRow] = []
        if !record.session.isEmpty { rows.append(DetailRow(label: "会话", value: record.session)) }
        if !record.app.isEmpty || record.windowID != nil {
            let window = [record.app, record.windowID.map { "#\($0)" } ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
            rows.append(DetailRow(label: "窗口", value: window))
        }
        if !record.lastAction.isEmpty {
            let action = [record.lastAction, record.lastRef].filter { !$0.isEmpty }.joined(separator: " ")
            rows.append(DetailRow(label: "动作", value: action))
        }
        if !record.lastResult.isEmpty { rows.append(DetailRow(label: "结果", value: record.lastResult)) }
        return rows
    }

    public static let idleText = "当前空闲 · 等待任务"

    /// Menu order of the speed tiers.
    public static let speedOrder: [SpeedProfile] = [.normal, .fast, .turbo, .instant, .hyper]

    public static func speedTitle(_ profile: SpeedProfile) -> String {
        switch profile {
        case .normal: return "常规"
        case .fast: return "快速"
        case .turbo: return "极速"
        case .instant: return "瞬时"
        case .hyper: return "超瞬"
        }
    }

    /// One-line hint under the speed control.
    public static func speedHint(_ profile: SpeedProfile) -> String {
        switch profile {
        case .normal: return "常规 · 稳定节奏，便于观察"
        case .fast: return "快速 · 更快的输入与动画"
        case .turbo: return "极速 · 高频操作与低延迟"
        case .instant: return "瞬时 · 输入等待压到最短"
        case .hyper: return "超瞬 · 机器速度，零等待"
        }
    }

    /// Shell used to relaunch the app after it quits: waits briefly, then opens the bundle.
    public static let relaunchShell = "/bin/sh"
    public static func relaunchArguments(bundlePath: String) -> [String] {
        ["-c", "sleep 0.4; /usr/bin/open -n \"$1\"", "xyzlcu-agent-relaunch", bundlePath]
    }
}
