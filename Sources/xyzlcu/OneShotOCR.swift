import AppKit
import Darwin
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// Optional, direct MCP reads only. A fresh copy of this core performs one
/// private window OCR operation, with no prewarming or resident frame cache.
/// The request travels over an anonymous socket. No query appears in argv.
enum OneShotOCR {
    static let entry = "__ocr-one-shot-v1"
    private static let admission = DispatchSemaphore(value: 1)

    private enum Failure: String, Error {
        case scope = "OCR_ONE_SHOT_SCOPE"
        case target = "OCR_ONE_SHOT_TARGET_CHANGED"
        case invalid = "OCR_ONE_SHOT_ARGUMENTS"
        case permission = "OCR_ONE_SHOT_PERMISSION"
        case busy = "OCR_ONE_SHOT_BUSY"
        case appBusy = "APP_TRANSACTION_BUSY"
        case sessionBusy = "SESSION_TRANSACTION_BUSY"
        case reserved = "WINDOW_ALREADY_RESERVED"
        case ownershipUnknown = "WINDOW_RESERVATION_UNAVAILABLE"
        case unavailable = "OCR_ONE_SHOT_UNAVAILABLE"
        case deadline = "OCR_ONE_SHOT_TIMEOUT"
        case failed = "OCR_ONE_SHOT_FAILED"
        case capture = "OCR_CAPTURE_FAILED"
        case noMatch = "OCR_NO_MATCH"
        case unsupported = "OCR_FAST_LANGUAGE_UNSUPPORTED"
        case incomplete = "OCR_LINES_INCOMPLETE"
        case invalidRegion = "OCR_INVALID_REGION"
    }

    private struct Window: Codable, Equatable, Sendable {
        let pid: Int32
        let windowID: UInt32
        let birth: String
        let frame: CGRect

        init(_ query: OneShotOCRQuery) throws {
            pid = query.pid
            windowID = query.windowID
            let (seconds, micros, owner) = try NativeProcessIdentity.start(pid)
            guard owner == getuid(), let info = cgWindowInfo(windowID),
                  info[kCGWindowOwnerPID as String] as? Int32 == pid,
                  info[kCGWindowLayer as String] as? Int == 0 else { throw Failure.target }
            birth = "\(seconds).\(micros)"
            frame = cgBounds(info)
            guard !frame.isEmpty, !frame.isInfinite,
                  [frame.origin.x, frame.origin.y, frame.width, frame.height].allSatisfy(\.isFinite),
                  let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated else { throw Failure.target }
            try guardSessionScope(bundleId: app.bundleIdentifier)
            guard query.fits(windowWidth: frame.width, windowHeight: frame.height) else { throw Failure.invalidRegion }
        }

        /// Called with both normal transaction gates held in the worker.
        func checkReservation() throws {
            let app = NSRunningApplication(processIdentifier: pid)
            let target = BGTarget(pid: pid, app: app, appName: "", windowId: windowID,
                                  frame: frame, title: "", locked: false)
            try guardUnreservedGroundingWindow(target, birth: birth)
        }
    }

    private struct Packet: Codable, Sendable {
        let coreVersion: String
        let deadline: Int64
        let window: Window
        let input: Data
    }

    // Read once, only in the worker. The immutable pin also applies at the
    // point where the ordinary OCR resolver has finished selecting a target.
    private static let workerPacket = Result<Packet, Error> {
        let parent = getppid()
        var uid: uid_t = 0, gid: gid_t = 0
        guard parent > 1, peerPid(STDIN_FILENO) == parent, peerPid(STDOUT_FILENO) == parent,
              getpeereid(STDIN_FILENO, &uid, &gid) == 0, uid == getuid(),
              try NativeProcessIdentity.executable(parent) == NativeProcessIdentity.executable(getpid()),
              SocketExchangeBudget.nonblocking(STDIN_FILENO),
              let bytes = SocketExchangeBudget(milliseconds: 5_000).read(
                STDIN_FILENO, maximum: OneShotOCRQuery.maximumRequestBytes) else { throw Failure.scope }
        let packet = try JSONDecoder().decode(Packet.self, from: bytes)
        guard packet.coreVersion == version, getppid() == parent else { throw Failure.scope }
        return packet
    }

    static func verifyWorkerTarget(_ target: BGTarget, birth: String?) throws {
        guard CommandLine.arguments.dropFirst().elementsEqual([entry]) else { return }
        let expected = try workerPacket.get().window
        guard expected.pid == target.pid, expected.windowID == target.windowId,
              expected.birth == birth, expected.frame == target.frame, !target.locked else {
            try failPolicy("Private OCR window changed.", code: 6, policy: Failure.target.rawValue)
        }
    }

