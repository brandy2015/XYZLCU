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
    }
    public let schema: Int
    public let batchID: String
    public let supervisorPID: Int32
    public let createdAt: Date
    public var updatedAt: Date
    public var phase: String
    public var tasks: [Task]

    public init(batchID: String, supervisorPID: Int32, plan: SchedulerPlan,
                pids: [Int32], windows: [UInt32], now: Date) {
        self.schema = 1; self.batchID = batchID; self.supervisorPID = supervisorPID
        createdAt = now; updatedAt = now; phase = "active"
        tasks = plan.tasks.enumerated().map { i, task in
            Task(id: task.id, session: task.session, command: task.argv.first ?? "",
                 targetPID: pids[i], windowID: windows[i], state: "queued")
        }
    }

    public var isValid: Bool {
        let nonterminal: Set<String> = ["queued", "dispatch_intent", "running"]
        let terminal: Set<String> = ["completed", "failed_or_uncertain", "not_started_deadline",
            "outcome_uncertain_deadline", "not_started_dependency_failed", "not_started_predecessor_failed",
            "not_started_launch_failed", "not_started_interrupted", "outcome_uncertain_interrupted"]
        guard schema == 1, AgentSessionPolicy.validName(batchID), supervisorPID > 0,
              ["active", "finished", "interrupted"].contains(phase),
              (1...SchedulerPlan.taskLimit).contains(tasks.count),
              Set(tasks.map(\.id)).count == tasks.count,
              createdAt.timeIntervalSinceReferenceDate.isFinite,
              updatedAt.timeIntervalSinceReferenceDate.isFinite else { return false }
        return tasks.allSatisfy { task in
            guard AgentSessionPolicy.validName(task.id), AgentSessionPolicy.validName(task.session),
                  ReadIsolationPolicy.commands.contains(task.command) || task.command == "set-text",
                  task.targetPID > 0, task.windowID > 0,
                  task.workerPID.map({ $0 > 0 }) ?? true else { return false }
            if nonterminal.contains(task.state) {
                return phase == "active" && (task.state == "running" ? task.workerPID != nil : task.workerPID == nil)
            }
            guard terminal.contains(task.state) else { return false }
            if ["completed", "failed_or_uncertain", "outcome_uncertain_deadline"].contains(task.state) {
                return task.workerPID != nil
            }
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
