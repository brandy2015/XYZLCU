import Foundation
import Darwin
#if SWIFT_PACKAGE
import IdentityProof
#endif

private let journalLimit = 128

private func schedulerProcessStart(_ pid: Int32) -> String? {
    guard let (seconds, micros, uid) = try? NativeProcessIdentity.start(pid), uid == getuid() else { return nil }
    return "\(seconds).\(micros)"
}

private func schedulerIdentity(_ pid: Int32?, birth: String?) -> String {
    guard let pid, pid > 1, let birth else { return "notRecorded" }
    if let current = schedulerProcessStart(pid) { return current == birth ? "identityMatches" : "identityChanged" }
    if kill(pid, 0) != 0, errno == ESRCH { return "notPresentAtProbe" }
    return "unverifiable"
}

private func schedulerObservation(_ record: SchedulerJournalRecord) -> [String: Any] {
    ["supervisor": schedulerIdentity(record.supervisorPID, birth: record.supervisorProcessStart),
     "workers": record.tasks.map { ["id": $0.id, "identity": schedulerIdentity($0.workerPID, birth: $0.workerProcessStart)] },
     "identityOnly": true, "retrySafe": false]
}


private func journalDirectory() throws -> String {
    let root = NSHomeDirectory() + "/.xyzlcu"
    for path in [root, root + "/scheduler-history"] {
        if mkdir(path, 0o700) != 0, errno != EEXIST { try fail("Cannot create scheduler history directory.", code: 6) }
        var info = stat()
        guard lstat(path, &info) == 0, (info.st_mode & S_IFMT) == S_IFDIR,
              info.st_uid == getuid(), info.st_mode & 0o077 == 0 else {
            try fail("Scheduler history requires an owned private directory.", code: 6)
        }
    }
    return root + "/scheduler-history"
}

private func journalNames(_ directory: String) throws -> [String] {
    guard let dir = opendir(directory) else { try fail("Cannot enumerate scheduler history.", code: 6) }
    defer { closedir(dir) }
    var names: [String] = [], entries = 0
    while true {
        errno = 0
        guard let entry = readdir(dir) else {
            if errno != 0 { try fail("Incomplete scheduler history enumeration.", code: 6) }
            break
        }
        let name = withUnsafePointer(to: &entry.pointee.d_name) {
            $0.withMemoryRebound(to: CChar.self, capacity: Int(entry.pointee.d_namlen) + 1) {
                String(cString: $0)
            }
        }
        if name == "." || name == ".." { continue }
        entries += 1
        guard entries <= journalLimit * 2 else { try fail("Scheduler history directory exceeds enumeration budget.", code: 6) }
        guard name.hasSuffix(".json") else { continue }
        let id = String(name.dropLast(5))
        if AgentSessionPolicy.validName(id) { names.append(id) }
    }
    guard names.count <= journalLimit else { try fail("Scheduler history exceeds record limit.", code: 6) }
    return names.sorted()
}

private func journalPath(_ id: String, directory: String) throws -> String {
    guard AgentSessionPolicy.validName(id) else { try fail("Invalid batch ID.", code: 4) }
    return directory + "/" + id + ".json"
}

