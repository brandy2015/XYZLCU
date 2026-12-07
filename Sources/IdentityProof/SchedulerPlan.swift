import Foundation
import CoreFoundation

public struct ScheduledCommand: Equatable {
    public let id: String
    public let session: String
    public let argv: [String]
    public let priority: Int
    public let dependsOn: [String]
}

public struct SchedulerPlan {
    public static let inputLimit = 262_144
    public static let taskLimit = 32
    public static let outputLimit = 65_536
    public let tasks: [ScheduledCommand]
    public let slots: Int
    public let timeoutMs: Int
    public let adaptive: Bool
    public let batchID: String?
    public let interactionIntervalMs: Int

    public static func permits(_ argv: [String]) -> Bool {
        if ReadIsolationPolicy.accepts(argv) { return true }
        // First write route: exact named AX value replacement only. No
        // asynchronous press, event injection, file panels or clipboard.
        guard argv.first == "set-text", argv.count <= 16,
              argv.reduce(0, { $0 + $1.utf8.count }) <= 16_384,
              argv.allSatisfy({ !$0.utf8.contains(0) }),
              let delimiter = argv.firstIndex(of: "--"), delimiter == argv.count - 2,
              delimiter >= 3 else { return false }
        var seen = Set<String>(), i = 1
        while i < delimiter {
            let key = argv[i]
            guard ["--role", "--title", "--id", "--subrole", "--index"].contains(key),
                  seen.insert(key).inserted, i + 1 < delimiter,
                  !argv[i+1].isEmpty, !argv[i+1].hasPrefix("-") else { return false }
            i += 2
        }
        return !seen.isDisjoint(with: ["--title", "--id"]) &&
               !(seen.contains("--title") && seen.contains("--id"))
    }

    public static func parse(_ data: Data) -> SchedulerPlan? {
        guard data.count <= inputLimit,
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              Set(object.keys).isSubset(of: ["tasks", "slots", "timeout_ms", "resource_policy", "batch_id", "interaction_interval_ms"]),
              let rows = object["tasks"] as? [[String: Any]], (1...taskLimit).contains(rows.count) else { return nil }
        func integer(_ key: String, default value: Int, range: ClosedRange<Int>) -> Int? {
            guard let raw = object[key] else { return value }
            guard let n = raw as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(),
                  let i = Int(n.stringValue), range.contains(i) else { return nil }
            return i
        }
        guard let slots = integer("slots", default: 2, range: 1...4),
              let timeout = integer("timeout_ms", default: 30_000, range: 100...120_000),
              let interval = integer("interaction_interval_ms", default: 0, range: 0...5_000) else { return nil }
        var batchID: String?
        if let raw = object["batch_id"] {
            guard let id = raw as? String, AgentSessionPolicy.validName(id) else { return nil }
            batchID = id
        }
        var adaptive = false
        if let raw = object["resource_policy"] {
            guard let value = raw as? String, ["fixed", "adaptive"].contains(value) else { return nil }
            adaptive = value == "adaptive"
        }
        var ids = Set<String>(), tasks: [ScheduledCommand] = []
        for row in rows {
            guard Set(row.keys).isSubset(of: ["id", "session", "argv", "priority", "depends_on"]),
                  let id = row["id"] as? String, AgentSessionPolicy.validName(id),
                  ids.insert(id).inserted,
                  let session = row["session"] as? String, AgentSessionPolicy.validName(session),
                  let argv = row["argv"] as? [String], permits(argv) else { return nil }
            var priority = 0
            if let raw = row["priority"] {
                guard let n = raw as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(),
                      let value = Int(n.stringValue), (0...9).contains(value) else { return nil }
                priority = value
            }
            var dependencies: [String] = []
            if let raw = row["depends_on"] {
                guard let values = raw as? [String], values.count < taskLimit,
                      Set(values).count == values.count,
                      values.allSatisfy({ AgentSessionPolicy.validName($0) && $0 != id }) else { return nil }
                dependencies = values
            }
            tasks.append(.init(id: id, session: session, argv: argv, priority: priority, dependsOn: dependencies))
        }
        let plan = SchedulerPlan(tasks: tasks, slots: slots, timeoutMs: timeout, adaptive: adaptive, batchID: batchID, interactionIntervalMs: interval)
        guard plan.graph() != nil else { return nil }
        return plan
    }

    /// Include implicit application FIFO edges after actual PID binding.
    /// Explicit dependencies cannot reverse this order. Reject cycles before
    /// any dispatch, including cycles introduced by the implicit edges.
    public func graph(pids: [Int32]? = nil) -> SchedulerGraph? {
        if let pids, pids.count != tasks.count || pids.contains(where: { $0 <= 0 }) { return nil }
        let lookup = Dictionary(uniqueKeysWithValues: tasks.enumerated().map { ($0.element.id, $0.offset) })
        var explicit: [[Int]] = [], previous: [Int?] = []
        var last: [Int32: Int] = [:]
        for (index, task) in tasks.enumerated() {
            let dependencies = task.dependsOn.compactMap { lookup[$0] }
            guard dependencies.count == task.dependsOn.count else { return nil }
            explicit.append(dependencies)
            if let pids {
                previous.append(last.updateValue(index, forKey: pids[index]))
            } else { previous.append(nil) }
        }
        let graph = SchedulerGraph(priorities: tasks.map(\.priority), explicit: explicit, previous: previous)
        return graph.acyclic ? graph : nil
    }

    /// Retained for source compatibility with the dev.9 planner tests.
    public static func nextIndex(pids: [Int32], pending: [Int], active: Set<Int32>, blocked: Set<Int32>) -> Int? {
        pending.first { pids.indices.contains($0) && !active.contains(pids[$0]) && !blocked.contains(pids[$0]) }
    }
}

/// A bounded DAG with deterministic ready-queue selection. Indexes refer to
/// original plan order; higher priority wins only among ready tasks.
public struct SchedulerGraph {
    public let priorities: [Int]
    public let explicit: [[Int]]
    public let previous: [Int?]

    public func prerequisites(_ i: Int) -> Set<Int> {
        Set(explicit[i] + [previous[i]].compactMap { $0 })
    }

    public var acyclic: Bool {
        var completed = Set<Int>()
        while completed.count < priorities.count {
            guard let next = priorities.indices.first(where: {
                !completed.contains($0) && prerequisites($0).isSubset(of: completed)
            }) else { return false }
            completed.insert(next)
        }
        return true
    }

    public func nextReady(pending: [Int], completed: Set<Int>) -> Int? {
        pending.filter { prerequisites($0).isSubset(of: completed) }
            .sorted { priorities[$0] == priorities[$1] ? $0 < $1 : priorities[$0] > priorities[$1] }.first
    }

    /// Immediate failed parents; the supervisor repeats propagation until
    /// a fixed point so downstream tasks are never dispatched prematurely.
    public func failedParents(_ i: Int, failed: Set<Int>) -> [Int] {
        prerequisites(i).intersection(failed).sorted()
    }
}
