import CryptoKit
import Darwin
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

private struct UpdateCLIOptions {
    var apply: Bool
    var force: Bool = false
    var assumeYes: Bool = false
    var jsonOutput: Bool = true
    var allowAdHoc: Bool = false
    var archivePath: String?
    var checksumsPath: String?
}

private enum UpdateCommandError: Error, CustomStringConvertible {
    case usage(String)
    case network(String)
    case verification(String)
    case installFailed(String)

    var description: String {
        switch self {
        case .usage(let m): return m
        case .network(let m): return m
        case .verification(let m): return m
        case .installFailed(let m): return m
        }
    }

    var code: String {
        switch self {
        case .usage: return "UPDATE_USAGE_ERROR"
        case .network: return "UPDATE_NETWORK_ERROR"
        case .verification: return "UPDATE_VERIFICATION_FAILED"
        case .installFailed: return "UPDATE_INSTALL_FAILED"
        }
    }
}

func runUpdateCommand(_ argv: [String], invokedAsUpgrade: Bool) -> Int32 {
    signal(SIGPIPE, SIG_IGN)
    var cacheWrite = UpdateStatusRecord.CacheWrite.notAttempted
    do {
        let options = try parseUpdateOptions(argv, invokedAsUpgrade: invokedAsUpgrade)
        if options.apply {
            return try performUpgrade(options, cacheWrite: &cacheWrite)
        } else {
            return try performUpdateCheck(options, cacheWrite: &cacheWrite)
        }
    } catch let error as UpdateCommandError {
        emitUpdateError(code: error.code, message: error.description, cacheWrite: cacheWrite)
        return error.code == "UPDATE_USAGE_ERROR" ? 2 : 1
    } catch {
        emitUpdateError(code: "UPDATE_ERROR", message: String(describing: error), cacheWrite: cacheWrite)
        return 1
    }
}

private func parseUpdateOptions(_ argv: [String], invokedAsUpgrade: Bool) throws -> UpdateCLIOptions {
    var options = UpdateCLIOptions(apply: invokedAsUpgrade)
    var i = 0
    while i < argv.count {
        let arg = argv[i]
        switch arg {
        case "check", "--check":
            options.apply = false
        case "apply", "--apply":
            options.apply = true
        case "--yes", "-y":
            options.assumeYes = true
        case "--force":
            options.force = true
        case "--json":
            options.jsonOutput = true
        case "--allow-adhoc":
            options.allowAdHoc = true
        case "--archive":
            i += 1
            guard i < argv.count, !argv[i].isEmpty else {
                throw UpdateCommandError.usage("--archive 需要一个本地 zip 路径")
            }
            options.archivePath = argv[i]
            options.apply = true
        case "--checksums":
            i += 1
            guard i < argv.count, !argv[i].isEmpty else {
                throw UpdateCommandError.usage("--checksums 需要一个 SHA256SUMS 文件路径")
            }
            options.checksumsPath = argv[i]
        case "-h", "--help", "help":
            emitUpdateHelp()
            exit(0)
        default:
            throw UpdateCommandError.usage("未知参数: \(arg)（用法: xyzlcu update [--check|--apply] [--json] | xyzlcu upgrade [--yes] [--force] [--json]）")
        }
        i += 1
    }
    if options.checksumsPath != nil && options.archivePath == nil {
        throw UpdateCommandError.usage("--checksums 必须与 --archive 一起使用")
    }
    return options
}

private func emitUpdateHelp() {
    let text = """
    xyzlcu update / upgrade — GitHub Release 版本监控与一键校验升级

    用法:
      xyzlcu update [--check] [--json]
      xyzlcu upgrade [--yes] [--force] [--check] [--json]
      xyzlcu update --apply [--yes] [--force] [--json]
      xyzlcu upgrade --archive <local.zip> --checksums <SHA256SUMS> [--allow-adhoc] [--yes] [--json]

    环境变量（用于离线或自定义仓库测试）:
      XYZLCU_UPDATE_REPO               默认 brandy2015/XYZLCU
      XYZLCU_UPDATE_API_URL            覆盖 GitHub Releases Latest API URL
      XYZLCU_UPDATE_CACHE_PATH         覆盖状态缓存路径（默认 ~/.xyzlcu/update-status.json）
      XYZLCU_UPDATE_EXPECTED_TEAM_ID   覆盖期望的 Developer ID Team ID（默认 9GZYHL8TWB）
    """
    FileHandle.standardOutput.write(Data((text + "\n").utf8))
}

