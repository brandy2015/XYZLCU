import Foundation

public struct AgentReadinessRow: Equatable {
    public var id: String
    public var english: String
    public var chinese: String
    public var status: String
    public var detail: String

    public init(id: String, english: String, chinese: String, status: String, detail: String) {
        self.id = id
        self.english = english
        self.chinese = chinese
        self.status = status
        self.detail = detail
    }

    public var bilingualTitle: String { chinese + " / " + english }
}

public enum AgentReadiness {
    public static let schema = "xyzlcu-agent-readiness-v1"

    public static func permissionRow(id: String, english: String, chinese: String, granted: Bool?) -> AgentReadinessRow {
        let status: String
        let detail: String
        if granted == true {
            status = "pass"
            detail = "Granted for this process. / 本进程已授权。"
        } else if granted == false {
            status = "fail"
            detail = "Not granted. Open System Settings and grant this Agent app. / 未授权。请在系统设置中为本 Agent 应用授权。"
        } else {
            status = "warn"
            detail = "Permission state is unknown. / 权限状态未知。"
        }
        return AgentReadinessRow(id: id, english: english, chinese: chinese, status: status, detail: detail)
    }

    public static func signingRow(kind: String, stable: Bool) -> AgentReadinessRow {
        if kind == "developer-id" {
            return AgentReadinessRow(id: "signing", english: "Signing identity", chinese: "签名身份",
                                     status: "pass",
                                     detail: "Developer ID Application signature. Upgrades keep the same identity, so TCC grants persist on every Mac. / Developer ID Application 正式签名，升级后身份不变，各台 Mac 的系统授权均可保留。")
        }
        if stable {
            return AgentReadinessRow(id: "signing", english: "Signing identity", chinese: "签名身份",
                                     status: "pass",
                                     detail: "Stable local identity (\(kind)). Rebuilds can keep TCC grants. / 稳定本地签名（\(kind)）。重新编译后授权可保留。")
        }
        if kind == "ad-hoc" || kind == "adhoc" {
            return AgentReadinessRow(id: "signing", english: "Signing identity", chinese: "签名身份",
                                     status: "warn",
                                     detail: "Ad-hoc signatures change every rebuild and drop TCC grants. Use the stable local identity helper. / 每次 ad-hoc 重签都会更换身份并丢失授权。请使用稳定本地签名脚本。")
        }
        return AgentReadinessRow(id: "signing", english: "Signing identity", chinese: "签名身份",
                                 status: kind.isEmpty ? "warn" : "pass",
                                 detail: kind.isEmpty ? "Signing identity was not reported. / 未报告签名身份。" : "Signing identity: \(kind).")
    }

    /// Parse a `doctor --mcp` JSON object into bilingual readiness rows.
    /// Missing layers stay warnings; they never invent a pass.
    public static func doctorRows(from report: [String: Any]?) -> [AgentReadinessRow] {
        guard let report else {
            return [AgentReadinessRow(id: "mcp", english: "MCP / Tunnel readiness", chinese: "MCP / 隧道就绪",
                                      status: "warn",
                                      detail: "doctor --mcp did not return a report. / doctor --mcp 未返回报告。")]
        }
        let layers = report["layers"] as? [String: Any] ?? [:]
        let binary = layers["binary"] as? [String: Any]
        let mcp = layers["mcp"] as? [String: Any]
        let tool = layers["tool"] as? [String: Any]
        let registration = layers["registration"] as? [String: Any]
        return [
            layerRow(id: "binary", english: "Core binary", chinese: "核心程序", layer: binary),
            layerRow(id: "mcp", english: "MCP stdio handshake", chinese: "MCP stdio 握手", layer: mcp),
            layerRow(id: "focus_status", english: "Read-only focus_status", chinese: "只读 focus_status", layer: tool),
            registrationRow(registration),
        ]
    }

    public static func assemble(accessibility: Bool?, screenRecording: Bool?, signingKind: String,
                                stableSigning: Bool, doctor: [String: Any]?) -> [String: Any] {
        var rows = [
            permissionRow(id: "accessibility", english: "Accessibility", chinese: "辅助功能", granted: accessibility),
            permissionRow(id: "screenRecording", english: "Screen Recording", chinese: "屏幕录制", granted: screenRecording),
            signingRow(kind: signingKind, stable: stableSigning),
        ]
        rows.append(contentsOf: doctorRows(from: doctor))
        let blocking = rows.contains { $0.status == "fail" }
        return [
            "schema": schema,
            "ready": !blocking,
            "rows": rows.map { row -> [String: String] in
                ["id": row.id, "en": row.english, "zh": row.chinese, "status": row.status, "detail": row.detail]
            },
        ]
    }

    private static func layerRow(id: String, english: String, chinese: String, layer: [String: Any]?) -> AgentReadinessRow {
        guard let layer, let status = layer["status"] as? String else {
            return AgentReadinessRow(id: id, english: english, chinese: chinese, status: "warn",
                                     detail: "Layer missing from doctor report. / 诊断报告缺少该层。")
        }
        let detail = layer["detail"] as? String ?? ""
        return AgentReadinessRow(id: id, english: english, chinese: chinese, status: status, detail: detail)
    }

    private static func registrationRow(_ layer: [String: Any]?) -> AgentReadinessRow {
        guard let layer, let status = layer["status"] as? String else {
            return AgentReadinessRow(id: "registration", english: "MCP client registration", chinese: "MCP 客户端注册",
                                     status: "warn", detail: "Registration layer missing. / 缺少注册诊断。")
        }
        let detail = (layer["detail"] as? String ?? "") + " ChatGPT Instant/High needs a Secure MCP Tunnel. / ChatGPT Instant/High 需要 Secure MCP Tunnel。"
        return AgentReadinessRow(id: "registration", english: "MCP / Tunnel readiness", chinese: "MCP / 隧道就绪",
                                 status: status, detail: detail)
    }
}