private func readJournal(_ id: String, directory: String) throws -> SchedulerJournalRecord {
    let path = try journalPath(id, directory: directory)
    let fd = open(path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
    guard fd >= 0 else { try fail("Scheduler record unavailable.", code: 4) }
    defer { close(fd) }
    var info = stat()
    guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
          info.st_uid == getuid(), info.st_nlink == 1, info.st_mode & 0o077 == 0,
          info.st_size > 0, info.st_size <= 65536 else { try fail("Invalid private scheduler record.", code: 6) }
    var data = Data(), buffer = [UInt8](repeating: 0, count: 8192)
    while true {
        let n = Darwin.read(fd, &buffer, buffer.count)
        if n < 0 && errno == EINTR { continue }
        guard n >= 0, n <= 65536 - data.count else { try fail("Incomplete scheduler record.", code: 6) }
        if n == 0 { break }
        data.append(buffer, count: n)
    }
    guard data.count == Int(info.st_size),
          let record = try? JSONDecoder().decode(SchedulerJournalRecord.self, from: data),
          record.batchID == id, record.isValid else {
        try fail("Invalid scheduler record schema.", code: 6)
    }
    return record
}

private func writeJournal(_ record: SchedulerJournalRecord, path: String) throws {
    guard record.isValid else { try fail("Invalid scheduler journal state; no further dispatch authorized.", code: 6) }
    try publishPrivateRecord(JSONEncoder().encode(record), to: path)
}

/// Journal contains metadata only: never argv text, field values, raw output
/// or credentials. The scheduler lease serializes writers and recovery.
final class SchedulerJournal {
    private let path: String
    private var record: SchedulerJournalRecord

    init(id: String, plan: SchedulerPlan, pids: [Int32], windows: [UInt32]) throws {
        let directory = try journalDirectory()
        path = try journalPath(id, directory: directory)
        var info = stat()
        guard lstat(path, &info) != 0, errno == ENOENT else {
            throw XErr(msg: "Batch ID already exists; no task sent.", code: 6, policyCode: "SCHEDULER_BATCH_EXISTS")
        }
        guard try journalNames(directory).count < journalLimit else { try fail("Scheduler history full; no task sent.", code: 6) }
        record = .init(batchID: id, supervisorPID: getpid(), plan: plan, pids: pids, windows: windows, now: Date(), supervisorProcessStart: schedulerProcessStart(getpid()))
        try writeJournal(record, path: path)
    }

    func transition(_ index: Int, state: String, workerPID: Int32? = nil) throws {
        record.tasks[index].state = state
        if let workerPID, record.tasks[index].workerPID == nil {
            record.tasks[index].workerPID = workerPID
            record.tasks[index].workerProcessStart = schedulerProcessStart(workerPID)
        }
        record.updatedAt = Date()
        try writeJournal(record, path: path)
    }

    func finish() throws {
        record.phase = "finished"; record.updatedAt = Date()
        try writeJournal(record, path: path)
    }
}

func runSchedulerHistory(_ argv: [String]) throws -> Int32 {
    guard namedAgentSession == nil, ProcessInfo.processInfo.environment["XYZLCU_SCHEDULED_SESSION"] == nil else {
        try fail("Scheduler history is a local supervisor command.", code: 4)
    }
    let directory = try journalDirectory()
    func object(_ record: SchedulerJournalRecord) throws -> Any {
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(record))
    }
    if argv == ["schedule-history"] {
        let records = try journalNames(directory).map { try readJournal($0, directory: directory) }
        let ordered = records.sorted { $0.createdAt == $1.createdAt ? $0.batchID < $1.batchID : $0.createdAt > $1.createdAt }
        out(["ok": true, "records": try ordered.map { try object($0) }])
        return 0
    }
    if argv.first == "schedule-watch" {
        guard argv.count == 4, argv[2] == "--timeout-ms",
              let ms = Int(argv[3]), (100...30_000).contains(ms),
              let start = SocketExchangeBudget.monotonicMilliseconds(),
              let deadline = CommandDeadline.make(now: start, timeout: ms) else {
            try fail("Expected schedule-watch BATCH_ID --timeout-ms 100...30000.", code: 4)
        }
        // NDJSON is a local read-only stream. Stop at terminal record or
        // monotonic timeout; timeout never authorizes replay or recovery.
        var previous: Data?
        while true {
            let record = try readJournal(argv[1], directory: directory)
            let observation = schedulerObservation(record)
            let tick = SocketExchangeBudget.monotonicMilliseconds() ?? deadline.milliseconds
            let reason: String? = record.phase != "active" ? "record_terminal" :
                tick >= deadline.milliseconds ? "watch_deadline" : nil
            var frame: [String: Any] = ["ok": true, "record": try object(record),
                                       "observation": observation, "livenessVerified": false]
            if let reason { frame["stopReason"] = reason }
            let encoded = try JSONSerialization.data(withJSONObject: frame, options: [.sortedKeys])
            if encoded != previous {
                var line = encoded
                line.append(10)
                try FileHandle.standardOutput.write(contentsOf: line)
                previous = encoded
            }
            if let reason { return reason == "watch_deadline" ? 75 : 0 }
            let remaining = max(0, deadline.milliseconds - tick)
            usleep(useconds_t(min(250, remaining) * 1_000))
        }
    }
    guard argv.count == 2, let verb = argv.first else { try fail("Expected schedule-status or schedule-recover with batch ID.", code: 4) }
    let id = argv[1]
    if verb == "schedule-status" {
        let record = try readJournal(id, directory: directory)
        out(["ok": true, "record": try object(record), "livenessVerified": false, "observation": schedulerObservation(record)])
        return 0
    }
    guard verb == "schedule-recover" else { try fail("Unknown scheduler history command.", code: 4) }
    let lease = try acquireSchedulerLease()
    defer { close(lease) }
    var record = try readJournal(id, directory: directory)
    record.recover(at: Date())
    try writeJournal(record, path: journalPath(id, directory: directory))
    out(["ok": true, "record": try object(record), "replayed": false])
    return 0
}
