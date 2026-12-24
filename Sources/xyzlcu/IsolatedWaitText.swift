import Foundation
import Darwin
#if SWIFT_PACKAGE
import IdentityProof
#endif

// Only the serial daemon request handler owns this PID. A timed-out reader
// is never confused with an AXPress worker or a target application.
private var pendingReadWorker: pid_t?

func reapIsolatedReadWorker() {
    guard let pid = pendingReadWorker else { return }
    var status: Int32 = 0
    var result: pid_t
    repeat { result = waitpid(pid, &status, WNOHANG) } while result < 0 && errno == EINTR
    if result == pid || (result < 0 && errno == ECHILD) { pendingReadWorker = nil }
}

func readIsolationError(_ policy: String, _ message: String, code: Int32 = 75) -> RunResult {
    let object: [String: Any] = ["ok": false, "code": policy, "error": message,
                                 "globalEventsCreated": 0, "globalEventsPosted": 0]
    return RunResult(code: code, out: jsonText(object) + "\n", err: "error: \(policy); \(message)\n", bin: nil)
}

func isolatedReadBindingMatches(_ lock: LockInfo?, session: String, pid: String, window: String, birth: String) -> Bool {
    guard let lock, lock.focusSession == session, String(lock.pid) == pid,
          String(lock.windowId) == window, lock.processStart == birth else { return false }
    return true
}

