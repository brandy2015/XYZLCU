import Foundation
import Darwin
#if SWIFT_PACKAGE
import IdentityProof
#endif

func agentControlPath() -> String {
    (socketPath() as NSString).deletingLastPathComponent + "/agent-control.json"
}

func agentStatusPath() -> String {
    (socketPath() as NSString).deletingLastPathComponent + "/agent-status.json"
}

/// The account-wide control file written by the control center for the default session.
func globalAgentControlPath() -> String {
    NSHomeDirectory() + "/.xyzlcu/agent-control.json"
}

enum AgentControlFileState {
    case missing
    case valid(AgentControlRecord)
    /// The file exists (or its presence cannot be ruled out) but cannot be
    /// trusted: unreadable, oversized, or not a valid control record.
    case corrupt
}

func loadAgentControlFile(_ path: String) -> AgentControlFileState {
    var info = stat()
    if lstat(path, &info) != 0 {
        return errno == ENOENT ? .missing : .corrupt
    }
    guard (info.st_mode & S_IFMT) == S_IFREG, info.st_size <= 8_192,
          let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
          data.count <= 8_192,
          let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let record = AgentControlRecord.parse(object) else {
        return .corrupt
    }
    return .valid(record)
}

/// Missing file means the default open state. A corrupt file is reported as
/// stopped so status never claims the agent is open when control is unreadable.
func readAgentControlRecord() -> AgentControlRecord {
    switch loadAgentControlFile(agentControlPath()) {
    case .missing: return AgentControlRecord()
    case .valid(let record): return record
    case .corrupt: return AgentControlRecord(mode: .stopped)
    }
}

/// Serialize read-modify-write of agent-control.json across processes with an
/// exclusive flock on the sibling agent-control.lock file.
func withAgentControlLock<T>(_ body: () throws -> T) throws -> T {
    let directory = (agentControlPath() as NSString).deletingLastPathComponent
    try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true,
                                            attributes: [.posixPermissions: 0o700])
    let fd = open(directory + "/agent-control.lock", O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, 0o600)
    guard fd >= 0 else {
        throw XErr(msg: "Cannot open the agent control lock.", code: 6, policyCode: "AGENT_CONTROL_LOCK_UNAVAILABLE")
    }
    defer { _ = flock(fd, LOCK_UN); close(fd) }
    while flock(fd, LOCK_EX) != 0 {
        guard errno == EINTR else {
            throw XErr(msg: "Cannot lock the agent control state.", code: 6, policyCode: "AGENT_CONTROL_LOCK_UNAVAILABLE")
        }
    }
    return try body()
}

func writeAgentControlRecord(_ record: AgentControlRecord) throws {
    let data = try JSONSerialization.data(withJSONObject: record.object, options: [.sortedKeys])
    try FileManager.default.createDirectory(atPath: (agentControlPath() as NSString).deletingLastPathComponent,
                                            withIntermediateDirectories: true,
                                            attributes: [.posixPermissions: 0o700])
    try publishPrivateRecord(data, to: agentControlPath())
}

func publishAgentStatus(session: String, windowID: Int?, app: String, action: String, result: String, ref: String) {
    var published: AgentControlRecord? = nil
    try? withAgentControlLock {
        var record: AgentControlRecord
        switch loadAgentControlFile(agentControlPath()) {
        case .missing: record = AgentControlRecord()
        case .valid(let existing): record = existing
        // Never replace an existing control file that cannot be read or parsed:
        // rewriting it as open would silently clear a stop, denial or takeover.
        case .corrupt: return
        }
        record.session = String(session.prefix(80))
        record.windowID = windowID
        record.app = String(app.prefix(80))
        record.lastAction = String(action.prefix(40))
        record.lastResult = String(result.prefix(80))
        record.lastRef = String(ref.prefix(16))
        record.updatedAt = Int(Date().timeIntervalSince1970)
        try writeAgentControlRecord(record)
        published = record
    }
    if let record = published,
       let data = try? JSONSerialization.data(withJSONObject: record.object, options: [.sortedKeys, .prettyPrinted]) {
        try? publishPrivateRecord(data, to: agentStatusPath())
    }
}

var skipAgentAdmission = false

func agentControlUnreadable(_ path: String) -> XErr {
    XErr(msg: "Agent control state at \(path) exists but cannot be read or parsed; mutations are refused until it is repaired or reset with agent-control resume. / 操作中心状态文件存在但无法读取或解析，已拒绝修改操作。",
         code: 6, policyCode: "AGENT_CONTROL_UNREADABLE")
}

