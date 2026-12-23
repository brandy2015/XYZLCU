import Foundation

/// Physical user-takeover guard. A human mouse move beyond the threshold, or a
/// double Escape, refuses later dispatch. Already-posted actions stay uncertain.
public enum UserTakeoverPolicy {
    public static let schema = "xyzlcu-user-takeover-v1"
    public static let defaultMouseThresholdPx: Double = 30
    public static let minMouseThresholdPx: Double = 8
    public static let maxMouseThresholdPx: Double = 200

    public static func isEnabled(_ value: String?) -> Bool {
        guard let raw = value?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !raw.isEmpty else {
            return true
        }
        return !["0", "false", "off", "no", "disabled"].contains(raw)
    }

    public static func mouseThreshold(_ value: String?) -> Double {
        guard let raw = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              let n = Double(raw), n.isFinite else {
            return defaultMouseThresholdPx
        }
        return min(maxMouseThresholdPx, max(minMouseThresholdPx, n))
    }

    public static func distance(fromX: Double, fromY: Double, toX: Double, toY: Double) -> Double {
        hypot(toX - fromX, toY - fromY)
    }

    /// True when the pointer moved strictly more than `threshold` pixels.
    public static func mouseMovedBeyond(fromX: Double, fromY: Double, toX: Double, toY: Double,
                                        threshold: Double = defaultMouseThresholdPx) -> Bool {
        guard [fromX, fromY, toX, toY, threshold].allSatisfy(\.isFinite), threshold > 0 else { return false }
        return distance(fromX: fromX, fromY: fromY, toX: toX, toY: toY) > threshold
    }

    public struct Sample: Equatable, Sendable {
        public var x: Double
        public var y: Double
        public init(x: Double, y: Double) { self.x = x; self.y = y }
    }

    public enum Decision: String, Equatable, Sendable {
        case allow
        case mouseOverride = "USER_MOUSE_OVERRIDE"
        case doubleEscape = "USER_DOUBLE_ESCAPE"
        case disabled
    }

    /// Background / lock mode never moves the shared cursor, so any >threshold
    /// move from the command-start sample is a human takeover. Foreground
    /// commands compare against the last agent-posted pointer when present.
    public static func evaluate(enabled: Bool, background: Bool, agentMovedPointer: Bool,
                                start: Sample, current: Sample, lastAgent: Sample?,
                                threshold: Double = defaultMouseThresholdPx,
                                doubleEscape: Bool = false) -> Decision {
        if doubleEscape { return .doubleEscape }
        guard enabled else { return .disabled }
        let expected: Sample
        if background || !agentMovedPointer {
            expected = start
        } else {
            expected = lastAgent ?? start
        }
        if mouseMovedBeyond(fromX: expected.x, fromY: expected.y, toX: current.x, toY: current.y, threshold: threshold) {
            return .mouseOverride
        }
        return .allow
    }

    public static func receipt(decision: Decision, distance: Double?, threshold: Double) -> [String: Any] {
        [
            "schema": schema,
            "decision": decision.rawValue,
            "stopped": decision == .mouseOverride || decision == .doubleEscape,
            "distancePx": distance as Any,
            "thresholdPx": threshold,
            "rolledBack": false,
            "replay": false,
        ]
    }
}