private func updateCachePath() -> String {
    if let override = ProcessInfo.processInfo.environment["XYZLCU_UPDATE_CACHE_PATH"],
       !override.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        return (override as NSString).expandingTildeInPath
    }
    return UpdateConstants.defaultCachePath()
}

private func expectedTeamID() -> String {
    if let override = ProcessInfo.processInfo.environment["XYZLCU_UPDATE_EXPECTED_TEAM_ID"],
       !override.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        return override.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    return UpdateConstants.expectedTeamID
}

private func releaseAPIURL() throws -> URL {
    let env = ProcessInfo.processInfo.environment
    let repo = env["XYZLCU_UPDATE_REPO"] ?? UpdateConstants.defaultRepo
    let overrideURL = env["XYZLCU_UPDATE_API_URL"]
    guard let url = UpdateConstants.releaseAPIURL(repo: repo, overrideURL: overrideURL) else {
        throw UpdateCommandError.usage("无效的更新 API URL 或仓库名（repo=\(repo)）")
    }
    return url
}

private func emitUpdateError(code: String, message: String, cacheWrite: UpdateStatusRecord.CacheWrite) {
    out(["ok": false, "code": code, "error": message, "cacheWrite": cacheWrite.rawValue])
    errOut("error: \(message)")
}

private func statusDictionary(_ record: UpdateStatusRecord, cachePath: String,
                              cacheWrite: UpdateStatusRecord.CacheWrite) -> [String: Any] {
    var dict: [String: Any] = [
        "ok": record.error == nil,
        "currentVersion": record.currentVersion,
        "updateAvailable": record.updateAvailable,
        "checkedAt": record.checkedAt,
        "expectedTeamId": record.expectedTeamId,
        "cachePath": cachePath,
        "cacheWrite": cacheWrite.rawValue,
    ]
    if let v = record.latestVersion { dict["latestVersion"] = v }
    if let v = record.releaseUrl { dict["releaseUrl"] = v }
    if let v = record.assetName { dict["assetName"] = v }
    if let v = record.assetUrl { dict["assetUrl"] = v }
    if let v = record.checksumsUrl { dict["checksumsUrl"] = v }
    if let v = record.publishedAt { dict["publishedAt"] = v }
    if let v = record.notes { dict["notes"] = v }
    if let v = record.error { dict["error"] = v }
    return dict
}

// MARK: - Synchronous HTTP helpers (ephemeral URLSession with strict timeout)

private final class SyncFetchBox<T>: @unchecked Sendable {
    var value: Result<T, Error>?
}

private func fetchURLData(_ url: URL, accept: String? = nil, timeout: TimeInterval = 10) throws -> Data {
    if url.isFileURL {
        do {
            return try Data(contentsOf: url)
        } catch {
            throw UpdateCommandError.network("读取本地文件失败 \(url.path): \(error.localizedDescription)")
        }
    }
    let config = URLSessionConfiguration.ephemeral
    config.timeoutIntervalForRequest = timeout
    config.timeoutIntervalForResource = timeout
    let session = URLSession(configuration: config)
    defer { session.invalidateAndCancel() }

    var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
    request.setValue("XYZLCU/\(version)", forHTTPHeaderField: "User-Agent")
    if let accept {
        request.setValue(accept, forHTTPHeaderField: "Accept")
    }

    let box = SyncFetchBox<Data>()
    let sem = DispatchSemaphore(value: 0)
    let task = session.dataTask(with: request) { data, response, error in
        defer { sem.signal() }
        if let error {
            box.value = .failure(UpdateCommandError.network("网络请求失败 (\(url.absoluteString)): \(error.localizedDescription)"))
            return
        }
        guard let http = response as? HTTPURLResponse else {
            box.value = .failure(UpdateCommandError.network("无效的 HTTP 响应: \(url.absoluteString)"))
            return
        }
        guard (200...299).contains(http.statusCode), let data else {
            box.value = .failure(UpdateCommandError.network("HTTP \(http.statusCode) 请求失败: \(url.absoluteString)"))
            return
        }
        box.value = .success(data)
    }
    task.resume()
    if sem.wait(timeout: .now() + timeout + 2) == .timedOut {
        task.cancel()
        throw UpdateCommandError.network("请求超时 (\(Int(timeout))s): \(url.absoluteString)")
    }
    guard let result = box.value else {
        throw UpdateCommandError.network("请求未返回结果: \(url.absoluteString)")
    }
    return try result.get()
}

