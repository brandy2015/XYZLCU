import Foundation

/// A three-sample check of one field. Public results contain neither the
/// expected nor the actual text, their lengths, hashes or mismatch offsets.
public enum GuardedTextComparison {
    public static let maximumUnits = 65_536
    public static let sampleCount = 3

    public enum Failure: Error, Equatable {
        case invalidExpected
        case valueUnavailable
    }

    public enum Outcome: String, Equatable {
        case matched
        case different
        case unstable

        public var object: [String: Any] {
            ["schema": "xyzlcu-field-match-v1", "status": rawValue,
             "verified": self == .matched, "matches": self == .matched, "stable": self != .unstable,
             "samples": GuardedTextComparison.sampleCount, "comparison": "exact_utf16",
             "verificationScope": "field_value", "dispatched": false, "businessEffectVerified": false,
             "retrySafe": false]
        }
    }

    public static func accepts(_ value: String) -> Bool {
        value.utf16.prefix(maximumUnits + 1).count <= maximumUnits && !value.utf8.contains(0)
    }

    public static func compare(expected: String, read: (Int) throws -> String?) throws -> Outcome {
        guard accepts(expected) else { throw Failure.invalidExpected }
        var first: String?, stable = true
        for index in 0..<sampleCount {
            guard let actual = try read(index), accepts(actual) else { throw Failure.valueUnavailable }
            if let first {
                if !AXTextReadback.exact(actual, first) { stable = false }
            } else {
                first = actual
            }
        }
        guard stable else { return .unstable }
        return AXTextReadback.exact(first, expected) ? .matched : .different
    }
}

public struct GuardedTextRequest {
    public let ref: CompactElementRef
    public let expected: String

    public init?(ref: String, expected: String) {
        guard let parsed = CompactElementRef.parse(ref), parsed.generation != nil,
              GuardedTextComparison.accepts(expected) else { return nil }
        self.ref = parsed
        self.expected = expected
    }

    public init?(arguments: [String]) {
        guard arguments.count == 5, arguments[3] == "--" else { return nil }
        if arguments[0] == "--ref", arguments[2] == "--equals" {
            self.init(ref: arguments[1], expected: arguments[4])
        } else if arguments[0] == "--equals", arguments[1] == "--ref" {
            self.init(ref: arguments[2], expected: arguments[4])
        } else { return nil }
    }
}
