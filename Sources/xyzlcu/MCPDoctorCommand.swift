import Foundation
import Darwin
#if SWIFT_PACKAGE
import IdentityProof
#endif

// The probe is a short-lived xyzlcu-core child. Stopping it on a deadline
// does not signal another application or an AX worker outside this check.
private struct DoctorProcessResult {
    var code: Int32 = 1
    var stdout = Data()
    var stderr = Data()
    var timedOut = false
    var truncated = false
    var launchError: String?
}

func runMCPDoctor(_ argv: [String]) -> Int32 {
    signal(SIGPIPE, SIG_IGN)
    guard argv == ["--mcp"] else {
        return doctorUsageError("doctor 只接受 --mcp。用法: xyzlcu doctor --mcp")
    }
    let running = selfExecutablePath()
    let choice = MCPDoctorPaths.preferredCore(runningPath: running, isExecutableFile: doctorExecutable)
    let executable = choice.source != "unresolved" && doctorExecutable(choice.path)
    var versionStdout: String?
    var versionError: String?
    var signatureDisplay = ""
    var verifyExit: Int32?
    if executable {
        let probed = runDoctorProcess(executable: choice.path, arguments: ["--version"],
                                      environment: doctorProbeEnvironment(), stdin: Data(),
                                      timeoutMs: 5_000, outputLimit: 64 * 1024)
        if let error = probed.launchError {
            versionError = "Version probe failed to start: \(error)"
        } else if probed.timedOut {
            versionError = "Version probe exceeded 5s."
        } else if probed.code != 0 {
            versionError = "Version probe exited \(probed.code)."
        } else if let text = String(data: probed.stdout, encoding: .utf8) {
            versionStdout = text
        } else {
            versionError = "Version probe output was not UTF-8."
        }
        if let signature = doctorCodesign(choice.path) {
            signatureDisplay = signature.display
            verifyExit = signature.verifyExit
        }
    }
    let binary = MCPDoctor.assessBinary(runningPath: running, resolvedPath: choice.path, source: choice.source,
                                         executable: executable, versionStdout: versionStdout, versionError: versionError,
                                         signatureDisplay: signatureDisplay, verifyExit: verifyExit)
    let exchange: (mcp: MCPDoctorMCPLayer, tool: MCPDoctorToolLayer)
    if binary.hardFailure {
        exchange = MCPDoctor.skippedProbe(reason: "Not started because the binary check failed.")
    } else {
        let clientVersion = binary.version ?? version
        let lines = MCPDoctor.requestLines(clientVersion: clientVersion)
        if lines.isEmpty {
            exchange = MCPDoctor.skippedProbe(reason: "Could not encode the MCP handshake.")
        } else {
            let stdin = Data((lines.joined(separator: "\n") + "\n").utf8)
            let probed = runDoctorProcess(executable: choice.path, arguments: ["mcp"],
                                          environment: doctorProbeEnvironment(), stdin: stdin,
                                          timeoutMs: 8_000, outputLimit: 2 * 1024 * 1024)
            let stdout = String(data: probed.stdout, encoding: .utf8)
            var transport = probed.launchError
            if probed.truncated { transport = transport.map { $0 + " MCP output exceeded 2 MiB." } ?? "MCP output exceeded 2 MiB." }
            if stdout == nil { transport = transport.map { $0 + " MCP output was not UTF-8." } ?? "MCP output was not UTF-8." }
            if probed.timedOut && stdout?.isEmpty != false && transport == nil {
                transport = "MCP stdio child exceeded 8s and was stopped."
            }
            exchange = MCPDoctor.assessExchange(stdout: stdout ?? "", timedOut: probed.timedOut,
                                                 childExit: probed.launchError == nil ? probed.code : nil,
                                                 transportError: transport)
        }
    }
    var mcp = exchange.mcp
    if let name = ProcessInfo.processInfo.environment["XYZLCU_SESSION"],
       !name.isEmpty, !name.contains("\n"), !name.utf8.contains(0) {
        mcp.detail += " XYZLCU_SESSION was not applied to this probe."
    }
    let report = MCPDoctor.assemble(binary: binary, mcp: mcp, tool: exchange.tool, registration: doctorRegistration())
    var payload = report.object
    payload["speedProfiles"] = SpeedProfile.allCases.map(\.rawValue)
    payload["speed"] = (SpeedProfile.resolve(cli: nil, inherited: nil, env: ProcessInfo.processInfo.environment["XYZLCU_SPEED"],
                                            ui: agentControlUISpeed()) ?? .normal).rawValue
    out(payload)
    if let summary = report.object["summary"] as? String {
        FileHandle.standardError.write(Data("xyzlcu doctor --mcp: \(summary)\n".utf8))
    }
    fflush(stdout)
    fflush(stderr)
    return report.exitCode
}