private func downloadURLToFile(_ url: URL, destination: URL, timeout: TimeInterval = 120) throws {
    if url.isFileURL {
        do {
            try FileManager.default.copyItem(at: url, to: destination)
            return
        } catch {
            throw UpdateCommandError.network("复制本地归档失败 \(url.path): \(error.localizedDescription)")
        }
    }
    let config = URLSessionConfiguration.ephemeral
    config.timeoutIntervalForRequest = 30
    config.timeoutIntervalForResource = timeout
    let session = URLSession(configuration: config)
    defer { session.invalidateAndCancel() }

    var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
    request.setValue("XYZLCU/\(version)", forHTTPHeaderField: "User-Agent")

    let box = SyncFetchBox<Void>()
    let sem = DispatchSemaphore(value: 0)
    let task = session.downloadTask(with: request) { tempURL, response, error in
        defer { sem.signal() }
        if let error {
            box.value = .failure(UpdateCommandError.network("下载失败 (\(url.absoluteString)): \(error.localizedDescription)"))
            return
        }
        guard let http = response as? HTTPURLResponse else {
            box.value = .failure(UpdateCommandError.network("下载响应无效: \(url.absoluteString)"))
            return
        }
        guard (200...299).contains(http.statusCode), let tempURL else {
            box.value = .failure(UpdateCommandError.network("下载失败 HTTP \(http.statusCode): \(url.absoluteString)"))
            return
        }
        do {
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.moveItem(at: tempURL, to: destination)
            box.value = .success(())
        } catch {
            box.value = .failure(UpdateCommandError.network("保存下载文件失败: \(error.localizedDescription)"))
        }
    }
    task.resume()
    if sem.wait(timeout: .now() + timeout + 5) == .timedOut {
        task.cancel()
        throw UpdateCommandError.network("下载超时 (\(Int(timeout))s): \(url.absoluteString)")
    }
    guard let result = box.value else {
        throw UpdateCommandError.network("下载未返回结果: \(url.absoluteString)")
    }
    try result.get()
}

// MARK: - Check

private func fetchLatestReleaseRecord(cacheWrite: inout UpdateStatusRecord.CacheWrite) throws -> UpdateStatusRecord {
    let cachePath = updateCachePath()
    let teamID = expectedTeamID()
    let apiURL = try releaseAPIURL()
    let previous = UpdateStatusRecord.readCache(from: cachePath)
    do {
        let data = try fetchURLData(apiURL, accept: "application/vnd.github+json", timeout: 10)
        switch GitHubReleaseInfo.parse(jsonData: data) {
        case .success(let release):
            let record = UpdateStatusRecord.evaluate(
                currentVersion: version,
                release: release,
                checkedAt: UpdateStatusRecord.iso8601Now(),
                expectedTeamId: teamID
            )
            cacheWrite = record.persistCache(to: cachePath)
            return record
        case .failure(let policyError):
            // The shared error path below records the failure once.
            throw UpdateCommandError.network(policyError.description)
        }
    } catch let err as UpdateCommandError {
        let failed = UpdateStatusRecord.failed(
            currentVersion: version,
            error: err.description,
            checkedAt: UpdateStatusRecord.iso8601Now(),
            expectedTeamId: teamID,
            previous: previous
        )
        cacheWrite = failed.persistCache(to: cachePath)
        throw err
    }
}

private func performUpdateCheck(_ options: UpdateCLIOptions, cacheWrite: inout UpdateStatusRecord.CacheWrite) throws -> Int32 {
    let cachePath = updateCachePath()
    let record = try fetchLatestReleaseRecord(cacheWrite: &cacheWrite)
    out(statusDictionary(record, cachePath: cachePath, cacheWrite: cacheWrite))
    return 0
}

// MARK: - Verified Upgrade

private func computeSHA256Hex(fileURL: URL) throws -> String {
    let handle = try FileHandle(forReadingFrom: fileURL)
    defer { try? handle.close() }
    var hasher = SHA256()
    while true {
        let chunk = handle.readData(ofLength: 64 * 1024)
        if chunk.isEmpty { break }
        hasher.update(data: chunk)
    }
    let digest = hasher.finalize()
    return digest.map { String(format: "%02x", $0) }.joined()
}

