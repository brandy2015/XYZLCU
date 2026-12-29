import Foundation

/// User-facing Agent control modes. Default `open` preserves existing CLI/MCP
/// dispatch. Confirmation, denial, takeover and emergency stop only affect
/// later mutations. Sensitive field text is never stored here.
public enum AgentControlMode: String, Equatable {
    case open
    case confirm
    case denied
    case takeover
    case stopped
}

public struct AgentControlRecord: Equatable {
    public var schema: String
    public var mode: AgentControlMode
    public var allowOnce: Bool
    public var session: String
    public var windowID: Int?
    public var app: String
    public var lastAction: String
    public var lastResult: String
    public var lastRef: String
    public var updatedAt: Int
    /// Speed profile chosen in the Agent control center UI (normal / fast / turbo / instant / hyper).
    /// nil when the file has no (or an unknown) `speed` field: older files stay valid
    /// and speed resolution falls through to the default normal profile.
    public var speed: SpeedProfile?

    public init(schema: String = AgentControlCenterState.schema, mode: AgentControlMode = .open,
                allowOnce: Bool = false, session: String = "", windowID: Int? = nil, app: String = "",
                lastAction: String = "", lastResult: String = "", lastRef: String = "", updatedAt: Int = 0,
                speed: SpeedProfile? = nil) {
        self.schema = schema
        self.mode = mode
        self.allowOnce = allowOnce
        self.session = session
        self.windowID = windowID
        self.app = app
        self.lastAction = lastAction
        self.lastResult = lastResult
        self.lastRef = lastRef
        self.updatedAt = updatedAt
        self.speed = speed
    }

    public var object: [String: Any] {
        var result: [String: Any] = [
            "schema": schema,
            "mode": mode.rawValue,
            "allowOnce": allowOnce,
            "session": session,
            "app": app,
            "lastAction": lastAction,
            "lastResult": lastResult,
            "lastRef": lastRef,
            "updatedAt": updatedAt,
        ]
        if let windowID { result["windowId"] = windowID }
        // Only written once the UI (or agent-control speed) selected a profile, so
        // untouched files keep exactly their previous shape.
        if let speed { result["speed"] = speed.rawValue }
        return result
    }

    public static func parse(_ object: [String: Any]) -> AgentControlRecord? {
        guard object["schema"] as? String == AgentControlCenterState.schema,
              let modeRaw = object["mode"] as? String,
              let mode = AgentControlMode(rawValue: modeRaw) else { return nil }
        let allowOnce = object["allowOnce"] as? Bool ?? false
        return AgentControlRecord(
            mode: mode,
            allowOnce: allowOnce,
            session: clip(object["session"] as? String ?? "", 80),
            windowID: object["windowId"] as? Int,
            app: clip(object["app"] as? String ?? "", 80),
            lastAction: clip(object["lastAction"] as? String ?? "", 40),
            lastResult: clip(object["lastResult"] as? String ?? "", 80),
            lastRef: clip(object["lastRef"] as? String ?? "", 16),
            updatedAt: object["updatedAt"] as? Int ?? 0,
            speed: SpeedProfile.parse(object["speed"] as? String)
        )
    }

    private static func clip(_ text: String, _ limit: Int) -> String {
        String(text.prefix(limit))
    }
}

public enum AgentControlAdmission: Equatable {
    case allow
    case refuse(String)
}

public enum AgentControlCenterState {
    public static let schema = "xyzlcu-agent-control-v1"

    public static func apply(_ command: String, to record: AgentControlRecord, now: Int) -> AgentControlRecord? {
        var next = record
        next.updatedAt = now
        // A request for confirmation or a denial cannot implicitly undo
        // manual takeover or a stop. Only explicit recovery can do that.
        if (record.mode == .stopped || record.mode == .takeover),
           ["allow", "deny", "takeover", "confirm-on"].contains(command) {
            next.allowOnce = false
            return next
        }
        switch command {
        case "allow":
            next.mode = .confirm
            next.allowOnce = true
            return next
        case "deny":
            next.mode = .denied
            next.allowOnce = false
            return next
        case "takeover":
            next.mode = .takeover
            next.allowOnce = false
            return next
        case "stop", "emergency-stop":
            next.mode = .stopped
            next.allowOnce = false
            return next
        case "resume":
            next.mode = .open
            next.allowOnce = false
            return next
        case "confirm-on":
            next.mode = .confirm
            next.allowOnce = false
            return next
        default:
            return nil
        }
    }

    /// Menu command prefix used by the control center for the speed switch.
    public static let speedCommandPrefix = "speed-"

    /// The profile a `speed-normal|speed-fast|speed-turbo|speed-instant|speed-hyper` command selects, else nil.
    public static func speedSelection(_ command: String) -> SpeedProfile? {
        guard command.hasPrefix(speedCommandPrefix) else { return nil }
        return SpeedProfile.parse(String(command.dropFirst(speedCommandPrefix.count)))
    }

    /// Store the UI speed selection without touching the control mode or allow-once flag.
    public static func setSpeed(_ profile: SpeedProfile, in record: AgentControlRecord, now: Int) -> AgentControlRecord {
        var next = record
        next.speed = profile
        next.updatedAt = now
        return next
    }

    public static func admit(mutation: Bool, record: AgentControlRecord) -> AgentControlAdmission {
        if !mutation { return .allow }
        switch record.mode {
        case .open:
            return .allow
        case .confirm:
            return record.allowOnce ? .allow : .refuse("AGENT_CONFIRMATION_REQUIRED")
        case .denied:
            return .refuse("AGENT_DENIED")
        case .takeover:
            return .refuse("AGENT_TAKEOVER")
        case .stopped:
            return .refuse("AGENT_EMERGENCY_STOP")
        }
    }

    /// Consume a one-shot allow after a mutation is admitted.
    public static func consumeAllow(_ record: AgentControlRecord) -> AgentControlRecord {
        var next = record
        if next.mode == .confirm { next.allowOnce = false }
        return next
    }
}