private func doctorUsageError(_ message: String) -> Int32 {
    out(["ok": false, "command": "doctor --mcp", "exitCode": 1, "error": message, "usage": "xyzlcu doctor --mcp"])
    FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    fflush(stdout)
    fflush(stderr)
    return 1
}

private func doctorExecutable(_ path: String) -> Bool {
    guard path.hasPrefix("/"), !path.contains("\0") else { return false }
    var info = stat()
    guard stat(path, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else { return false }
    return access(path, X_OK) == 0
}

private func doctorProbeEnvironment() -> [String: String] {
    var env: [String: String] = [:]
    for (key, value) in ProcessInfo.processInfo.environment {
        if key.hasPrefix("XYZLCU_") || key.contains("=") || key.utf8.contains(0) || value.utf8.contains(0) { continue }
        env[key] = value
    }
    env["XYZLCU_DAEMON"] = "0"
    env["XYZLCU_SOCKET"] = NSTemporaryDirectory() + "xyzlcu-doctor-\(getpid())-\(UUID().uuidString).sock"
    env["XYZLCU_PREWARM"] = "0"
    env["XYZLCU_STREAM"] = "0"
    env["XYZLCU_AUTO_RESTART"] = "0"
    env["XYZLCU_PROBE"] = "0"
    return env
}

private func doctorCodesign(_ path: String) -> (display: String, verifyExit: Int32)? {
    let binary = "/usr/bin/codesign"
    guard doctorExecutable(binary) else { return nil }
    let environment = ["PATH": "/usr/bin:/bin"]
    let displayRun = runDoctorProcess(executable: binary, arguments: ["-dvv", "--", path], environment: environment,
                                      stdin: Data(), timeoutMs: 5_000, outputLimit: 256 * 1024)
    let verify = runDoctorProcess(executable: binary, arguments: ["--verify", "--strict", "--", path], environment: environment,
                                  stdin: Data(), timeoutMs: 5_000, outputLimit: 64 * 1024)
    if displayRun.launchError != nil && verify.launchError != nil { return nil }
    let display = [displayRun.stderr, displayRun.stdout, verify.stderr, verify.stdout].compactMap { String(data: $0, encoding: .utf8) }.joined(separator: "\n")
    let verifyExit: Int32 = verify.timedOut ? 1 : (verify.launchError == nil ? verify.code : 1)
    return (display, verifyExit)
}

private func doctorRegistration() -> MCPDoctorRegistrationLayer {
    let resolved = MCPDoctorPaths.resolveHome(override: ProcessInfo.processInfo.environment["XYZLCU_DOCTOR_HOME"], fallback: NSHomeDirectory())
    guard let home = resolved.path else {
        return MCPDoctor.registrationUnavailable(message: resolved.error ?? "The doctor home is unavailable.")
    }
    guard let root = doctorRealPath(home) else {
        return MCPDoctor.registrationUnavailable(message: "Could not resolve the doctor home.")
    }
    var info = stat()
    guard stat(root, &info) == 0, (info.st_mode & S_IFMT) == S_IFDIR else {
        return MCPDoctor.registrationUnavailable(message: "The doctor home is not a directory.")
    }
    let codexPath = doctorJoin(home, ".codex/config.toml")
    let marketPath = doctorJoin(home, ".agents/plugins/marketplace.json")
    let cachePath = doctorJoin(home, ".codex/plugins")
    let codex = doctorReadFile(id: "codex-config", path: codexPath, root: root, limit: MCPDoctor.codexConfigByteLimit)
    let market = doctorReadFile(id: "agents-marketplace", path: marketPath, root: root, limit: MCPDoctor.marketplaceByteLimit)
    return MCPDoctor.assessRegistration(codex: codex, marketplace: market, cache: doctorReadCache(path: cachePath, root: root))
}

private func doctorJoin(_ root: String, _ relative: String) -> String {
    root.hasSuffix("/") ? root + relative : root + "/" + relative
}

private func doctorRealPath(_ path: String) -> String? {
    guard let pointer = realpath(path, nil) else { return nil }
    defer { free(pointer) }
    let text = String(cString: pointer)
    return text.hasPrefix("/") ? text : nil
}

private func doctorInside(_ root: String, _ path: String) -> Bool {
    path == root || path.hasPrefix(root == "/" ? "/" : root + "/")
}

private func doctorReadFile(id: String, path: String, root: String, limit: Int) -> MCPDoctorReadable {
    var link = stat()
    if lstat(path, &link) != 0 {
        return MCPDoctorReadable(id: id, path: path, present: false)
    }
    guard let real = doctorRealPath(path), doctorInside(root, real) else {
        return MCPDoctorReadable(id: id, path: path, present: true, error: "path escapes the doctor home")
    }
    var info = stat()
    guard stat(real, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else {
        return MCPDoctorReadable(id: id, path: path, present: true, error: "expected a regular file")
    }
    if info.st_size < 0 || info.st_size > off_t(limit) {
        return MCPDoctorReadable(id: id, path: path, present: true, error: "file exceeds the doctor size budget")
    }
    guard let data = FileManager.default.contents(atPath: real), data.count <= limit else {
        return MCPDoctorReadable(id: id, path: path, present: true, error: "could not read the file")
    }
    return MCPDoctorReadable(id: id, path: path, present: true, body: data)
}

private func doctorReadCache(path: String, root: String) -> MCPDoctorCacheFact {
    var link = stat()
    if lstat(path, &link) != 0 {
        return MCPDoctorCacheFact(path: path, present: false)
    }
    guard let real = doctorRealPath(path), doctorInside(root, real) else {
        return MCPDoctorCacheFact(path: path, present: true, error: "path escapes the doctor home")
    }
    var info = stat()
    guard stat(real, &info) == 0, (info.st_mode & S_IFMT) == S_IFDIR else {
        return MCPDoctorCacheFact(path: path, present: true, error: "expected a directory")
    }
    var paths: [String] = []
    var manifests: [MCPDoctorManifest] = []
    var visited = 0
    var note: String?
    func consider(_ relative: String) {
        if MCPDoctor.pathRegistersXYZLCU(relative) { paths.append(relative) }
    }
    func walk(_ directory: String, _ relative: String, _ depth: Int) {
        if visited >= MCPDoctor.cacheEntryLimit {
            note = "Scan stopped after \(MCPDoctor.cacheEntryLimit) entries."
            return
        }
        var names = [String]()
        if let listed = try? FileManager.default.contentsOfDirectory(atPath: directory) {
            names = listed.sorted()
        } else {
            note = "Could not list \(relative.isEmpty ? "the plugin cache" : relative)."
            return
        }
        for name in names {
            if visited >= MCPDoctor.cacheEntryLimit {
                note = "Scan stopped after \(MCPDoctor.cacheEntryLimit) entries."
                return
            }
            if name.isEmpty || name == "." || name == ".." || name.contains("\0") || name.contains("/") { continue }
            // Dependency and VCS clutter never holds a plugin registration; skipping it keeps
            // ordinary plugin caches under the bounded entry budget.
            if name == "node_modules" || name == ".git" { continue }
            let child = directory + "/" + name
            let rel = relative.isEmpty ? name : relative + "/" + name
            var entry = stat()
            let listed = lstat(child, &entry) == 0
            let entryIsDirectory = listed && (entry.st_mode & S_IFMT) == S_IFDIR
            // Inside a plugin version directory (cache/<marketplace>/<plugin>/<version>/),
            // bundled content such as skills/, assets/, README.md cannot register a server.
            // Still check the name for an xyzlcu path match, but do not spend scan budget on it.
            if depth >= 4 && !name.hasPrefix(".") && !(!entryIsDirectory && name.lowercased().hasSuffix(".json")) {
                consider(rel)
                continue
            }
            visited += 1
            consider(rel)
            if !listed { continue }
            let item = entry
            let kind = item.st_mode & S_IFMT
            if kind == S_IFLNK { continue }
            if kind == S_IFDIR {
                // Plugin manifests live at cache/<marketplace>/<plugin>/<version>/.codex-plugin/.
                // Below the version directory only descend into dot-metadata directories, so
                // bundled skills/assets/scripts do not consume the scan budget. The directory
                // name itself was already checked above for an xyzlcu path match.
                if depth < MCPDoctor.cacheDepthLimit && (depth < 4 || name.hasPrefix(".")) { walk(child, rel, depth + 1) }
                continue
            }
            guard kind == S_IFREG, name.lowercased().hasSuffix(".json") else { continue }
            if manifests.count >= MCPDoctor.cacheManifestLimit { continue }
            if item.st_size < 0 || item.st_size > off_t(MCPDoctor.manifestByteLimit) {
                note = (note ?? "") + " Skipped oversized \(rel)."
                continue
            }
            if let data = FileManager.default.contents(atPath: child), data.count <= MCPDoctor.manifestByteLimit {
                manifests.append(MCPDoctorManifest(relativePath: rel, data: data))
            }
        }
    }
    walk(real, "", 0)
    return MCPDoctorCacheFact(path: path, present: true, relativePaths: paths, manifests: manifests, note: note)
}

private func runDoctorProcess(executable: String, arguments: [String], environment: [String: String], stdin: Data,
                              timeoutMs: Int, outputLimit: Int) -> DoctorProcessResult {
    var result = DoctorProcessResult()
    guard doctorExecutable(executable), arguments.allSatisfy({ !$0.utf8.contains(0) }) else {
        result.launchError = "Cannot execute \(executable)."
        return result
    }
    guard let start = SocketExchangeBudget.monotonicMilliseconds() else {
        result.launchError = "Could not read the monotonic clock."
        return result
    }
    let deadline = start + Int64(timeoutMs)
    var inPipe: [Int32] = [-1, -1]
    var outPipe: [Int32] = [-1, -1]
    var errPipe: [Int32] = [-1, -1]
    func closePipe(_ pipe: inout [Int32]) {
        for index in 0..<pipe.count where pipe[index] >= 0 {
            close(pipe[index])
            pipe[index] = -1
        }
    }
    guard pipe(&inPipe) == 0, pipe(&outPipe) == 0, pipe(&errPipe) == 0,
          (inPipe + outPipe + errPipe).allSatisfy({ $0 >= 3 }),
          SocketExchangeBudget.nonblocking(inPipe[1]),
          SocketExchangeBudget.nonblocking(outPipe[0]),
          SocketExchangeBudget.nonblocking(errPipe[0]) else {
        closePipe(&inPipe); closePipe(&outPipe); closePipe(&errPipe)
        result.launchError = "Could not create the child pipes."
        return result
    }
    defer { closePipe(&inPipe); closePipe(&outPipe); closePipe(&errPipe) }
    var actions: posix_spawn_file_actions_t?
    guard posix_spawn_file_actions_init(&actions) == 0 else {
        result.launchError = "Could not prepare the child file actions."
        return result
    }
    defer { posix_spawn_file_actions_destroy(&actions) }
    var attributes: posix_spawnattr_t?
    guard posix_spawnattr_init(&attributes) == 0 else {
        result.launchError = "Could not prepare the child spawn attributes."
        return result
    }
    defer { posix_spawnattr_destroy(&attributes) }
    guard posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_CLOEXEC_DEFAULT)) == 0,
          posix_spawn_file_actions_adddup2(&actions, inPipe[0], STDIN_FILENO) == 0,
          posix_spawn_file_actions_adddup2(&actions, outPipe[1], STDOUT_FILENO) == 0,
          posix_spawn_file_actions_adddup2(&actions, errPipe[1], STDERR_FILENO) == 0 else {
        result.launchError = "Could not configure the child descriptors."
        return result
    }
    let argv = ([executable] + arguments).map { strdup($0) }
    let envPointers = environment.map { strdup("\($0.key)=\($0.value)") }
    defer { for pointer in argv + envPointers { free(pointer) } }
    guard argv.allSatisfy({ $0 != nil }), envPointers.allSatisfy({ $0 != nil }) else {
        result.launchError = "Could not allocate the child arguments."
        return result
    }
    var pid: pid_t = 0
    let spawned = posix_spawn(&pid, executable, &actions, &attributes, argv + [nil], envPointers + [nil])
    guard spawned == 0, pid > 0 else {
        result.launchError = "Child launch failed (\(spawned))."
        return result
    }
    close(inPipe[0]); inPipe[0] = -1
    close(outPipe[1]); outPipe[1] = -1
    close(errPipe[1]); errPipe[1] = -1
    if !stdin.isEmpty && !doctorWriteAll(inPipe[1], stdin, deadline: deadline) {
        result.launchError = "Could not write the child request."
    }
    close(inPipe[1]); inPipe[1] = -1
    var outEOF = false
    var errEOF = false
    var truncated = false
    var childStatus: Int32?
    let stderrLimit = 64 * 1024
    func reap() {
        guard childStatus == nil else { return }
        var status: Int32 = 0
        let waited = waitpid(pid, &status, WNOHANG)
        if waited == pid { childStatus = status }
    }
    func drain(_ fd: Int32, into data: inout Data, eof: inout Bool, limit: Int?) {
        while !eof && !truncated {
            var buffer = [UInt8](repeating: 0, count: 16 * 1024)
            let count = Darwin.read(fd, &buffer, buffer.count)
            if count == 0 { eof = true; return }
            if count < 0 {
                if errno == EINTR { continue }
                if errno == EAGAIN || errno == EWOULDBLOCK { return }
                eof = true
                return
            }
            if let limit {
                if data.count >= limit {
                    truncated = true
                    return
                }
                let room = limit - data.count
                if count > room {
                    data.append(buffer, count: room)
                    truncated = true
                    return
                }
                data.append(buffer, count: count)
            } else if data.count < stderrLimit {
                data.append(buffer, count: min(count, stderrLimit - data.count))
            }
        }
    }
    while result.launchError == nil && !truncated {
        reap()
        if !outEOF { drain(outPipe[0], into: &result.stdout, eof: &outEOF, limit: outputLimit) }
        if !errEOF { drain(errPipe[0], into: &result.stderr, eof: &errEOF, limit: nil) }
        if truncated { break }
        if outEOF && errEOF && childStatus != nil { break }
        guard let now = SocketExchangeBudget.monotonicMilliseconds(), now < deadline else {
            result.timedOut = true
            break
        }
        if !outEOF {
            _ = doctorReady(outPipe[0], deadline)
        } else if !errEOF {
            _ = doctorReady(errPipe[0], deadline)
        } else {
            usleep(10_000)
        }
    }
    result.truncated = truncated
    if childStatus == nil {
        _ = kill(pid, SIGTERM)
        let killDeadline = (SocketExchangeBudget.monotonicMilliseconds() ?? deadline) + 300
        while childStatus == nil, let now = SocketExchangeBudget.monotonicMilliseconds(), now < killDeadline {
            reap()
            if childStatus == nil { usleep(10_000) }
        }
        if childStatus == nil {
            _ = kill(pid, SIGKILL)
            var status: Int32 = 0
            var waited: pid_t = -1
            repeat { waited = waitpid(pid, &status, 0) } while waited < 0 && errno == EINTR
            if waited == pid { childStatus = status }
        }
    }
    if let status = childStatus {
        result.code = (status & 0x7f) == 0 ? (status >> 8) & 0xff : 1
    }
    return result
}