/// Opt-in bounded process isolation, only for the standalone focused
/// read grammar. Never use for a mutation or a command with cached refs.
func isolatedWaitText(_ argv: [String], timeoutRaw: String) -> RunResult {
    reapIsolatedReadWorker()
    guard pendingReadWorker == nil else {
        return readIsolationError("READ_WORKER_BUSY", "Previous isolated reader has not exited; no new reader launched.", code: 6)
    }
    guard let timeout = ReadIsolationPolicy.milliseconds(timeoutRaw),
          ReadIsolationPolicy.accepts(argv) else {
        return readIsolationError("READ_ISOLATION_ARGUMENT", "Isolation requires a supported standalone read request and integer 100...10000 ms.", code: 4)
    }
    guard !volatileLockFailure, let lock = readLock(), let session = lock.focusSession,
          let birth = lock.processStart, !lock.unsafe else {
        return readIsolationError("READ_ISOLATION_SCOPE", "Isolation requires an existing focused window; no read launched.", code: 4)
    }
    guard let now = SocketExchangeBudget.monotonicMilliseconds(),
          let deadline = CommandDeadline.make(now: now, timeout: timeout, inherited: inheritedCommandDeadlineMs),
          !deadline.expired(at: now) else {
        return readIsolationError("READ_WORKER_DEADLINE_EXPIRED", "Read budget expired before launch; absence is not established.")
    }
    // Honor a shorter command budget as well.
    let localMs = SocketExchangeBudget.timeoutMs(envv("XYZLCU_COMMAND_TIMEOUT_MS"))
    let end = min(deadline.milliseconds, now + Int64(localMs))
    let executable = selfExecutablePath()
    guard executable.hasPrefix("/") else { return readIsolationError("READ_WORKER_LAUNCH_FAILED", "Cannot resolve current core executable.", code: 6) }

    var outPipe: [Int32] = [-1, -1], errPipe: [Int32] = [-1, -1]
    defer {
        for fd in outPipe + errPipe where fd >= 0 { close(fd) }
    }
    guard pipe(&outPipe) == 0, pipe(&errPipe) == 0,
          (outPipe + errPipe).allSatisfy({ $0 >= 3 }),
          SocketExchangeBudget.nonblocking(outPipe[0]), SocketExchangeBudget.nonblocking(errPipe[0]) else {
        return readIsolationError("READ_WORKER_LAUNCH_FAILED", "Cannot prepare isolated output pipes.", code: 6)
    }
    var actions: posix_spawn_file_actions_t? = nil
    guard posix_spawn_file_actions_init(&actions) == 0 else {
        return readIsolationError("READ_WORKER_LAUNCH_FAILED", "Cannot prepare child file actions.", code: 6)
    }
    defer { posix_spawn_file_actions_destroy(&actions) }
    var attributes: posix_spawnattr_t? = nil
    guard posix_spawnattr_init(&attributes) == 0 else {
        return readIsolationError("READ_WORKER_LAUNCH_FAILED", "Cannot prepare child spawn attributes.", code: 6)
    }
    defer { posix_spawnattr_destroy(&attributes) }
    guard posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_CLOEXEC_DEFAULT)) == 0,
          posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0) == 0,
          posix_spawn_file_actions_adddup2(&actions, outPipe[1], 1) == 0,
          posix_spawn_file_actions_adddup2(&actions, errPipe[1], 2) == 0 else {
        return readIsolationError("READ_WORKER_LAUNCH_FAILED", "Cannot configure isolated child descriptors.", code: 6)
    }
    // Preserve the daemon's environment for TCC attribution, but rebuild
    // XYZLCU settings from the request allowlist, not arbitrary wire keys.
    var environment = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("XYZLCU_") }
    if let raw = envOverlay["XYZLCU_COMMAND_TIMEOUT_MS"],
       !raw.utf8.contains(0), raw.utf8.count <= 16 {
        environment["XYZLCU_COMMAND_TIMEOUT_MS"] = raw
    }
    environment["XYZLCU_SOCKET"] = socketPath()
    environment["XYZLCU_DAEMON"] = "0"
    environment["XYZLCU_AUTO_RESTART"] = "0"
    environment["XYZLCU_READ_WORKER_SESSION"] = session
    environment["XYZLCU_READ_WORKER_PID"] = String(lock.pid)
    environment["XYZLCU_READ_WORKER_WINDOW"] = String(lock.windowId)
    environment["XYZLCU_READ_WORKER_BIRTH"] = birth
    environment["XYZLCU_READ_WORKER_DEADLINE_MS"] = String(end)
    let arguments = ([executable] + argv).map { strdup($0) }
    let env = environment.map { strdup("\($0.key)=\($0.value)") }
    defer { for p in arguments + env { free(p) } }
    guard arguments.allSatisfy({ $0 != nil }), env.allSatisfy({ $0 != nil }),
          let beforeSpawn = SocketExchangeBudget.monotonicMilliseconds(), beforeSpawn < end else {
        return readIsolationError("READ_WORKER_DEADLINE_EXPIRED", "Read budget expired or allocation failed before launch.")
    }
    var pid: pid_t = 0
    let result = posix_spawn(&pid, executable, &actions, &attributes, arguments + [nil], env + [nil])
    guard result == 0, pid > 0 else {
        return readIsolationError("READ_WORKER_LAUNCH_FAILED", "Isolated child launch failed: \(result).", code: 6)
    }
    close(outPipe[1]); outPipe[1] = -1
    close(errPipe[1]); errPipe[1] = -1
    pendingReadWorker = pid
    var childStatus: Int32?
    func abandon(_ policy: String, _ reason: String) -> RunResult {
        // Never signal after waitpid has reaped the child; an unreaped PID
        // cannot be reused. Do not wait indefinitely in the daemon.
        if pendingReadWorker == pid {
            var status: Int32 = 0
            var waited: pid_t
            repeat { waited = waitpid(pid, &status, WNOHANG) } while waited < 0 && errno == EINTR
            if waited == 0 { _ = kill(pid, SIGKILL) }
            else if waited == pid || (waited < 0 && errno == ECHILD) { pendingReadWorker = nil }
        }
        reapIsolatedReadWorker()
        return readIsolationError(policy, reason)
    }
    var output = Data(), errors = Data(), outEOF = false, errEOF = false
    let limit = ReadIsolationPolicy.outputLimit
    func drain(_ fd: Int32, data: inout Data, eof: inout Bool, remaining: Int) -> Bool {
        guard !eof else { return true }
        var buffer = [UInt8](repeating: 0, count: 16_384)
        let n = Darwin.read(fd, &buffer, buffer.count)
        if n == 0 { eof = true; return true }
        if n < 0 { return errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR }
        guard n <= remaining else { return false }
        data.append(buffer, count: n)
        return true
    }
    while true {
        guard let current = SocketExchangeBudget.monotonicMilliseconds(), current < end else {
            return abandon("READ_WORKER_DEADLINE_EXPIRED", "Isolated reader exceeded its budget; no read result published. Target application was not terminated.")
        }
        guard drain(outPipe[0], data: &output, eof: &outEOF, remaining: limit - output.count - errors.count),
              drain(errPipe[0], data: &errors, eof: &errEOF, remaining: limit - output.count - errors.count) else {
            return abandon("READ_WORKER_OUTPUT_INCOMPLETE", "Isolated output exceeded its cap or pipe failed; partial result discarded.")
        }
        if childStatus == nil {
            var status: Int32 = 0
            let waited = waitpid(pid, &status, WNOHANG)
            if waited == pid {
                pendingReadWorker = nil
                childStatus = status
            } else if waited < 0 && errno != EINTR {
                if errno == ECHILD { pendingReadWorker = nil }
                return abandon("READ_WORKER_EXIT_UNKNOWN", "Cannot confirm isolated child exit.")
            }
        }
        if let status = childStatus, outEOF, errEOF {
            guard status & 0x7f == 0,
                  let out = String(data: output, encoding: .utf8),
                  let err = String(data: errors, encoding: .utf8),
                  let completed = SocketExchangeBudget.monotonicMilliseconds(), completed < end else {
                return readIsolationError("READ_WORKER_OUTPUT_INCOMPLETE", "Isolated reader did not return a complete result before expiry.")
            }
            guard isolatedReadBindingMatches(readLock(), session: session, pid: String(lock.pid), window: String(lock.windowId), birth: birth),
                  focusWindowInfo(lock) != nil else {
                return readIsolationError("FOCUS_TARGET_UNAVAILABLE", "Original focus binding changed; isolated result discarded.", code: 4)
            }
            guard let published = SocketExchangeBudget.monotonicMilliseconds(), published < end else {
                return readIsolationError("READ_WORKER_DEADLINE_EXPIRED", "Read expired during final identity check; result discarded.")
            }
            return RunResult(code: (status >> 8) & 0xff, out: out, err: err, bin: nil)
        }
        // Avoid busy spinning, while keeping reads/output bounded.
        usleep(5_000)
    }
}