    private static func requireDirectRead() throws {
        let env = ProcessInfo.processInfo.environment
        guard env["XYZLCU_DAEMON"] == "0", namedAgentSession == nil,
              env["XYZLCU_LANE"] == nil, LanePolicy.isDefault(activeLane),
              commandFocusLock == nil, !volatileLockFailure else { throw Failure.scope }
        var metadata = stat()
        guard lstat(lockPath(), &metadata) != 0, errno == ENOENT else { throw Failure.scope }
        guard screenTrusted() else { throw Failure.permission }
    }

    static func call(_ input: [String: Any]) throws -> String {
        guard let query = OneShotOCRQuery(input) else { throw Failure.invalid }
        let deadline = try beginCommandDeadline().milliseconds
        try requireDirectRead()
        let window = try Window(query)
        let packet = Packet(coreVersion: version, deadline: deadline, window: window,
                            input: try JSONSerialization.data(withJSONObject: input))
        let encoded = try JSONEncoder().encode(packet)
        guard encoded.count <= OneShotOCRQuery.maximumRequestBytes else { throw Failure.invalid }
        let (data, child) = try exchange(encoded, deadline: deadline)
        try requireDirectRead()
        guard try Window(query) == window else { throw Failure.target }
        guard let raw = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw Failure.failed }
        if let code = raw["failure"] as? String { throw Failure(rawValue: code) ?? Failure.failed }
        guard var receipt = query.checkedReceipt(raw, executor: child) else { throw Failure.failed }
        receipt["oneShot"] = true
        receipt["captureProcessExited"] = true
        let result = try JSONSerialization.data(withJSONObject: receipt, options: [.sortedKeys, .withoutEscapingSlashes])
        _ = try remaining(deadline)
        return String(decoding: result, as: UTF8.self)
    }

    static func diagnostic(_ error: Error) -> String {
        if let failure = error as? Failure { return failure.rawValue }
        if let error = error as? XErr {
            if let code = error.policyCode, let known = Failure(rawValue: code) { return known.rawValue }
            if error.code == 75 { return Failure.deadline.rawValue }
            if error.code == 6 { return Failure.scope.rawValue }
        }
        return Failure.failed.rawValue
    }

    private static func remaining(_ deadline: Int64) throws -> Int {
        guard let now = SocketExchangeBudget.monotonicMilliseconds(), deadline > now,
              deadline - now <= 120_000 else { throw Failure.deadline }
        return Int(deadline - now)
    }

    static func runWorker() -> Int32 {
        guard case .success(let packet) = workerPacket else { return 6 }
        do {
            let parent = getppid()
            guard parent > 1, peerPid(STDIN_FILENO) == parent,
                  let input = try JSONSerialization.jsonObject(with: packet.input) as? [String: Any],
                  let query = OneShotOCRQuery(input) else { return 6 }
            _ = try remaining(packet.deadline)
            let sessionLease = try acquireLockMutation()
            defer { close(sessionLease) }
            let appLease = try acquireAppTransaction(query.pid)
            defer { close(appLease) }
            try requireDirectRead()
            guard try Window(query) == packet.window else { throw Failure.target }
            try packet.window.checkReservation()
            inheritedCommandDeadlineMs = packet.deadline
            defer { inheritedCommandDeadlineMs = nil }
            _ = try remaining(packet.deadline)
            let result = runCaptured(query.arguments)
            let data = Data(result.out.utf8)
            guard data.count <= OneShotOCRQuery.maximumReplyBytes else { throw Failure.incomplete }
            if result.code != 0 {
                if result.code == 75 { throw Failure.deadline }
                let error = try JSONSerialization.jsonObject(with: data) as? [String: Any]
                throw (error?["code"] as? String).flatMap(Failure.init(rawValue:)) ?? Failure.failed
            }
            try requireDirectRead()
            guard getppid() == parent, try Window(query) == packet.window else { throw Failure.target }
            try packet.window.checkReservation()
            let ms = try remaining(packet.deadline)
            return SocketExchangeBudget(milliseconds: ms).write(STDOUT_FILENO, data) ? 0 : 75
        } catch {
            let message = Data("{\"failure\":\"\(diagnostic(error))\"}".utf8)
            return SocketExchangeBudget(milliseconds: 250).write(STDOUT_FILENO, message) ? 0 : 75
        }
    }
}