private func doctorReady(_ fd: Int32, _ deadline: Int64) -> Bool {
    guard let now = SocketExchangeBudget.monotonicMilliseconds(), now < deadline else { return false }
    var descriptor = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
    let wait = Int32(min(200, max(1, deadline - now)))
    let polled = poll(&descriptor, 1, wait)
    if polled < 0 { return errno == EINTR }
    return polled > 0 && descriptor.revents & Int16(POLLIN | POLLHUP | POLLERR | POLLNVAL) != 0
}

private func doctorWriteAll(_ fd: Int32, _ data: Data, deadline: Int64) -> Bool {
    data.withUnsafeBytes { raw in
        guard let base = raw.baseAddress else { return data.isEmpty }
        var offset = 0
        while offset < data.count {
            guard let now = SocketExchangeBudget.monotonicMilliseconds(), now < deadline else { return false }
            var descriptor = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
            let wait = Int32(min(200, max(1, deadline - now)))
            let polled = poll(&descriptor, 1, wait)
            if polled < 0 && errno == EINTR { continue }
            if polled <= 0 { continue }
            let count = Darwin.write(fd, base.advanced(by: offset), data.count - offset)
            if count > 0 { offset += count }
            else if count < 0 && (errno == EINTR || errno == EAGAIN || errno == EWOULDBLOCK) { continue }
            else { return false }
        }
        return true
    }
}
