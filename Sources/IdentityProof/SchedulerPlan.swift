import Foundation
import CoreFoundation

public struct ScheduledCommand: Equatable {
    public let id: String
    public let session: String
    public let argv: [String]
}

public struct SchedulerPlan {
    public static let inputLimit = 262_144
    public static let taskLimit = 32
    public static let outputLimit = 65_536
    public let tasks: [ScheduledCommand]
    public let slots: Int
    public let timeoutMs: Int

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
              Set(object.keys).isSubset(of: ["tasks", "slots", "timeout_ms"]),
              let rows = object["tasks"] as? [[String: Any]], (1...taskLimit).contains(rows.count) else { return nil }
        func integer(_ key: String, default value: Int, range: ClosedRange<Int>) -> Int? {
            guard let raw = object[key] else { return value }
            guard let n = raw as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(),
                  let i = Int(n.stringValue), range.contains(i) else { return nil }
            return i
        }
        guard let slots = integer("slots", default: 2, range: 1...4),
              let timeout = integer("timeout_ms", default: 30_000, range: 100...120_000) else { return nil }
        var ids = Set<String>(), tasks: [ScheduledCommand] = []
        for row in rows {
            guard Set(row.keys) == ["id", "session", "argv"],
                  let id = row["id"] as? String, AgentSessionPolicy.validName(id),
                  ids.insert(id).inserted,
                  let session = row["session"] as? String, AgentSessionPolicy.validName(session),
                  let argv = row["argv"] as? [String], permits(argv) else { return nil }
            tasks.append(.init(id: id, session: session, argv: argv))
        }
        return .init(tasks: tasks, slots: slots, timeoutMs: timeout)
    }

    /// The earliest pending entry for each available PID is eligible;
    /// disjoint applications can make progress without head-of-line blocking.
    public static func nextIndex(pids: [Int32], pending: [Int], active: Set<Int32>, blocked: Set<Int32>) -> Int? {
        pending.first { pids.indices.contains($0) && !active.contains(pids[$0]) && !blocked.contains(pids[$0]) }
    }
}
