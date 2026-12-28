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
    private(set) var cacheWrite: UpdateStatusRecord.CacheWrite = .notAttempted

    private var launchTimer: Timer?
    private var periodicTimer: Timer?
    private var started = false
    private var pendingCacheRead: UUID?

    var currentVersion: String {
        AppVersionInfo.shortVersion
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
        guard !isChecking, !isUpgrading else { return }
        let ticket = UUID(), path = cachePath
        pendingCacheRead = ticket
        DispatchQueue.global(qos: .utility).async {
            let cached = UpdateStatusRecord.readCache(from: path)
            DispatchQueue.main.async { self.applyCachedStatus(cached, ticket: ticket) }
        }
    }

    private func applyCachedStatus(_ cached: UpdateStatusRecord?, ticket: UUID) {
        guard pendingCacheRead == ticket else { return }
        pendingCacheRead = nil
        guard let cached, !isChecking, !isUpgrading else { return }
        status = cached.reconciled(withCurrentVersion: currentVersion)
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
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
        let priorStatus = status

        pendingCacheRead = nil
        isChecking = true
        cacheWrite = .notAttempted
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
            let previous = priorStatus ?? UpdateStatusRecord.readCache(from: targetCache)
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
            let persisted = record.persistCache(to: targetCache)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.status = record
                    self.cacheWrite = persisted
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
        let candidates = [
            preferredCLIPath,
            NSHomeDirectory() + "/.local/bin/xyzlcu",
            "/usr/local/bin/xyzlcu",
            "/opt/homebrew/bin/xyzlcu",
        ].compactMap { $0 }
        let dir = NSHomeDirectory() + "/.xyzlcu"
        beginUpgrade(candidates: candidates, directory: dir)
    }

    private func beginUpgrade(candidates: [String], directory dir: String) {
        guard !isUpgrading else { return }
        pendingCacheRead = nil
        isUpgrading = true
        upgradeError = nil
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)

        // Filesystem checks, detached process lifetime and bounded log reads
        // stay off the main actor. Only a closed set of outcomes crosses back.
        DispatchQueue.global(qos: .utility).async {
            let failure: UpgradeFailure?
            if let cli = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) {
                failure = AgentUpgradeRunner.run(cli: cli, directory: dir)
            } else {
                failure = .missingCLI
            }
            DispatchQueue.main.async {
                self.isUpgrading = false
                self.upgradeError = failure.map(Self.description)
                self.reloadCache()
                NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
            }
        }
    }
}

private extension UpdateMonitor {
    static func description(_ failure: UpgradeFailure) -> String {
        if case let .status(code) = failure { return L10n.f(failure.localizationKey, code) }
        return L10n.t(failure.localizationKey)
    }
}
