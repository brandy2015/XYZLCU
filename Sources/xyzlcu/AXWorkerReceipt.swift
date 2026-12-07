import Darwin
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// One bounded latest receipt per session namespace. No labels, user text,
/// credentials or AX paths are persisted. A receipt is diagnostic only and
/// cannot authorize a mutation or release a transaction.
struct AXWorkerReceipt: Codable {
    let id: UUID
    let session: String
    let targetPID: Int32
    let windowID: UInt32
    let createdAt: Date
    var updatedAt: Date
    var phase: AXWorkerPhase
    var axStatus: Int32?
    var workerPID: Int32?
    var workerProcessStart: String?
    var acknowledgedAt: Date?
    var messageTimeoutMs: Int?
    var providerElapsedMs: Double?

    var needsAcknowledgment: Bool {
        phase.requiresAcknowledgment && acknowledgedAt == nil
    }

    private static var path: String {
        (lockPath() as NSString).deletingLastPathComponent + "/ax-worker-latest.json"
    }

    static func read() throws -> Self? {
        let fd = open(path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        if fd < 0 {
            if errno == ENOENT { return nil }
            try fail("Cannot open AX worker receipt.", code: 6)
        }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
              info.st_uid == getuid(), info.st_nlink == 1, info.st_mode & 0o077 == 0,
              info.st_size > 0, info.st_size <= 65536 else {
            try fail("Invalid private AX worker receipt.", code: 6)
        }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: false)
        guard let data = try handle.read(upToCount: 65537),
              data.count == Int(info.st_size),
              let result = try? JSONDecoder().decode(Self.self, from: data),
              result.targetPID > 0, result.windowID > 0, UUID(uuidString: result.session) != nil else {
            try fail("Malformed AX worker receipt.", code: 6)
        }
        return result
    }

    func publish() throws {
        try publishPrivateRecord(JSONEncoder().encode(self), to: Self.path)
    }

    static func prepare(session: LockInfo, messageTimeoutMs: Int? = nil) throws -> Self {
        guard messageTimeoutMs.map(AXMessageTimeout.valid) ?? true else {
            try fail("Invalid AX messaging timeout.", code: 4)
        }
        guard let identifier = session.focusSession else { try refuseFocusScope("AX receipt requires a focused session.") }
        // Caller holds both mutation gates. A previous nonterminal receipt
        // may represent a crashed worker or an unresolved provider result.
        // Do not silently replace that evidence with another async action.
        if let previous = try read(), previous.needsAcknowledgment {
            throw XErr(msg: "Previous AX worker outcome is unresolved. Inspect target state and worker-status, then explicitly acknowledge the uncertainty before another async action.",
                       code: 6, policyCode: "AX_WORKER_OUTCOME_UNRESOLVED")
        }
        let now = Date()
        let receipt = Self(id: UUID(), session: identifier, targetPID: session.pid,
                           windowID: session.windowId, createdAt: now, updatedAt: now,
                           phase: .prepared, axStatus: nil, workerPID: nil, workerProcessStart: nil, acknowledgedAt: nil, messageTimeoutMs: messageTimeoutMs, providerElapsedMs: nil)
        try receipt.publish()
        return receipt
    }

    static func forWorker(session: LockInfo) throws -> Self {
        guard let raw = ProcessInfo.processInfo.environment["XYZLCU_AX_WORKER_ID"],
              let id = UUID(uuidString: raw), let receipt = try read(),
              receipt.id == id, receipt.session == session.focusSession,
              receipt.targetPID == session.pid, receipt.windowID == session.windowId,
              receipt.phase == .prepared, receipt.acknowledgedAt == nil else {
            try refuseFocusScope("AX worker receipt identity does not match its original session.")
        }
        return receipt
    }

    mutating func transition(to next: AXWorkerPhase, status: Int32? = nil, pid: Int32? = nil, providerElapsedMs: Double? = nil) throws {
        guard phase.permitsTransition(to: next), let current = try Self.read(),
              current.id == id, current.session == session,
              current.phase == phase, current.acknowledgedAt == nil, acknowledgedAt == nil else {
            try fail("AX worker receipt state changed; outcome is uncertain.", code: 6)
        }
        phase = next
        updatedAt = Date()
        axStatus = status
        self.providerElapsedMs = providerElapsedMs
        if let pid {
            guard let birth = Self.processStart(pid) else {
                try fail("Cannot prove AX worker process identity; no further action sent.", code: 6)
            }
            workerPID = pid
            workerProcessStart = birth
        }
        try publish()
    }

    private static func processStart(_ pid: Int32) -> String? {
        guard let (seconds, microseconds, uid) = try? NativeProcessIdentity.start(pid),
              uid == getuid() else { return nil }
        return "\(seconds).\(microseconds)"
    }

    /// Point-in-time diagnostic only. Matching process identity is not proof
    /// of execution, responsiveness, or provider-side completion.
    func observedWorkerIdentity() -> String {
        guard let pid = workerPID, pid > 1, let start = workerProcessStart, !start.isEmpty else { return "notRecorded" }
        if let current = Self.processStart(pid) {
            return current == start ? "identityMatches" : "identityChanged"
        }
        if kill(pid, 0) != 0, errno == ESRCH { return "notPresentAtProbe" }
        return "unverifiable"
    }