/// Named sessions (and isolated custom sockets) keep their own control file.
/// The account-wide file still applies to them when it stops, denies, hands
/// over, or cannot be trusted, so a global emergency stop reaches every session.
func guardGlobalAgentControl(localPath: String) throws {
    let globalPath = globalAgentControlPath()
    let canonical: (String) -> String = { path in
        URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath().path
    }
    guard canonical(localPath) != canonical(globalPath) else { return }
    let named = namedAgentSession != nil
    let customSocket = ProcessInfo.processInfo.environment["XYZLCU_SOCKET"] != nil
    guard named || customSocket else { return }
    switch loadAgentControlFile(globalPath) {
    case .missing:
        return
    case .corrupt:
        throw agentControlUnreadable(globalPath)
    case .valid(let record):
        guard [.stopped, .denied, .takeover].contains(record.mode) else { return }
        if case .refuse(let code) = AgentControlCenterState.admit(mutation: true, record: record) {
            throw XErr(msg: agentAdmissionMessage(code), code: 6, policyCode: code)
        }
    }
}

func guardAgentMutationAdmission() throws {
    if skipAgentAdmission { return }
    try withAgentControlLock {
        let path = agentControlPath()
        let record: AgentControlRecord
        switch loadAgentControlFile(path) {
        case .missing: record = AgentControlRecord()
        case .valid(let existing): record = existing
        case .corrupt: throw agentControlUnreadable(path)
        }
        try guardGlobalAgentControl(localPath: path)
        switch AgentControlCenterState.admit(mutation: true, record: record) {
        case .allow:
            if record.mode == .confirm {
                try writeAgentControlRecord(AgentControlCenterState.consumeAllow(record))
            }
        case .refuse(let code):
            throw XErr(msg: agentAdmissionMessage(code), code: 6, policyCode: code)
        }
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

/// The speed profile selected in the XYZLCU Agent control center, read fresh for
/// every command from the account-wide ~/.xyzlcu/agent-control.json so a change in
/// the menu bar applies to the very next command, including inside the daemon.
/// A missing, corrupt, or field-less record yields nil (callers fall back to normal).
func agentControlUISpeed() -> SpeedProfile? {
    if case .valid(let record) = loadAgentControlFile(globalAgentControlPath()) { return record.speed }
    return nil
}

func agentControlStatusObject() -> [String: Any] {
    var object = readAgentControlRecord().object
    object["speed"] = (agentControlUISpeed() ?? .normal).rawValue
    return object
}

/// `agent-control speed <normal|fast|turbo|instant|hyper>` stores the UI speed switch in the
/// account-wide control file (the one the menu-bar app reads and writes).
func executeAgentControlSpeed(_ argv: [String]) throws {
    guard argv.count == 2, let profile = SpeedProfile.parse(argv[1]) else {
        try fail("agent-control speed requires one of \(SpeedProfile.names)")
    }
    let path = globalAgentControlPath()
    let directory = (path as NSString).deletingLastPathComponent
    try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true,
                                            attributes: [.posixPermissions: 0o700])
    let fd = open(directory + "/agent-control.lock", O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, 0o600)
    guard fd >= 0 else {
        throw XErr(msg: "Cannot open the agent control lock.", code: 6, policyCode: "AGENT_CONTROL_LOCK_UNAVAILABLE")
    }
    defer { _ = flock(fd, LOCK_UN); close(fd) }
    while flock(fd, LOCK_EX) != 0 {
        guard errno == EINTR else {
            throw XErr(msg: "Cannot lock the agent control state.", code: 6, policyCode: "AGENT_CONTROL_LOCK_UNAVAILABLE")
        }
    }
    var current: AgentControlRecord
    switch loadAgentControlFile(path) {
    case .missing: current = AgentControlRecord()
    case .valid(let record): current = record
    case .corrupt:
        // Same rule as status updates: never rewrite an unreadable control file as open.
        throw agentControlUnreadable(path)
    }
    let next = AgentControlCenterState.setSpeed(profile, in: current, now: Int(Date().timeIntervalSince1970))
    let data = try JSONSerialization.data(withJSONObject: next.object, options: [.sortedKeys])
    try publishPrivateRecord(data, to: path)
    var object = next.object
    object["speed"] = profile.rawValue
    out(object)
}

func executeAgentControl(_ argv: [String]) throws {
    let command = argv.first ?? "status"
    if command == "status" {
        guard argv.count <= 1 else { try fail("agent-control status takes no extra arguments") }
        out(agentControlStatusObject())
        return
    }
    if command == "speed" {
        try executeAgentControlSpeed(argv)
        return
    }
    try withAgentControlLock {
        // An explicit user command may replace a corrupt file (for example
        // resume or stop); status updates never do.
        let current = readAgentControlRecord()
        guard argv.count == 1, let next = AgentControlCenterState.apply(command, to: current,
                                                                        now: Int(Date().timeIntervalSince1970)) else {
            try fail("agent-control accepts status|allow|deny|takeover|stop|emergency-stop|resume|confirm-on|speed normal|fast|turbo|instant|hyper")
        }
        try writeAgentControlRecord(next)
        if command == "stop" || command == "emergency-stop" {
            out(EmergencyStopPolicy.receipt(triggeredBy: command, haltedSubsequent: true).merging(next.object) { _, new in new })
            return
        }
        out(next.object)
    }
}