private struct ProcessCapture {
    var status: Int32
    var stdout: String
    var stderr: String
}

private func runSubprocess(executable: String,
                           arguments: [String],
                           workingDirectory: String? = nil,
                           environment: [String: String]? = nil,
                           timeout: TimeInterval = 120) throws -> ProcessCapture {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: executable)
    task.arguments = arguments
    if let workingDirectory {
        task.currentDirectoryURL = URL(fileURLWithPath: workingDirectory)
    }
    if let environment {
        task.environment = environment
    }
    let outPipe = Pipe()
    let errPipe = Pipe()
    task.standardOutput = outPipe
    task.standardError = errPipe
    try task.run()

    let timedOutBox = SyncFetchBox<Bool>()
    let timer = DispatchWorkItem {
        if task.isRunning {
            timedOutBox.value = .success(true)
            task.terminate()
        }
    }
    DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout, execute: timer)

    let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
    let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
    task.waitUntilExit()
    timer.cancel()

    if case .success(true) = timedOutBox.value {
        throw UpdateCommandError.installFailed("子进程超时 (\(Int(timeout))s): \(executable)")
    }
    return ProcessCapture(
        status: task.terminationStatus,
        stdout: String(decoding: outData, as: UTF8.self),
        stderr: String(decoding: errData, as: UTF8.self)
    )
}

