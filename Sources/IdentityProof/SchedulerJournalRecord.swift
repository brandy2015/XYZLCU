import Foundation

public struct SchedulerJournalRecord: Codable {
    public struct Task: Codable {
        public let id: String
        public let session: String
        public let command: String
        public let targetPID: Int32
        public let windowID: UInt32
        public var state: String
        public var workerPID: Int32?
        public var workerProcessStart: String?
    }
    public let schema: Int
    public let batchID: String
    public let supervisorPID: Int32
    public let supervisorProcessStart: String?
    public let createdAt: Date
    public var updatedAt: Date
    public var phase: String
    public let cancellationEnabled: Bool?
    public var cancelRequestedAt: Date?
    public var tasks: [Task]

    public init(batchID: String, supervisorPID: Int32, plan: SchedulerPlan,
                pids: [Int32], windows: [UInt32], now: Date, supervisorProcessStart: String? = nil, cancellationEnabled: Bool? = nil) {
        self.schema = 1; self.batchID = batchID; self.supervisorPID = supervisorPID
        self.supervisorProcessStart = supervisorProcessStart
        self.cancellationEnabled = cancellationEnabled
        createdAt = now; updatedAt = now; phase = "active"
        tasks = plan.tasks.enumerated().map { i, task in
            Task(id: task.id, session: task.session, command: task.argv.first ?? "",
                 targetPID: pids[i], windowID: windows[i], state: "queued")
        }
    }

    public static func validBirth(_ birth: String?) -> Bool {
        guard let birth else { return true } // old records have no identity proof
        let parts = birth.split(separator: ".", omittingEmptySubsequences: false)
        guard birth.utf8.count <= 32, parts.count == 2,
              parts.allSatisfy({ !$0.isEmpty && $0.utf8.allSatisfy { (48...57).contains($0) } }),
              let seconds = UInt64(parts[0]), seconds > 0,
              let micros = UInt64(parts[1]), micros < 1_000_000 else { return false }
        return true
    }

    public var isValid: Bool {
        let nonterminal: Set<String> = ["queued", "dispatch_intent", "running"]
        let terminal: Set<String> = ["completed", "failed_or_uncertain", "not_started_deadline",
            "outcome_uncertain_deadline", "not_started_dependency_failed", "not_started_predecessor_failed",
            "not_started_launch_failed", "not_started_interrupted", "outcome_uncertain_interrupted", "not_started_cancelled"]
        guard schema == 1, AgentSessionPolicy.validName(batchID), supervisorPID > 0, Self.validBirth(supervisorProcessStart),
              ["active", "finished", "interrupted"].contains(phase),
              (1...SchedulerPlan.taskLimit).contains(tasks.count),
              Set(tasks.map(\.id)).count == tasks.count,
              createdAt.timeIntervalSinceReferenceDate.isFinite,
              updatedAt.timeIntervalSinceReferenceDate.isFinite,
              cancelRequestedAt.map({ $0.timeIntervalSinceReferenceDate.isFinite }) ?? true,
              cancelRequestedAt == nil || cancellationEnabled == true else { return false }
        return tasks.allSatisfy { task in
            guard AgentSessionPolicy.validName(task.id), AgentSessionPolicy.validName(task.session),
                  ReadIsolationPolicy.commands.contains(task.command) || task.command == "set-text",
                  task.targetPID > 0, task.windowID > 0,
                  task.workerPID.map({ $0 > 0 }) ?? true,
                  Self.validBirth(task.workerProcessStart),
                  task.workerProcessStart == nil || task.workerPID != nil else { return false }
            if nonterminal.contains(task.state) {
                return phase == "active" && (task.state == "running" ? task.workerPID != nil : task.workerPID == nil)
            }
            guard terminal.contains(task.state) else { return false }
            if ["completed", "failed_or_uncertain", "outcome_uncertain_deadline"].contains(task.state) {
                return task.workerPID != nil
            }
            if task.state == "not_started_cancelled", cancelRequestedAt == nil { return false }
            if task.state.hasPrefix("not_started_") { return task.workerPID == nil }
            return true
        }
    }

    /// Only valid after exclusive scheduler admission is acquired.
    /// An intent may have crossed the spawn boundary; never mark it safe
    /// for retry. This method changes records, not external applications.
    public mutating func recover(at now: Date) {
        guard phase == "active" else { return }
        for i in tasks.indices {
            switch tasks[i].state {
            case "queued": tasks[i].state = "not_started_interrupted"
            case "dispatch_intent", "running": tasks[i].state = "outcome_uncertain_interrupted"
            default: break
            }
        }
        phase = "interrupted"; updatedAt = now
    }
}
