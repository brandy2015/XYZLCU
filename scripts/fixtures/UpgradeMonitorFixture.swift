// Appended to UpdateMonitor.swift in an isolated test target. The real
// candidate resolver is never called. Only the fixture executable is passed.
enum AppVersionInfo {
    static let shortVersion = "fixture"
}

@main
enum UpgradeMonitorFixture {
    @MainActor
    static func main() async throws {
        try await UpdateMonitor.checkFixture()
    }
}

private extension UpdateMonitor {
    static func checkFixture() async throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        var home = stat(), scratch = stat()
        guard stat(NSHomeDirectory(), &home) == 0, stat(root.path, &scratch) == 0,
              scratch.st_dev == home.st_dev, scratch.st_ino == home.st_ino,
              scratch.st_uid == geteuid(), scratch.st_mode & 0o077 == 0 else { exit(10) }
        guard L10n.verifyAllLocalizations() else { exit(15) }
        let tool = root.appendingPathComponent("fixture 'cli' $value").path
        let output = root.appendingPathComponent("ui-state").path
        let monitor = UpdateMonitor.shared
        let categories: [UpgradeFailure] = [.missingCLI, .launch, .output, .active, .usage, .network,
                                             .verification, .installation, .status(37), .uncertain]
        for language in AppLanguage.allCases {
            L10n.useLanguageForTesting(language)
            for failure in categories {
                let message = UpdateMonitor.description(failure)
                guard !message.isEmpty, message != failure.localizationKey, !message.contains("%d") else { exit(11) }
            }
        }
        L10n.useLanguageForTesting(.zhHans)
        let cached = UpdateStatusRecord(currentVersion: "fixture", latestVersion: "2.0.0", checkedAt: "current")
        guard monitor.cachePath == root.appendingPathComponent("cache.json").path else { exit(16) }
        try UpdateStatusRecord.writeCache(cached, to: monitor.cachePath)
        monitor.reloadCache()
        guard let oldRequest = monitor.pendingCacheRead else { exit(17) }
        monitor.reloadCache()
        monitor.applyCachedStatus(UpdateStatusRecord(currentVersion: "obsolete", checkedAt: "old"), ticket: oldRequest)
        guard monitor.status == nil else { exit(18) }
        let cacheLimit = ContinuousClock.now + .seconds(3)
        while monitor.pendingCacheRead != nil && ContinuousClock.now < cacheLimit {
            try await Task.sleep(for: .milliseconds(10))
        }
        guard monitor.status?.checkedAt == "current" else { exit(19) }
        monitor.applyCachedStatus(UpdateStatusRecord(currentVersion: "obsolete", checkedAt: "late"), ticket: oldRequest)
        guard monitor.status?.checkedAt == "current" else { exit(20) }
        print("PASS: older cache completion rejected before and after the current result")
        monitor.beginUpgrade(candidates: [tool], directory: output)
        guard monitor.isUpgrading, monitor.upgradeError == nil else { exit(12) }
        monitor.beginUpgrade(candidates: [], directory: output)
        let limit = ContinuousClock.now + .seconds(6)
        while monitor.isUpgrading && ContinuousClock.now < limit {
            try await Task.sleep(for: .milliseconds(10))
        }
        guard !monitor.isUpgrading, monitor.upgradeError == "请检查网络连接" else { exit(13) }
        monitor.beginUpgrade(candidates: [], directory: output)
        while monitor.isUpgrading && ContinuousClock.now < limit {
            try await Task.sleep(for: .milliseconds(10))
        }
        guard !monitor.isUpgrading, monitor.upgradeError == "找不到 XYZLCU 命令行工具" else { exit(14) }
        print("PASS: main actor, one synthetic request, 12 languages, isolated monitor errors")
    }
}