private func locateExtractedPayload(in extractRoot: URL) -> URL? {
    let fm = FileManager.default
    let required = ["xyzlcu", "xyzlcu-core", "XYZLCU.app", "install.sh", "install_pair.py"]
    func hasAllRequired(_ dir: URL) -> Bool {
        for name in required {
            if !fm.fileExists(atPath: dir.appendingPathComponent(name).path) {
                return false
            }
        }
        return true
    }
    if hasAllRequired(extractRoot) { return extractRoot }
    guard let entries = try? fm.contentsOfDirectory(at: extractRoot, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else {
        return nil
    }
    for entry in entries {
        if hasAllRequired(entry) { return entry }
    }
    return nil
}

private func verifyExtractedBinaries(in payloadDir: URL, expectedTeamID: String, allowAdHoc: Bool) throws -> String {
    let targets = ["xyzlcu", "xyzlcu-core", "XYZLCU.app"]
    var observedTeam = expectedTeamID
    for name in targets {
        let targetPath = payloadDir.appendingPathComponent(name).path
        let strict = try runSubprocess(
            executable: "/usr/bin/codesign",
            arguments: ["--verify", "--deep", "--strict", targetPath],
            timeout: 30
        )
        guard strict.status == 0 else {
            throw UpdateCommandError.verification("\(name) codesign 严格校验失败: \(strict.stderr.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
        let details = try runSubprocess(
            executable: "/usr/bin/codesign",
            arguments: ["-dvv", targetPath],
            timeout: 30
        )
        guard details.status == 0 else {
            throw UpdateCommandError.verification("\(name) codesign -dvv 读取失败: \(details.stderr.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
        let combined = details.stderr + "\n" + details.stdout
        switch UpdateVerification.verifyCodesignDetails(combined, expectedTeamID: expectedTeamID, allowAdHoc: allowAdHoc) {
        case .success(let inspection):
            if let t = inspection.teamIdentifier { observedTeam = t }
            else if allowAdHoc { observedTeam = "ad-hoc" }
        case .failure(let policyError):
            throw UpdateCommandError.verification("\(name) 签名身份校验失败: \(policyError.description)")
        }
    }
    return observedTeam
}

private func probeInstalledVersion(in binDir: String) -> String? {
    let corePath = (binDir as NSString).appendingPathComponent("xyzlcu-core")
    guard FileManager.default.isExecutableFile(atPath: corePath) else { return nil }
    var env = ProcessInfo.processInfo.environment
    env["XYZLCU_DAEMON"] = "0"
    guard let res = try? runSubprocess(executable: corePath, arguments: ["--version"], environment: env, timeout: 10),
          res.status == 0 else { return nil }
    let trimmed = res.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.hasPrefix("xyzlcu ") {
        return String(trimmed.dropFirst("xyzlcu ".count)).trimmingCharacters(in: .whitespacesAndNewlines)
    }
    return SemanticVersion(parsing: trimmed)?.description
}

private func performUpgrade(_ options: UpdateCLIOptions, cacheWrite: inout UpdateStatusRecord.CacheWrite) throws -> Int32 {
    let cachePath = updateCachePath()
    let teamID = expectedTeamID()
    let fromVersion = version

    let archiveFileName: String
    let remoteArchiveURL: URL?
    let remoteChecksumsURL: URL?
    var targetVersion: String?
    var releaseURL: String?
    var publishedAt: String?
    var notes: String?

    if let localArchive = options.archivePath {
        let expandedArchive = (localArchive as NSString).expandingTildeInPath
        guard FileManager.default.fileExists(atPath: expandedArchive) else {
            throw UpdateCommandError.verification("找不到本地归档文件: \(expandedArchive)")
        }
        guard let localChecksums = options.checksumsPath else {
            throw UpdateCommandError.verification("使用 --archive 时必须同时提供 --checksums <SHA256SUMS> 以进行 SHA-256 校验")
        }
        let expandedChecksums = (localChecksums as NSString).expandingTildeInPath
        guard FileManager.default.fileExists(atPath: expandedChecksums) else {
            throw UpdateCommandError.verification("找不到本地校验文件: \(expandedChecksums)")
        }
        archiveFileName = (expandedArchive as NSString).lastPathComponent
        remoteArchiveURL = URL(fileURLWithPath: expandedArchive)
        remoteChecksumsURL = URL(fileURLWithPath: expandedChecksums)
    } else {
        let record = try fetchLatestReleaseRecord(cacheWrite: &cacheWrite)
        if !record.updateAvailable && !options.force {
            var payload = statusDictionary(record, cachePath: cachePath, cacheWrite: cacheWrite)
            payload["upgraded"] = false
            payload["upToDate"] = true
            payload["fromVersion"] = fromVersion
            payload["toVersion"] = record.latestVersion ?? fromVersion
            out(payload)
            return 0
        }
        guard let assetName = record.assetName,
              let assetUrlStr = record.assetUrl,
              let assetURL = URL(string: assetUrlStr) else {
            throw UpdateCommandError.verification("Release 缺少 universal zip 下载地址")
        }
        guard let sumsUrlStr = record.checksumsUrl,
              let sumsURL = URL(string: sumsUrlStr) else {
            throw UpdateCommandError.verification("Release 缺少 SHA256SUMS 文件，拒绝未经校验的安装")
        }
        archiveFileName = assetName
        remoteArchiveURL = assetURL
        remoteChecksumsURL = sumsURL
        targetVersion = record.latestVersion
        releaseURL = record.releaseUrl
        publishedAt = record.publishedAt
        notes = record.notes
    }

    // Create temp working directory and guarantee cleanup on exit/failure.
    let tempBase = "/tmp/xyzlcu-upgrade-\(UUID().uuidString.prefix(8))"
    let tempDirURL = URL(fileURLWithPath: tempBase, isDirectory: true)
    try FileManager.default.createDirectory(at: tempDirURL, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    defer { try? FileManager.default.removeItem(at: tempDirURL) }

    let zipURL = tempDirURL.appendingPathComponent(archiveFileName)
    let sumsURL = tempDirURL.appendingPathComponent("SHA256SUMS")
    guard let archiveSource = remoteArchiveURL, let sumsSource = remoteChecksumsURL else {
        throw UpdateCommandError.verification("缺少升级源文件")
    }

    // 1. Download/copy archive and SHA256SUMS
    try downloadURLToFile(sumsSource, destination: sumsURL, timeout: 30)
    try downloadURLToFile(archiveSource, destination: zipURL, timeout: 120)

    // 2. Strict SHA-256 verification (fail closed)
    let checksumsText: String
    do {
        checksumsText = try String(contentsOf: sumsURL, encoding: .utf8)
    } catch {
        throw UpdateCommandError.verification("无法读取 SHA256SUMS: \(error.localizedDescription)")
    }
    let actualSHA = try computeSHA256Hex(fileURL: zipURL)
    let verifiedSHA: String
    switch UpdateVerification.verifySHA256(actualHex: actualSHA, checksumsText: checksumsText, assetName: archiveFileName) {
    case .success(let digest):
        verifiedSHA = digest
    case .failure(let err):
        throw UpdateCommandError.verification(err.description)
    }

    // 3. Extract zip and validate required files
    let extractURL = tempDirURL.appendingPathComponent("extracted", isDirectory: true)
    try FileManager.default.createDirectory(at: extractURL, withIntermediateDirectories: true)
    let unzipRes = try runSubprocess(
        executable: "/usr/bin/unzip",
        arguments: ["-q", zipURL.path, "-d", extractURL.path],
        timeout: 60
    )
    guard unzipRes.status == 0 else {
        throw UpdateCommandError.verification("解压失败: \(unzipRes.stderr.trimmingCharacters(in: .whitespacesAndNewlines))")
    }
    guard let payloadDir = locateExtractedPayload(in: extractURL) else {
        throw UpdateCommandError.verification("归档缺少必要文件（需要 xyzlcu、xyzlcu-core、XYZLCU.app、install.sh、install_pair.py）")
    }

    // 4. Strict codesign verification on xyzlcu, xyzlcu-core, and XYZLCU.app (fail closed)
    let verifiedTeam = try verifyExtractedBinaries(
        in: payloadDir,
        expectedTeamID: teamID,
        allowAdHoc: options.allowAdHoc
    )

    // 5. Check whether the standard resident daemon (~/.xyzlcu/sock) is running before install
    let sock = socketPath()
    let isDemoSock = sock.contains("xyzlcu-demo-")
    let daemonWasRunning: Bool
    if isDemoSock {
        daemonWasRunning = false
    } else if let fd = connectDaemon(sock) {
        close(fd)
        daemonWasRunning = true
    } else {
        daemonWasRunning = lockHolder(sock) != nil
    }

    // 6. Run extracted ./install.sh
    let installScript = payloadDir.appendingPathComponent("install.sh").path
    let installRes = try runSubprocess(
        executable: "/bin/bash",
        arguments: [installScript],
        workingDirectory: payloadDir.path,
        environment: ProcessInfo.processInfo.environment,
        timeout: 120
    )
    guard installRes.status == 0 else {
        let detail = (installRes.stderr + "\n" + installRes.stdout).trimmingCharacters(in: .whitespacesAndNewlines)
        throw UpdateCommandError.installFailed("install.sh 执行失败 (exit \(installRes.status)): \(detail)")
    }

    // 7. Determine installed binDir & installed version
    let binDir = ProcessInfo.processInfo.environment["XYZLCU_BIN_DIR"]
        ?? ((NSHomeDirectory() as NSString).appendingPathComponent(".local/bin"))
    let installedVersion = probeInstalledVersion(in: binDir) ?? targetVersion ?? fromVersion

    // 8. Restart resident daemon on ~/.xyzlcu/sock if it was running
    var daemonRestarted = false
    if daemonWasRunning {
        _ = stopDaemon(quiet: true)
        let newCore = (binDir as NSString).appendingPathComponent("xyzlcu-core")
        if FileManager.default.isExecutableFile(atPath: newCore) {
            var env = ProcessInfo.processInfo.environment
            env["XYZLCU_DAEMON"] = "0"
            if let startRes = try? runSubprocess(executable: newCore, arguments: ["serve", "--background"], environment: env, timeout: 15),
               startRes.status == 0 {
                daemonRestarted = true
            }
        }
    }

    // 9. Refresh ~/.xyzlcu/update-status.json
    let updatedRecord = UpdateStatusRecord(
        currentVersion: installedVersion,
        latestVersion: targetVersion ?? installedVersion,
        updateAvailable: false,
        releaseUrl: releaseURL,
        assetName: archiveFileName,
        assetUrl: remoteArchiveURL?.isFileURL == false ? remoteArchiveURL?.absoluteString : nil,
        checksumsUrl: remoteChecksumsURL?.isFileURL == false ? remoteChecksumsURL?.absoluteString : nil,
        publishedAt: publishedAt,
        notes: notes,
        checkedAt: UpdateStatusRecord.iso8601Now(),
        expectedTeamId: teamID,
        error: nil
    )
    cacheWrite = updatedRecord.persistCache(to: cachePath)

    out([
        "ok": true,
        "upgraded": true,
        "upToDate": false,
        "fromVersion": fromVersion,
        "toVersion": installedVersion,
        "verifiedSha256": verifiedSHA,
        "verifiedTeamId": verifiedTeam,
        "daemonRestarted": daemonRestarted,
        "cachePath": cachePath,
        "cacheWrite": cacheWrite.rawValue,
    ])
    return 0
}
