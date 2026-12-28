import Foundation

/// Local sampling window for a single read-only request. The caller enforces
/// its existing command deadline independently, including during sleep.
public struct ObservationChangeWait: Sendable {
    public static let maximumMilliseconds = 2_000
    public static let intervalMilliseconds = 80
    public static let maximumSamples = 1 + maximumMilliseconds / intervalMilliseconds

    public enum Outcome: String, Sendable {
        case changed, elapsed, incomplete, sampleLimit = "sample_limit"
    }

    public enum Step: Equatable, Sendable {
        case pause(Int)
        case finish(Outcome)
    }

    public let requestedMilliseconds: Int
    private let start: Int64
    public private(set) var elapsedMilliseconds: Int64 = 0
    public private(set) var samples = 0
    public private(set) var outcome: Outcome?

    public init?(milliseconds: Int, start: Int64) {
        guard (1...Self.maximumMilliseconds).contains(milliseconds), start >= 0 else { return nil }
        self.requestedMilliseconds = milliseconds
        self.start = start
    }

    /// A nil sample is incomplete. A change only describes the sampled
    /// projection, never the underlying business operation.
    public mutating func record(at now: Int64, changed: Bool?) -> Step? {
        guard outcome == nil, now >= start, now - start >= elapsedMilliseconds else { return nil }
        elapsedMilliseconds = now - start
        samples += 1
        let result: Outcome
        if changed == nil { result = .incomplete }
        else if changed == true { result = .changed }
        else if elapsedMilliseconds >= requestedMilliseconds { result = .elapsed }
        else if samples >= Self.maximumSamples { result = .sampleLimit }
        else {
            let remaining = requestedMilliseconds - Int(elapsedMilliseconds)
            return .pause(min(remaining, Self.intervalMilliseconds))
        }
        outcome = result
        return .finish(result)
    }
}