private extension OneShotOCR {
    /// At most one live read child per MCP server. A timeout discards the
    /// output. Keep the gate until waitpid reaps this exact child, without
    /// signalling it or making a second capture attempt.
    static func exchange(_ packet: Data, deadline: Int64) throws -> (Data, pid_t) {
        guard admission.wait(timeout: .now()) == .success else { throw Failure.busy }
        var child: pid_t = 0
        defer {
            if child > 0 {
                let outstanding = child
                DispatchQueue.global(qos: .utility).async {
                    var status: Int32 = 0
                    while waitpid(outstanding, &status, 0) < 0 && errno == EINTR {}
                    admission.signal()
                }
            } else { admission.signal() }
        }
        var pair: [Int32] = [-1, -1]
        guard socketpair(AF_UNIX, SOCK_STREAM, 0, &pair) == 0 else { throw Failure.unavailable }
        defer { for fd in pair where fd >= 0 { close(fd) } }
        for fd in pair {
            var one: Int32 = 1
            guard fd >= 3, fcntl(fd, F_SETFD, FD_CLOEXEC) == 0,
                  setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size)) == 0,
                  SocketExchangeBudget.nonblocking(fd) else { throw Failure.unavailable }
        }
        child = try launch(peer: pair[1], deadline: deadline)
        close(pair[1])
        pair[1] = -1
        let budget = SocketExchangeBudget(milliseconds: try remaining(deadline))
        guard budget.write(pair[0], packet), shutdown(pair[0], SHUT_WR) == 0,
              let data = budget.read(pair[0], maximum: OneShotOCRQuery.maximumReplyBytes), !data.isEmpty else {
            _ = try remaining(deadline)
            throw Failure.unavailable
        }
        var status: Int32 = 0
        while true {
            let result = waitpid(child, &status, WNOHANG)
            if result == child {
                child = 0
                guard status == 0 else { throw Failure.failed }
                _ = try remaining(deadline)
                return (data, result)
            }
            if result < 0 && errno != EINTR {
                if errno == ECHILD { child = 0 }
                throw Failure.failed
            }
            _ = try remaining(deadline)
            usleep(1_000)
        }
    }

    static func launch(peer: Int32, deadline: Int64) throws -> pid_t {
        let executable = try NativeProcessIdentity.executable(getpid()).path
        // Foundation may shorten /private/tmp to /tmp. Compare both paths
        // using realpath before launching the exact verified executable.
        guard executable.hasPrefix("/"), let canonical = realpath(executable, nil) else {
            throw Failure.unavailable
        }
        defer { free(canonical) }
        let launchPath = String(cString: canonical)
        guard launchPath.utf8.elementsEqual(selfExecutablePath().utf8) else { throw Failure.unavailable }
        var actions: posix_spawn_file_actions_t?
        var attributes: posix_spawnattr_t?
        guard posix_spawn_file_actions_init(&actions) == 0 else { throw Failure.unavailable }
        defer { posix_spawn_file_actions_destroy(&actions) }
        guard posix_spawnattr_init(&attributes) == 0 else { throw Failure.unavailable }
        defer { posix_spawnattr_destroy(&attributes) }
        guard posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_CLOEXEC_DEFAULT)) == 0,
              posix_spawn_file_actions_adddup2(&actions, peer, STDIN_FILENO) == 0,
              posix_spawn_file_actions_adddup2(&actions, peer, STDOUT_FILENO) == 0,
              posix_spawn_file_actions_addopen(&actions, STDERR_FILENO, "/dev/null", O_WRONLY, 0) == 0
        else { throw Failure.unavailable }
        var environment = ProcessInfo.processInfo.environment
        for key in ["XYZLCU_AUTOSTART", "XYZLCU_AUTO_RESTART", "XYZLCU_PREWARM", "XYZLCU_STREAM"] {
            environment[key] = "0"
        }
        let argv = [strdup(launchPath), strdup(entry)]
        let env = environment.map { strdup("\($0.key)=\($0.value)") }
        defer { for pointer in argv + env { free(pointer) } }
        guard argv.allSatisfy({ $0 != nil }), env.allSatisfy({ $0 != nil }) else { throw Failure.unavailable }
        _ = try remaining(deadline)
        var pid: pid_t = 0
        guard posix_spawn(&pid, launchPath, &actions, &attributes, argv + [nil], env + [nil]) == 0,
              pid > 0 else { throw Failure.unavailable }
        return pid
    }
}
