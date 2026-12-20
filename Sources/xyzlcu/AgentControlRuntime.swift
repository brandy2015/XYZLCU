import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

func agentControlPath() -> String {
    (socketPath() as NSString).deletingLastPathComponent + "/agent-control.json"
}

func agentStatusPath() -> String {
    (socketPath() as NSString).deletingLastPathComponent + "/agent-status.json"
}

func readAgentControlRecord() -> AgentControlRecord {
    let path = agentControlPath()
    guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
          data.count <= 8_192,
          let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let record = AgentControlRecord.parse(object) else {
        return AgentControlRecord()
    }
    return record
}

func writeAgentControlRecord(_ record: AgentControlRecord) throws {
    let data = try JSONSerialization.data(withJSONObject: record.object, options: [.sortedKeys])
    try FileManager.default.createDirectory(atPath: (agentControlPath() as NSString).deletingLastPathComponent,
                                            withIntermediateDirectories: true,
                                            attributes: [.posixPermissions: 0o700])
    try publishPrivateRecord(data, to: agentControlPath())
}

func publishAgentStatus(session: String, windowID: Int?, app: String, action: String, result: String, ref: String) {
    var record = readAgentControlRecord()
    record.session = String(session.prefix(80))
    record.windowID = windowID
    record.app = String(app.prefix(80))
    record.lastAction = String(action.prefix(40))
    record.lastResult = String(result.prefix(80))
    record.lastRef = String(ref.prefix(16))
    record.updatedAt = Int(Date().timeIntervalSince1970)
    try? writeAgentControlRecord(record)
    if let data = try? JSONSerialization.data(withJSONObject: record.object, options: [.sortedKeys, .prettyPrinted]) {
        try? publishPrivateRecord(data, to: agentStatusPath())
    }
}

var skipAgentAdmission = false

func guardAgentMutationAdmission() throws {
    if skipAgentAdmission { return }
    let record = readAgentControlRecord()
    switch AgentControlCenterState.admit(mutation: true, record: record) {
    case .allow:
        if record.mode == .confirm {
            try writeAgentControlRecord(AgentControlCenterState.consumeAllow(record))
        }
    case .refuse(let code):
        throw XErr(msg: agentAdmissionMessage(code), code: 6, policyCode: code)
    }
}

func agentAdmissionMessage(_ code: String) -> String {
    switch code {
    case "AGENT_CONFIRMATION_REQUIRED":
        return "Agent control center requires Allow before this mutation. / 操作中心要求先允许本次操作。"
    case "AGENT_DENIED":
        return "The user denied further agent actions. / 用户已拒绝后续操作。"
    case "AGENT_TAKEOVER":
        return "The user took over. Subsequent agent dispatch is halted. / 用户已接管，后续派发已停止。"
    case "AGENT_EMERGENCY_STOP":
        return "Emergency stop is active. Later dispatch is refused; an already sent action is not undone. / 紧急停止已生效。后续派发被拒绝；已发出的动作不会撤回。"
    default:
        return "Agent control refused this mutation."
    }
}

func executeAgentControl(_ argv: [String]) throws {
    let command = argv.first ?? "status"
    if command == "status" {
        guard argv.count == 1 else { try fail("agent-control status takes no extra arguments") }
        out(readAgentControlRecord().object)
        return
    }
    guard argv.count == 1, let next = AgentControlCenterState.apply(command, to: readAgentControlRecord(),
                                                                    now: Int(Date().timeIntervalSince1970)) else {
        try fail("agent-control accepts status|allow|deny|takeover|stop|emergency-stop|resume|confirm-on")
    }
    try writeAgentControlRecord(next)
    if command == "stop" || command == "emergency-stop" {
        out(EmergencyStopPolicy.receipt(triggeredBy: command, haltedSubsequent: true).merging(next.object) { _, new in new })
        return
    }
    out(next.object)
}
