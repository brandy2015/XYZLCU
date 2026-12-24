import Foundation

/// Two Escape presses inside a short window request a clean halt of later
/// dispatch. Already-posted actions stay uncertain and are never replayed.
public struct DoubleEscapeDetector: Equatable {
    public var windowMilliseconds: Int64
    public private(set) var lastEscapeMilliseconds: Int64?

    public init(windowMilliseconds: Int64 = 600) {
        self.windowMilliseconds = max(200, min(windowMilliseconds, 1_500))
        self.lastEscapeMilliseconds = nil
    }

    public mutating func noteEscape(at milliseconds: Int64) -> Bool {
        defer { lastEscapeMilliseconds = milliseconds }
        guard let previous = lastEscapeMilliseconds else { return false }
        let delta = milliseconds - previous
        return delta >= 0 && delta <= windowMilliseconds
    }

    public mutating func reset() {
        lastEscapeMilliseconds = nil
    }
}

public enum EmergencyStopPolicy {
    public static let schema = "xyzlcu-emergency-stop-v1"

    public static func receipt(triggeredBy: String, haltedSubsequent: Bool) -> [String: Any] {
        [
            "schema": schema,
            "stopped": true,
            "triggeredBy": triggeredBy,
            "haltedSubsequent": haltedSubsequent,
            "rolledBack": false,
            "replay": false,
            "detail": "Emergency stop refuses later dispatch. An action already sent to the target is not undone.",
        ]
    }
}
