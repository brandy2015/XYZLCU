import Foundation

/// Two Escape presses inside a short window request a clean halt of later
/// dispatch. Already-posted actions stay uncertain and are never replayed.
public struct DoubleEscapeDetector: Equatable {
    public var windowMilliseconds: Int64
    public private(set) var lastEscapeMilliseconds: Int64?
    private var escapeHeld = false

    public init(windowMilliseconds: Int64 = 1_000) {
        self.windowMilliseconds = max(200, min(windowMilliseconds, 1_500))
        self.lastEscapeMilliseconds = nil
    }

    public mutating func noteEscape(at milliseconds: Int64) -> Bool {
        guard milliseconds >= 0 else { return false }
        if let previous = lastEscapeMilliseconds {
            // Ignore duplicate or out-of-order deliveries. A completed pair
            // must not also serve as the start of a second stop request.
            guard milliseconds > previous else { return false }
            if milliseconds - previous <= windowMilliseconds {
                lastEscapeMilliseconds = nil
                return true
            }
        }
        lastEscapeMilliseconds = milliseconds
        return false
    }

    /// A polling client must observe a release between two presses.
    public mutating func sampleEscape(isDown: Bool, at milliseconds: Int64) -> Bool {
        defer { escapeHeld = isDown }
        guard isDown && !escapeHeld else { return false }
        return noteEscape(at: milliseconds)
    }

    public mutating func reset() {
        lastEscapeMilliseconds = nil
        escapeHeld = false
    }
}

public enum EmergencyStopPolicy {
    public static let schema = "xyzlcu-emergency-stop-v1"

    /// A batch may skip ordinary command errors. Loss of permission, a
    /// locked screen, uncertain dispatch, policy refusal and deadlines are
    /// terminal even across the daemon boundary, which carries exit codes.
    public static func canContinue(after code: Int32, continueOnError: Bool) -> Bool {
        code == 0 || (continueOnError && (code == 1 || code == 4))
    }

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
