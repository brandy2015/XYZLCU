import Foundation
import Darwin
import os

/// The CLI is a proposal writer, never the executor. Only its final JSON
/// can leave this adapter, after the stream, exit status and EOF all agree.
enum QuickActionCodexRunner {
    enum Failure: Error, Equatable { case unavailable, timeout, failed }
    typealias Progress = @Sendable (QuickCodexEvents.Event) -> Void
    private static let worker = DispatchQueue(label: "com.xyztech.xyzlcu.quick.planner", qos: .userInitiated)

    private static let slot = DispatchSemaphore(value: 1)
    private static let shuttingDown = OSAllocatedUnfairLock(initialState: false)

    /// Called only after the user has agreed to quit. Once closed, an older
    /// queued request can no longer acquire authority to start a planner.
    static func beginShutdown() {
        shuttingDown.withLock { $0 = true }
    }

    /// The slot is held from before creating the scratch directory through
    /// child termination and cleanup, including after a UI stop. Never wait
    /// synchronously on AppKit's main thread or release another owner's slot.
    static var drainedForShutdown: Bool {
        guard shuttingDown.withLock({ $0 }), slot.wait(timeout: .now()) == .success else { return false }
        slot.signal()
        return true
    }

    static func request(prompt: String, schema: Data, progress: @escaping Progress) async throws -> Data {
        try Task.checkCancellation()
        let deadline = ContinuousClock.now + .seconds(90)
        let cancelled = OSAllocatedUnfairLock(initialState: false)
        let response: Data = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                worker.async {
                    let result = Result {
                        try invoke(prompt: prompt, schema: schema, progress: progress, deadline: deadline,
                                   cancelled: { cancelled.withLock { $0 } })
                    }
                    continuation.resume(with: result)
                }
            }
        } onCancel: {
            cancelled.withLock { $0 = true }
        }
        try Task.checkCancellation()
        guard ContinuousClock.now < deadline else { throw Failure.timeout }
        return response
    }

    /// Resolve the signed CLI directly. A Finder launch has no shell startup
    /// files, and neither PATH, a user prompt nor an AX label can pick a binary.
    private static func executable() throws -> URL {
        try QuickActionCodexHost.verifiedPlanner()
    }

    private static func arguments(directory: URL, schema: URL) -> [String] {
        let disabled = [
            "multi_agent", "multi_agent_v2", "apps", "hooks", "plugins", "remote_plugin", "shell_tool",
            "shell_snapshot", "browser_use", "computer_use", "view_image", "image_generation",
            "skill_mcp_dependency_install", "in_app_browser", "in_app_local_automation", "goals", "memories",
            "code_mode", "sleep_tool"
        ]
        return ["--no-daemon", "-a", "never", "exec", "--ephemeral", "--ignore-user-config",
                "--skip-git-repo-check", "-C", directory.path, "-s", "read-only", "--web-search", "disabled",
                "--no-read-memories", "--no-subagents", "--effort", "low"] +
            disabled.flatMap { ["--disable", $0] } +
            ["--json", "--output-schema", schema.path, "--color", "never", "-"]
    }

    private static func invoke(prompt: String, schema: Data, progress: Progress,
                               deadline: ContinuousClock.Instant, cancelled: () -> Bool) throws -> Data {
        let input = Data(prompt.utf8)
        guard (1...QuickCodexDraft.maximumPromptBytes).contains(input.count), (1...16_384).contains(schema.count)
        else { throw Failure.failed }
        func check() throws {
            if cancelled() || shuttingDown.withLock({ $0 }) { throw CancellationError() }
            if ContinuousClock.now >= deadline { throw Failure.timeout }
        }
        try check()
        // Retain admission and the scratch directory until this child really exits.
        guard slot.wait(timeout: .now()) == .success else { throw Failure.failed }
        var launched = false
        defer { if !launched { slot.signal() } }
        // Pair shutdown's admission check with the acquired slot. Even a
        // request queued before quit cannot create work after a successful drain.
        try check()
        let tool = try executable()
        try check()
        let files = FileManager.default
        let directory = QuickActionCodexHost.temporaryDirectory.appendingPathComponent("xyzlcu-task-\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        @Sendable func cleanDirectory() {
            do { try FileManager.default.removeItem(at: directory) }
            catch { NSLog("XYZLCU could not remove its temporary task directory.") }
        }
        defer { if !launched { cleanDirectory() } }
        let work = directory.appendingPathComponent("work", isDirectory: true)
        let state = directory.appendingPathComponent("state", isDirectory: true)
        for child in [work, state] {
            try files.createDirectory(at: child, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        }
        let shape = directory.appendingPathComponent("schema.json")
        try schema.write(to: shape, options: .withoutOverwriting)
        let process = Process()
        process.currentDirectoryURL = work
        process.executableURL = tool
        process.arguments = arguments(directory: work, schema: shape)
        var environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "HOME": files.homeDirectoryForCurrentUser.path,
                           "USER": NSUserName(), "LANG": "en_US.UTF-8", "TMPDIR": directory.path,
                           "CODEX_SQLITE_HOME": state.path]
        if let path = ProcessInfo.processInfo.environment["CODEX_HOME"], path.hasPrefix("/") {
            environment["CODEX_HOME"] = path
        }
        process.environment = environment

        let stdin = Pipe(), stdout = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice
        let writeEnd = stdin.fileHandleForWriting
        let readEnd = stdout.fileHandleForReading
        var writing = true
        func closeWriter() {
            guard writing else { return }
            writing = false
            writeEnd.closeFile()
        }
        defer { closeWriter(); readEnd.closeFile() }
        let outFD = readEnd.fileDescriptor
        let inFD = writeEnd.fileDescriptor
        let flags = fcntl(inFD, F_GETFL)
        guard flags >= 0, fcntl(inFD, F_SETFL, flags | O_NONBLOCK) == 0,
              fcntl(inFD, F_SETNOSIGPIPE, 1) == 0 else { throw Failure.failed }
        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in
            cleanDirectory()
            slot.signal()
            exited.signal()
        }
        try check()
        do { try process.run() } catch { throw Failure.unavailable }
        launched = true
        // Only this disposable, read-only planner may be interrupted. The core,
        // AX workers, existing Codex sessions and target app never enter here.
        var joined = false
        defer {
            closeWriter()
            if !joined && process.isRunning {
                process.interrupt()
                if exited.wait(timeout: .now() + .milliseconds(500)) == .timedOut, process.isRunning {
                    process.terminate()
                    _ = exited.wait(timeout: .now() + .seconds(1))
                }
            }
        }
        var stream = QuickCodexEvents()
        var buffer = [UInt8](repeating: 0, count: 8192)
        var sent = 0
        while true {
            try check()
            var fds = [pollfd(fd: outFD, events: Int16(POLLIN), revents: 0),
                       pollfd(fd: writing ? inFD : -1, events: Int16(POLLOUT), revents: 0)]
            let rc = poll(&fds, 2, 50)
            if rc < 0 && errno == EINTR { continue }
            guard rc >= 0, fds.allSatisfy({ $0.revents & Int16(POLLNVAL | POLLERR) == 0 })
            else { throw Failure.failed }
            if rc == 0 { continue }
            if writing && fds[1].revents != 0 {
                guard fds[1].revents & Int16(POLLHUP) == 0 else { throw Failure.failed }
                try check()
                let n = input.withUnsafeBytes { raw -> Int in
                    guard let base = raw.baseAddress else { return 0 }
                    return Darwin.write(inFD, base.advanced(by: sent), raw.count - sent)
                }
                if n < 0 && (errno == EAGAIN || errno == EINTR) { continue }
                guard n > 0 else { throw Failure.failed }
                sent += n
                if sent == input.count { closeWriter() }
            }
            guard fds[0].revents != 0 else { continue }
            let n = buffer.withUnsafeMutableBytes { Darwin.read(outFD, $0.baseAddress, $0.count) }
            if n < 0 && (errno == EINTR || errno == EAGAIN) { continue }
            guard n >= 0 else { throw Failure.failed }
            if n == 0 { break }
            for event in try stream.append(Data(buffer.prefix(n))) {
                try check()
                progress(event)
            }
        }
        while exited.wait(timeout: .now() + .milliseconds(50)) == .timedOut { try check() }
        joined = true
        try check()
        guard sent == input.count, process.terminationReason == .exit, process.terminationStatus == 0
        else { throw Failure.failed }
        return try stream.finish()
    }
}