    func report() -> [String: Any] {
        ["taskId": id.uuidString, "session": session, "targetPID": targetPID,
         "windowId": windowID, "phase": phase.rawValue, "terminal": phase.terminal,
         "invocationMayHaveOccurred": phase.invocationMayHaveOccurred,
         "businessVerified": false, "retrySafe": false,
         "requiresAcknowledgment": needsAcknowledgment,
         "acknowledgedAt": acknowledgedAt.map { ISO8601DateFormatter().string(from: $0) } as Any? ?? NSNull(),
         "axStatus": axStatus as Any? ?? NSNull(), "workerPID": workerPID as Any? ?? NSNull(),
         "workerProcessStart": workerProcessStart as Any? ?? NSNull(),
         "messageTimeoutMs": messageTimeoutMs as Any? ?? NSNull(),
         "providerElapsedMs": providerElapsedMs as Any? ?? NSNull(),
         "timeoutIsCancellation": false,
         "recordAgeSeconds": max(0, Date().timeIntervalSince(updatedAt)),
         "createdAt": ISO8601DateFormatter().string(from: createdAt),
         "updatedAt": ISO8601DateFormatter().string(from: updatedAt),
         "reason": phase.terminal
            ? "Receipt records the AX provider outcome only; verify target state separately."
            : "Completion is unconfirmed. Do not infer liveness or retry from elapsed time."]
    }
}

var latestDispatchedAXTask: UUID?

func reportAXWorker(_ argv: [String]) throws {
    guard argv.count <= 2 else { try fail("worker-status [TASK_UUID]", code: 4) }
    let requested: UUID?
    if let raw = argv.dropFirst().first {
        guard let id = UUID(uuidString: raw) else { try fail("Invalid AX task UUID.", code: 4) }
        requested = id
    } else { requested = nil }
    guard let receipt = try AXWorkerReceipt.read() else {
        out(["available": false, "reason": "No receipt in this session namespace."])
        return
    }
    guard requested == nil || requested == receipt.id else {
        out(["available": false, "reason": "Requested receipt is not the latest retained receipt."])
        return
    }
    var report = receipt.report()
    report["available"] = true
    // A nonblocking observation of existing private lock inodes; no lock
    // creation, unlink or forced release. Each probe is independent.
    report["workerIdentityAtProbe"] = receipt.observedWorkerIdentity()
    report["sessionGateAtProbe"] = observeExistingGate(lockPath() + ".mutation")
    let appPath = NSHomeDirectory() + "/.xyzlcu/transactions/pid-" + String(receipt.targetPID) + ".lock"
    report["applicationGateAtProbe"] = observeExistingGate(appPath)
    let latest = try AXWorkerReceipt.read()
    report["receiptChangedDuringProbe"] = latest?.id != receipt.id ||
        latest?.phase != receipt.phase || latest?.updatedAt != receipt.updatedAt
    report["diagnosticOnly"] = true
    out(report)
}


/// Explicitly accept uncertainty in a retained receipt, never send an AX action.
/// Both gates must be available and the exact receipt must still be current.
/// Acquiring a gate is not proof that the target provider has stopped its work.
func acknowledgeAXWorker(_ argv: [String]) throws {
    guard argv.count == 3, let id = UUID(uuidString: argv[1]),
          argv[2] == "--accept-uncertainty" else {
        try fail("worker-ack TASK_UUID --accept-uncertainty", code: 4)
    }
    let focusFD = try acquireLockMutation()
    defer { close(focusFD) }
    guard var receipt = try AXWorkerReceipt.read(), receipt.id == id else {
        try fail("Requested AX worker receipt is not the latest retained receipt in this namespace.", code: 4)
    }
    let appFD = try acquireAppTransaction(receipt.targetPID)
    defer { close(appFD) }
    guard let current = try AXWorkerReceipt.read(), current.id == receipt.id,
          current.phase == receipt.phase, current.acknowledgedAt == receipt.acknowledgedAt else {
        try fail("AX worker receipt changed; inspect it again.", code: 6)
    }
    if receipt.needsAcknowledgment {
        receipt.acknowledgedAt = Date()
        receipt.updatedAt = Date()
        try receipt.publish()
    }
    var report = receipt.report()
    report["available"] = true
    report["acknowledged"] = receipt.acknowledgedAt != nil
    report["reason"] = "Uncertainty acknowledged, not resolved. No target action or cancellation sent. Never retry an ambiguous action solely on this receipt."
    out(report)
}


/// No persistent modification. A brief nonblocking shared flock can
/// contend with a writer; never hold it across another query or AX call.
private func observeExistingGate(_ path: String) -> String {
    let fd = open(path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
    guard fd >= 0 else { return errno == ENOENT ? "notPresent" : "unverifiable" }
    defer { close(fd) }
    var info = stat()
    guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
          info.st_uid == getuid(), info.st_nlink == 1, info.st_mode & 0o077 == 0 else {
        return "unverifiable"
    }
    if flock(fd, LOCK_SH | LOCK_NB) == 0 {
        return "noExclusiveHolderAtProbe"
    }
    return errno == EWOULDBLOCK || errno == EAGAIN ? "exclusiveHolderAtProbe" : "unverifiable"
}
