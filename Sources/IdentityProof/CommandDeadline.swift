import Foundation

/// A monotonic, cooperative budget. It never asserts that a dispatched
/// action was cancelled, and cannot interrupt a synchronous provider IPC.
public struct CommandDeadline: Equatable {
    public let milliseconds: Int64

    public init(milliseconds: Int64) {
        self.milliseconds = milliseconds
    }

    public static func make(now: Int64, timeout: Int, inherited: Int64? = nil) -> CommandDeadline? {
        guard now >= 0, (100...120_000).contains(timeout) else { return nil }
        let (end, overflow) = now.addingReportingOverflow(Int64(timeout))
        guard !overflow else { return nil }
        return .init(milliseconds: min(end, inherited ?? end))
    }

    public func remaining(at now: Int64) -> Int64 {
        guard now >= 0, milliseconds > now else { return 0 }
        return milliseconds - now
    }

    public func expired(at now: Int64) -> Bool { remaining(at: now) == 0 }
}
