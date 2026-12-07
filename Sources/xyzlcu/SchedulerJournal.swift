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


private func journalDirectory(archive: Bool = false) throws -> String {
    let root = NSHomeDirectory() + "/.xyzlcu"
    let directory = root + (archive ? "/scheduler-archive" : "/scheduler-history")
    for path in [root, directory] {
        if mkdir(path, 0o700) != 0, errno != EEXIST { try fail("Cannot create scheduler history directory.", code: 6) }
        var info = stat()
        guard lstat(path, &info) == 0, (info.st_mode & S_IFMT) == S_IFDIR,
              info.st_uid == getuid(), info.st_mode & 0o077 == 0 else {
            try fail("Scheduler history requires an owned private directory.", code: 6)
        }
    }
    return directory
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

/// Serialize the cancellation decision with persisted dispatch intent.
private func withSchedulerControl<T>(_ body: () throws -> T) throws -> T {
    _ = try journalDirectory()
    let path = NSHomeDirectory() + "/.xyzlcu/scheduler-control.lock"
    let fd = open(path, O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0o600)
    guard fd >= 0 else { try fail("Cannot open scheduler control lock.", code: 6) }
    defer { close(fd) }
    var info = stat()
    guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
          info.st_uid == getuid(), info.st_nlink == 1, info.st_mode & 0o077 == 0,
          let start = SocketExchangeBudget.monotonicMilliseconds() else {
        try fail("Invalid scheduler control lock.", code: 6)
    }
    while flock(fd, LOCK_EX | LOCK_NB) != 0 {
        let reason = errno
        guard reason == EWOULDBLOCK || reason == EAGAIN || reason == EINTR,
              let now = SocketExchangeBudget.monotonicMilliseconds(), now - start < 250 else {
            throw XErr(msg: "Scheduler control lock unavailable; no further dispatch authorized.",
                       code: 6, policyCode: "SCHEDULER_CONTROL_BUSY")
        }
        usleep(5_000)
    }
    return try body()
}

private func journalExists(_ path: String) throws -> Bool {
    var info = stat()
    if lstat(path, &info) == 0 { return true }
    guard errno == ENOENT else { try fail("Cannot inspect scheduler record path.", code: 6) }
    return false
}

private func locatedJournal(_ id: String, directory: String) throws -> (SchedulerJournalRecord, Bool) {
    try withSchedulerControl {
        let path = try journalPath(id, directory: directory)
        let archived = try !journalExists(path)
        let source = archived ? try journalDirectory(archive: true) : directory
        return (try readJournal(id, directory: source), archived)
    }
}

private func writeJournal(_ record: SchedulerJournalRecord, path: String) throws {
    guard record.isValid else { try fail("Invalid scheduler journal state; no further dispatch authorized.", code: 6) }
    try publishPrivateRecord(JSONEncoder().encode(record), to: path)
}

/// Journal contains metadata only: never argv text, field values, raw output
/// or credentials. The scheduler lease serializes writers and recovery.
final class SchedulerJournal {
    private let path: String
    private let directory: String
    private let id: String

    init(id: String, plan: SchedulerPlan, pids: [Int32], windows: [UInt32]) throws {
        self.id = id
        directory = try journalDirectory()
        path = try journalPath(id, directory: directory)
        let archived = try journalPath(id, directory: journalDirectory(archive: true))
        guard try !journalExists(path), try !journalExists(archived) else {
            throw XErr(msg: "Batch ID already exists in history or archive; no task sent.", code: 6, policyCode: "SCHEDULER_BATCH_EXISTS")
        }
        guard try journalNames(directory).count < journalLimit else { try fail("Scheduler history full; archive a terminal record first.", code: 6) }
        let record = SchedulerJournalRecord(batchID: id, supervisorPID: getpid(), plan: plan, pids: pids,
            windows: windows, now: Date(), supervisorProcessStart: schedulerProcessStart(getpid()), cancellationEnabled: true)
        try writeJournal(record, path: path)
    }

    func cancellationRequested() throws -> Bool {
        try readJournal(id, directory: directory).cancelRequestedAt != nil
    }

    /// The control lock linearizes cancellation vs dispatch intent. A
    /// committed intent is not cancellable, even before the actual spawn.
    func beginDispatch(_ index: Int) throws -> Bool {
        try withSchedulerControl {
            var record = try readJournal(id, directory: directory)
            guard record.phase == "active", record.tasks[index].state == "queued" else {
                try fail("Invalid scheduler dispatch state.", code: 6)
            }
            if record.cancelRequestedAt != nil { return false }
            record.tasks[index].state = "dispatch_intent"
            record.updatedAt = Date()
            try writeJournal(record, path: path)
            return true
        }
    }

    func transition(_ index: Int, state: String, workerPID: Int32? = nil) throws {
        try withSchedulerControl {
            var record = try readJournal(id, directory: directory)
            record.tasks[index].state = state
            if let workerPID, record.tasks[index].workerPID == nil {
                record.tasks[index].workerPID = workerPID
                record.tasks[index].workerProcessStart = schedulerProcessStart(workerPID)
            }
            record.updatedAt = Date()
            try writeJournal(record, path: path)
        }
    }

    func finish() throws {
        try withSchedulerControl {
            var record = try readJournal(id, directory: directory)
            record.phase = "finished"; record.updatedAt = Date()
            try writeJournal(record, path: path)
        }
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
    if argv == ["schedule-history"] || argv == ["schedule-archive-history"] {
        let source = argv[0] == "schedule-history" ? directory : try journalDirectory(archive: true)
        let records = try journalNames(source).map { try readJournal($0, directory: source) }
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
            let (record, archived) = try locatedJournal(argv[1], directory: directory)
            let observation = schedulerObservation(record)
            let tick = SocketExchangeBudget.monotonicMilliseconds() ?? deadline.milliseconds
            let reason: String? = record.phase != "active" ? "record_terminal" :
                tick >= deadline.milliseconds ? "watch_deadline" : nil
            var frame: [String: Any] = ["ok": true, "record": try object(record),
                                       "observation": observation, "livenessVerified": false, "archived": archived]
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
        let (record, archived) = try locatedJournal(id, directory: directory)
        out(["ok": true, "record": try object(record), "livenessVerified": false,
             "archived": archived, "observation": schedulerObservation(record)])
        return 0
    }
    if verb == "schedule-cancel" {
        let record = try withSchedulerControl {
            var record = try readJournal(id, directory: directory)
            guard record.phase == "active", record.cancellationEnabled == true else {
                try fail("Cancellation requires an active batch that supports cancellation.", code: 4)
            }
            guard record.cancelRequestedAt != nil || record.tasks.contains(where: { $0.state == "queued" }) else {
                try fail("No queued tasks remain eligible for cancellation.", code: 4)
            }
            if record.cancelRequestedAt == nil {
                record.cancelRequestedAt = Date()
                record.updatedAt = Date()
                try writeJournal(record, path: journalPath(id, directory: directory))
            }
            return record
        }
        out(["ok": true, "cancelRequested": true, "record": try object(record),
             "runningTasksCancelled": false, "retrySafe": false])
        return 0
    }
    if verb == "schedule-archive" {
        let lease = try acquireSchedulerLease()
        defer { close(lease) }
        let record = try withSchedulerControl {
            let record = try readJournal(id, directory: directory)
            guard record.phase != "active" else { try fail("Recover or finish the active record before archiving.", code: 4) }
            let archive = try journalDirectory(archive: true)
            guard try journalNames(archive).count < journalLimit else { try fail("Scheduler archive full; records preserved.", code: 6) }
            let from = try journalPath(id, directory: directory), to = try journalPath(id, directory: archive)
            guard renamex_np(from, to, UInt32(RENAME_EXCL)) == 0 else {
                try fail("Cannot archive scheduler record without overwriting.", code: 6)
            }
            return record
        }
        out(["ok": true, "archived": true, "record": try object(record), "batchIDReusable": false])
        return 0
    }
    guard verb == "schedule-recover" else { try fail("Unknown scheduler history command.", code: 4) }
    let lease = try acquireSchedulerLease()
    defer { close(lease) }
    let record = try withSchedulerControl {
        var record = try readJournal(id, directory: directory)
        record.recover(at: Date())
        try writeJournal(record, path: journalPath(id, directory: directory))
        return record
    }
    out(["ok": true, "record": try object(record), "replayed": false])
    return 0
}
