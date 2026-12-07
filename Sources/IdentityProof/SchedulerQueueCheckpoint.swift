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

    public mutating func add(id: String, digest: String) {
        rows.append(.init(id:id,digest:digest,state:"queued"))
    }

    public mutating func transition(_ id: String, to state: String) {
        if let index = rows.firstIndex(where: { $0.id == id }) { rows[index].state = state }
    }

    /// No stored payload and no automatic replay after restart.
    public mutating func recover() {
        for i in rows.indices {
            if rows[i].state == "queued" { rows[i].state = "awaiting_payload" }
            else if rows[i].state == "dequeued" { rows[i].state = "outcome_uncertain_interrupted" }
        }
    }
}
