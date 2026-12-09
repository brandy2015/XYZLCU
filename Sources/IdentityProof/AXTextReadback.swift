import Foundation

/// Exact code-unit comparison and bounded stability evidence for a single
/// dispatched write. A rollback or unavailable sample never authorizes replay.
public struct AXTextReadback {
    public enum Progress: Equatable {
        case pending
        case verified
        case unstable
        case unavailable
    }

    private let expected: String
    private var matchingSamples = 0
    private var failure: Progress?

    public init(expected: String) {
        self.expected = expected
    }

    public static func exact(_ actual: String?, _ expected: String) -> Bool {
        actual.map { $0.utf16.elementsEqual(expected.utf16) } == true
    }

    public mutating func observe(_ actual: String?) -> Progress {
        if let failure { return failure }
        guard let actual else {
            failure = .unavailable
            return .unavailable
        }
        if Self.exact(actual, expected) {
            matchingSamples = min(matchingSamples + 1, 3)
            return matchingSamples == 3 ? .verified : .pending
        }
        if matchingSamples > 0 {
            failure = .unstable
            return .unstable
        }
        return .pending
    }
}
