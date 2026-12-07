import Foundation

public enum SchedulerStreamPolicy {
    public static let queueLimit = 8
    public static let submissionLimit = 128
    public static let queueTimeoutMs: Int64 = 120_000
}

public struct SchedulerStreamDecoder {
    public enum Event {
        case pending, frame(Data), oversized
    }
    private var buffer = Data()
    private var failed = false
    public init() {}
    public var isAtBoundary: Bool { !failed && buffer.isEmpty }

    /// Strict newline framing. Limit excludes the terminating newline.
    /// Oversized frames poison the stream; never execute a suffix.
    public mutating func feed(_ byte: UInt8) -> Event {
        guard !failed else { return .oversized }
        if byte == 10 {
            let frame = buffer
            buffer = Data()
            return .frame(frame)
        }
        guard buffer.count < SchedulerPlan.inputLimit else {
            failed = true
            buffer.removeAll(keepingCapacity:false)
            return .oversized
        }
        buffer.append(byte)
        return .pending
    }
}
