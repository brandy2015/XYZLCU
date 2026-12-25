import AppKit
import Darwin
import Foundation

@MainActor
final class UpdateMonitor {
    static let shared = UpdateMonitor()
    static let didChangeNotification = Notification.Name("XYZLCUUpdateMonitorDidChange")
    private static let autoCheckKey = "xyzlcu.agent.autoCheckUpdates"

    var autoCheckEnabled: Bool {
        get { UserDefaults.standard.object(forKey: Self.autoCheckKey) as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: Self.autoCheckKey)
            NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
        }
    }

    private(set) var status: UpdateStatusRecord?
    private(set) var isChecking = false
    private(set) var isUpgrading = false
    private(set) var upgradeError: String?

    private var launchTimer: Timer?
    private var periodicTimer: Timer?
    private var started = false

    var currentVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.1.6"
    }

    var cachePath: String {
        if let override = ProcessInfo.processInfo.environment["XYZLCU_UPDATE_CACHE_PATH"],
           !override.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return (override as NSString).expandingTildeInPath
        }
        return UpdateConstants.defaultCachePath()
    }

    private init() {}

    func start() {
        guard !started else { return }
        started = true
        reloadCache()

        launchTimer = Timer.scheduledTimer(withTimeInterval: UpdateConstants.defaultLaunchCheckDelaySeconds, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.autoCheckEnabled else { return }
                self.checkNow(force: false)
            }
        }
        periodicTimer = Timer.scheduledTimer(withTimeInterval: UpdateConstants.defaultCheckIntervalSeconds, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.autoCheckEnabled else { return }
                self.checkNow(force: false)
            }
        }
    }

    func reloadCache() {
        if let cached = UpdateStatusRecord.readCache(from: cachePath) {
            status = cached.reconciled(withCurrentVersion: currentVersion)
            NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
        }
    }

    func checkNow(force: Bool = true) {
        guard !isChecking, !isUpgrading else { return }
        let env = ProcessInfo.processInfo.environment
        let repo = env["XYZLCU_UPDATE_REPO"] ?? UpdateConstants.defaultRepo
        let overrideURL = env["XYZLCU_UPDATE_API_URL"]
        guard let url = UpdateConstants.releaseAPIURL(repo: repo, overrideURL: overrideURL) else {
            return
        }
        let runningVersion = currentVersion
        let targetCache = cachePath
        let previous = status

        isChecking = true
        if force { upgradeError = nil }
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 12
        let session = URLSession(configuration: config)
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.setValue("XYZLCU/\(runningVersion)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")

        let task = session.dataTask(with: request) { data, response, error in
            defer { session.invalidateAndCancel() }
            let record: UpdateStatusRecord
            if let error {
                record = UpdateStatusRecord.failed(
                    currentVersion: runningVersion,
                    error: error.localizedDescription,
                    previous: previous
                )
            } else if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                record = UpdateStatusRecord.failed(
                    currentVersion: runningVersion,
                    error: "HTTP \(http.statusCode)",
                    previous: previous
                )
            } else if let data {
                switch GitHubReleaseInfo.parse(jsonData: data) {
                case .success(let release):
                    record = UpdateStatusRecord.evaluate(currentVersion: runningVersion, release: release)
                case .failure(let policyError):
                    record = UpdateStatusRecord.failed(
                        currentVersion: runningVersion,
                        error: policyError.description,
                        previous: previous
                    )
                }
            } else {
                record = UpdateStatusRecord.failed(
                    currentVersion: runningVersion,
                    error: "Empty response",
                    previous: previous
                )
            }
            try? UpdateStatusRecord.writeCache(record, to: targetCache)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.status = record
                    self.isChecking = false
                    NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
                }
            }
        }
        task.resume()
    }

    func openReleaseNotes() {
        let fallback = "https://github.com/\(UpdateConstants.defaultRepo)/releases"
        let raw = status?.releaseUrl ?? fallback
        guard let url = URL(string: raw) else { return }
        NSWorkspace.shared.open(url)
    }

    func startUpgrade(preferredCLIPath: String? = nil) {
        guard !isUpgrading else { return }
        let candidates = [
            preferredCLIPath,
            NSHomeDirectory() + "/.local/bin/xyzlcu",
            "/usr/local/bin/xyzlcu",
            "/opt/homebrew/bin/xyzlcu",
        ].compactMap { $0 }
        guard let cli = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            upgradeError = "xyzlcu CLI not found (~/.local/bin/xyzlcu)"
            NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
            return
        }

        let dir = NSHomeDirectory() + "/.xyzlcu"
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let logPath = dir + "/last-upgrade.json"
        try? FileManager.default.removeItem(atPath: logPath)

        isUpgrading = true
        upgradeError = nil
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)

        // Detach into a new session (POSIX_SPAWN_SETSID) so install.sh quitting the old
        // XYZLCU.app cannot terminate the upgrader mid-flight.
        var attr: posix_spawnattr_t? = nil
        posix_spawnattr_init(&attr)
        defer { posix_spawnattr_destroy(&attr) }
        posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETSID))

        let shellPath = "/bin/sh"
        let script = "\"$1\" upgrade --yes --json > \"$2\" 2>&1"
        let args = [shellPath, "-c", script, "xyzlcu-upgrade", cli, logPath]
        let argv: [UnsafeMutablePointer<CChar>?] = args.map { strdup($0) } + [nil]
        defer { for p in argv { free(p) } }

        var pid: pid_t = 0
        let rc = argv.withUnsafeBufferPointer { buffer in
            posix_spawn(&pid, shellPath, nil, &attr, buffer.baseAddress, environ)
        }
        guard rc == 0 else {
            isUpgrading = false
            upgradeError = String(cString: strerror(rc))
            NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
            return
        }

        // Watch the detached child: if verification/download fails BEFORE install.sh quits
        // this app, report the error back to the UI immediately.
        let childPid = pid
        DispatchQueue.global(qos: .utility).async {
            var exitStatus: Int32 = 0
            while waitpid(childPid, &exitStatus, 0) < 0 && errno == EINTR {}
            let ok = (exitStatus & 0x7f) == 0 && ((exitStatus >> 8) & 0xff) == 0
            var parsedError: String?
            if !ok {
                if let data = try? Data(contentsOf: URL(fileURLWithPath: logPath)),
                   let text = String(data: data, encoding: .utf8) {
                    if let firstLine = text.split(whereSeparator: \.isNewline).first,
                       let lineData = String(firstLine).data(using: .utf8),
                       let obj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                       let msg = obj["error"] as? String, !msg.isEmpty {
                        parsedError = msg
                    } else {
                        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        parsedError = trimmed.isEmpty ? "Upgrade exited with status \((exitStatus >> 8) & 0xff)" : String(trimmed.prefix(180))
                    }
                } else {
                    parsedError = "Upgrade failed (exit \((exitStatus >> 8) & 0xff))"
                }
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.isUpgrading = false
                    self.upgradeError = parsedError
                    self.reloadCache()
                    NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
                }
            }
        }
    }
}
