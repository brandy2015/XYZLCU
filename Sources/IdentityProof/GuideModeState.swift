import Foundation

/// Account-wide Guide mode file used by the Agent menu-bar toggle. The
/// environment variable `XYZLCU_MODE=guide` still wins for a single process.
public enum GuideModeState {
    public static let schema = "xyzlcu-guide-mode-v1"
    public static let fileName = "guide-mode.json"

    public struct Record: Equatable, Sendable {
        public var enabled: Bool
        public var updatedAt: Int
        public init(enabled: Bool = false, updatedAt: Int = 0) {
            self.enabled = enabled
            self.updatedAt = updatedAt
        }
        public var object: [String: Any] {
            ["schema": GuideModeState.schema, "enabled": enabled, "updatedAt": updatedAt]
        }
    }

    public static func parse(_ object: [String: Any]) -> Record? {
        guard object["schema"] as? String == schema else { return nil }
        return Record(enabled: object["enabled"] as? Bool ?? false,
                      updatedAt: object["updatedAt"] as? Int ?? 0)
    }

    public static func isEnabled(env: String?, fileEnabled: Bool) -> Bool {
        GuideSessionPolicy.isGuideMode(env) || fileEnabled
    }

    public static func apply(_ command: String, to record: Record, now: Int) -> Record? {
        var next = record
        next.updatedAt = now
        switch command {
        case "on", "enable", "guide":
            next.enabled = true
            return next
        case "off", "disable", "live":
            next.enabled = false
            return next
        default:
            return nil
        }
    }
}
