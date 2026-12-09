import Foundation

public struct SchedulerQueueCheckpoint: Codable {
    public struct Row: Codable {
        public let id: String
        public let digest: String
        public var state: String
    }
    public let schema: Int
    public var rows: [Row]

    public init() { schema = 1; rows = [] }

    public var isValid: Bool {
        let allowed: Set<String> = ["queued","awaiting_payload","dequeued","completed","failed_or_uncertain",
            "batch_error","queue_deadline","not_started_cancelled","not_started_discarded","outcome_uncertain_interrupted"]
        return schema == 1 && rows.count <= SchedulerStreamPolicy.submissionLimit &&
            Set(rows.map(\.id)).count == rows.count &&
            rows.filter { ["queued","awaiting_payload"].contains($0.state) }.count <= SchedulerStreamPolicy.queueLimit &&
            rows.filter { $0.state == "dequeued" }.count <= 1 &&
            rows.allSatisfy {
                AgentSessionPolicy.validName($0.id) && allowed.contains($0.state) &&
                $0.digest.utf8.count == 64 && $0.digest.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
            }
    }

    /// Terminal and uncertain outcomes never return to the waiting queue.
    private static func permitsTransition(from: String, to: String) -> Bool {
        switch from {
        case "queued":
            return ["awaiting_payload", "dequeued", "not_started_cancelled", "not_started_discarded"].contains(to)
        case "awaiting_payload":
            return ["queued", "not_started_cancelled", "not_started_discarded"].contains(to)
        case "dequeued":
            return ["completed", "failed_or_uncertain", "batch_error", "queue_deadline", "outcome_uncertain_interrupted"].contains(to)
        default:
            return false
        }
    }

    /// Validate a proposed persisted revision independently of the edit API.
    /// Preserve FIFO order, existing IDs and digests. Never remove a record.
    public func permitsSuccessor(_ next: Self) -> Bool {
        guard isValid, next.isValid,
              next.rows.count >= rows.count,
              next.rows.count - rows.count <= 1 else { return false }
        for (old, new) in zip(rows, next.rows) {
            guard old.id == new.id, old.digest == new.digest,
                  old.state == new.state || Self.permitsTransition(from: old.state, to: new.state)
            else { return false }
        }
        if next.rows.count > rows.count {
            // A new admission is one append, never a rewrite of existing work.
            return next.rows.last?.state == "queued" &&
                zip(rows, next.rows).allSatisfy { $0.0.state == $0.1.state }
        }
        return true
    }

    @discardableResult
    public mutating func add(id: String, digest: String) -> Bool {
        var next = self
        next.rows.append(.init(id: id, digest: digest, state: "queued"))
        guard permitsSuccessor(next) else { return false }
        self = next
        return true
    }

    @discardableResult
    public mutating func transition(_ id: String, to state: String) -> Bool {
        guard let index = rows.firstIndex(where: { $0.id == id }),
              Self.permitsTransition(from: rows[index].state, to: state) else { return false }
        var next = self
        next.rows[index].state = state
        guard permitsSuccessor(next) else { return false }
        self = next
        return true
    }

    /// No stored payload and no automatic replay after restart.
    public mutating func recover() {
        for i in rows.indices {
            if rows[i].state == "queued" { rows[i].state = "awaiting_payload" }
            else if rows[i].state == "dequeued" { rows[i].state = "outcome_uncertain_interrupted" }
        }
    }
}
