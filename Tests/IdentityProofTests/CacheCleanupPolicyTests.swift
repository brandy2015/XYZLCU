import Foundation
import XCTest
@testable import IdentityProof

final class CacheCleanupPolicyTests: XCTestCase {
    private var root = ""

    override func setUpWithError() throws {
        root = NSTemporaryDirectory() + "xyzlcu-cache-tests-" + UUID().uuidString
        try FileManager.default.createDirectory(atPath: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(atPath: root)
    }

    private func write(_ relative: String, _ contents: String) throws {
        let path = root + "/" + relative
        try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try contents.write(toFile: path, atomically: true, encoding: .utf8)
    }

    private func exists(_ relative: String) -> Bool {
        FileManager.default.fileExists(atPath: root + "/" + relative)
    }

    private func latencyLines(_ count: Int) -> String {
        (0..<count).map { "{\"command\":\"c\($0)\",\"total\":\($0)}" }.joined(separator: "\n") + "\n"
    }

    func testClassification() {
        for name in ["store_shots", "shots", "captures", "tmp", "cache"] {
            XCTAssertTrue(CacheCleanupPolicy.isCacheDirectoryName(name), name)
        }
        XCTAssertFalse(CacheCleanupPolicy.isCacheDirectoryName("sessions"))
        for name in ["agent-control.json", "sock", "sock.lock", "daemon.pid", "update-status.json",
                     "scope.json", "guide.json", "speed.json", "latency.jsonl", "scheduler.lock"] {
            XCTAssertTrue(CacheCleanupPolicy.isProtectedName(name), name)
        }
        XCTAssertFalse(CacheCleanupPolicy.isProtectedName("old.png"))
        XCTAssertTrue(CacheCleanupPolicy.isRotatedLatencyBackup("latency.jsonl.1"))
        XCTAssertTrue(CacheCleanupPolicy.isRotatedLatencyBackup("latency.jsonl.old"))
        XCTAssertFalse(CacheCleanupPolicy.isRotatedLatencyBackup("latency.jsonl"))
        XCTAssertFalse(CacheCleanupPolicy.isRotatedLatencyBackup("latency.jsonl."))
    }

    func testFormatBytes() {
        XCTAssertEqual(CacheCleanupPolicy.formatBytes(0), "0 B")
        XCTAssertEqual(CacheCleanupPolicy.formatBytes(512), "512 B")
        XCTAssertEqual(CacheCleanupPolicy.formatBytes(1024), "1 KB")
        XCTAssertEqual(CacheCleanupPolicy.formatBytes(1536), "1.5 KB")
        XCTAssertEqual(CacheCleanupPolicy.formatBytes(512 * 1024), "512 KB")
        XCTAssertEqual(CacheCleanupPolicy.formatBytes(Int64(1.8 * 1024 * 1024 * 1024)), "1.8 GB")
    }

    func testTrimmedJSONLTail() {
        let text = latencyLines(2500)
        let trimmed = CacheCleanupPolicy.trimmedJSONLTail(text)
        XCTAssertEqual(CacheCleanupPolicy.lineCount(trimmed), 1000)
        XCTAssertTrue(trimmed.hasPrefix("{\"command\":\"c1500\""))
        XCTAssertTrue(trimmed.hasSuffix("{\"command\":\"c2499\",\"total\":2499}\n"))
        let small = latencyLines(10)
        XCTAssertEqual(CacheCleanupPolicy.trimmedJSONLTail(small), small)
        XCTAssertEqual(CacheCleanupPolicy.trimmedJSONLTail("a\nb\nc", maxLines: 2), "b\nc\n")
        XCTAssertEqual(CacheCleanupPolicy.lineCount("a\nb\nc"), 3)
        XCTAssertEqual(CacheCleanupPolicy.lineCount(""), 0)
        XCTAssertEqual(CacheCleanupPolicy.trimmedJSONLTail(text, maxLines: 0), "")
    }

    func testDroppingPartialFirstLine() {
        XCTAssertEqual(CacheCleanupPolicy.droppingPartialFirstLine("rtial}\n{\"a\":1}\n", startedMidFile: true), "{\"a\":1}\n")
        XCTAssertEqual(CacheCleanupPolicy.droppingPartialFirstLine("{\"a\":1}\n", startedMidFile: false), "{\"a\":1}\n")
        XCTAssertEqual(CacheCleanupPolicy.droppingPartialFirstLine("nopartial", startedMidFile: true), "")
    }

    func testLatencyBudget() {
        XCTAssertFalse(CacheCleanupPolicy.latencyNeedsTrim(bytes: 1000, lines: 10))
        XCTAssertTrue(CacheCleanupPolicy.latencyNeedsTrim(bytes: Int64(CacheCleanupPolicy.maxLatencyBytes) + 1, lines: 10))
        XCTAssertTrue(CacheCleanupPolicy.latencyNeedsTrim(bytes: 10, lines: 1001))
    }

    func testScanTotalsAndProtectedExclusion() throws {
        try write("store_shots/a.png", String(repeating: "x", count: 100))
        try write("store_shots/_gui/b.png", String(repeating: "y", count: 50))
        try write("store_shots/agent-control.json", "protected")
        try write("shots/c.png", "12345")
        try write("latency.jsonl.1", "backup")
        try write("agent-control.json", "{\"mode\":\"open\"}")
        try write("update-status.json", "{}")
        try write("loose.png", "not a cache directory")
        try write("sessions/s.json", "session")
        try write("latency.jsonl", latencyLines(20))

        let report = CacheCleanupPolicy.scan(directory: root)
        let byName = Dictionary(uniqueKeysWithValues: report.entries.map { ($0.category, $0) })
        XCTAssertEqual(byName["store_shots"]?.files, 2)
        XCTAssertEqual(byName["store_shots"]?.bytes, 150)
        XCTAssertEqual(byName["shots"]?.files, 1)
        XCTAssertEqual(byName["shots"]?.bytes, 5)
        XCTAssertEqual(byName["latency.jsonl.*"]?.files, 1)
        XCTAssertEqual(byName["latency.jsonl.*"]?.bytes, 6)
        XCTAssertNil(byName["latency.jsonl excess"])
        XCTAssertEqual(report.totalFiles, 4)
        XCTAssertEqual(report.totalBytes, 161)
        XCTAssertEqual(report.latencyLines, 20)
    }

    func testSymlinkedCacheDirectoryIsNotFollowed() throws {
        try write("outside/keep.png", "keep")
        try FileManager.default.createSymbolicLink(atPath: root + "/store_shots", withDestinationPath: root + "/outside")
        let report = CacheCleanupPolicy.scan(directory: root)
        XCTAssertTrue(report.entries.isEmpty)
        _ = CacheCleanupPolicy.clean(directory: root, dryRun: false)
        XCTAssertTrue(exists("outside/keep.png"))
    }

    func testDryRunDoesNotDelete() throws {
        try write("store_shots/a.png", "aaaa")
        try write("latency.jsonl.2", "bb")
        try write("latency.jsonl", latencyLines(1500))
        let result = CacheCleanupPolicy.clean(directory: root, dryRun: true)
        XCTAssertTrue(result.ok)
        XCTAssertTrue(result.dryRun)
        XCTAssertEqual(result.removedFiles, 2)
        XCTAssertEqual(result.latencyLinesBefore, 1500)
        XCTAssertEqual(result.latencyLinesAfter, 1000)
        XCTAssertGreaterThan(result.freedBytes, 6)
        XCTAssertTrue(exists("store_shots/a.png"))
        XCTAssertTrue(exists("latency.jsonl.2"))
        XCTAssertEqual(CacheCleanupPolicy.latencyStats(directory: root).lines, 1500)
    }

    func testRealCleanupKeepsProtectedState() throws {
        try write("store_shots/a.png", "aaaa")
        try write("store_shots/_dl/b.png", "bbbb")
        try write("store_shots/sock.lock", "lock")
        try write("tmp/t.bin", "tt")
        try write("latency.jsonl.1", "old")
        try write("agent-control.json", "{\"mode\":\"open\"}")
        try write("sock.lock", "1")
        try write("update-status.json", "{}")
        try write("guide-mode.json", "{}")
        try write("sessions/s.json", "session")
        try write("loose.png", "loose")
        try write("latency.jsonl", latencyLines(22111))

        let result = CacheCleanupPolicy.clean(directory: root, dryRun: false)
        XCTAssertTrue(result.ok, "\(result.errors)")
        XCTAssertFalse(result.dryRun)
        XCTAssertEqual(result.removedFiles, 4)
        XCTAssertEqual(result.latencyLinesBefore, 22111)
        XCTAssertEqual(result.latencyLinesAfter, 1000)
        XCTAssertFalse(exists("store_shots/a.png"))
        XCTAssertFalse(exists("store_shots/_dl"))
        XCTAssertFalse(exists("tmp/t.bin"))
        XCTAssertFalse(exists("latency.jsonl.1"))
        XCTAssertTrue(exists("store_shots"))
        XCTAssertTrue(exists("store_shots/sock.lock"))
        for kept in ["agent-control.json", "sock.lock", "update-status.json", "guide-mode.json", "sessions/s.json", "loose.png", "latency.jsonl"] {
            XCTAssertTrue(exists(kept), kept)
        }
        XCTAssertEqual(try String(contentsOfFile: root + "/agent-control.json", encoding: .utf8), "{\"mode\":\"open\"}")
        let stats = CacheCleanupPolicy.latencyStats(directory: root)
        XCTAssertEqual(stats.lines, 1000)
        XCTAssertTrue(stats.text?.contains("\"c22110\"") ?? false)
        XCTAssertFalse(stats.text?.contains("\"c21110\"") ?? true)

        let again = CacheCleanupPolicy.clean(directory: root, dryRun: false)
        XCTAssertEqual(again.removedFiles, 0)
        XCTAssertEqual(again.latencyLinesAfter, 1000)
    }

    func testAutomaticTrimOnlyWhenOverBudget() throws {
        try write("latency.jsonl", latencyLines(900))
        var trim = CacheCleanupPolicy.trimLatencyIfNeeded(directory: root)
        XCTAssertEqual(trim.after, 900, "a log within both budgets is left unchanged")
        try write("latency.jsonl", latencyLines(1200))
        trim = CacheCleanupPolicy.trimLatencyIfNeeded(directory: root)
        XCTAssertEqual(trim.after, 1000, "more than 1000 lines is trimmed even below the byte budget")
        try write("latency.jsonl", latencyLines(9000))
        trim = CacheCleanupPolicy.trimLatencyIfNeeded(directory: root)
        XCTAssertEqual(trim.before, 9000)
        XCTAssertEqual(trim.after, 1000)
        XCTAssertGreaterThan(trim.freed, 0)
        XCTAssertEqual(CacheCleanupPolicy.latencyStats(directory: root).lines, 1000)
    }

    func testQuickCleanableBytes() throws {
        try write("store_shots/a.png", String(repeating: "x", count: 300))
        try write("latency.jsonl", latencyLines(5))
        XCTAssertEqual(CacheCleanupPolicy.quickCleanableBytes(directory: root), 300)
    }

    // MARK: - Legacy cleanup (v1.1.7)

    private func legacyLocations() -> CacheCleanupPolicy.LegacyCleanupLocations {
        .under(home: root, applicationsDir: root + "/Applications", tmpDir: root + "/tmp")
    }

    private func makeLegacyFixture() throws {
        for p in [".local/bin/xyzlcu", ".local/bin/xyzlcu-core", ".local/bin/xyzlcu-0.7.1",
                  ".local/bin/xyzlcu-core-0.8.1", ".local/bin/macctl",
                  ".local/lib/xyzlcu/0.7.1/xyzlcu", ".local/lib/xyzlcu/0.8.1/xyzlcu-core",
                  ".local/bin/.xyzlcu-install/active/xyzlcu", ".local/bin/.xyzlcu-install/active/xyzlcu-core",
                  ".local/bin/.xyzlcu-install/active/previous/xyzlcu", ".local/bin/.xyzlcu-install/previous/xyzlcu",
                  ".local/bin/.xyzlcu-install/saved-v0.12.2-20261206/xyzlcu",
                  ".local/bin/.xyzlcu-install/saved-v0.12.2-20261206/xyzlcu-core",
                  ".local/bin/.xyzlcu-install/.stage-abc/candidate/xyzlcu",
                  "Applications/XYZLCU.app/Contents/MacOS/XYZLCUAgent",
                  "Applications/XYZLCU Agent.app/Contents/MacOS/XYZLCUAgent",
                  "tmp/xyzlcu-axdump", "tmp/xyzlcu-axdump.swift",
                  "tmp/xyzlcu-demo-0151-54384.sock.lock", "tmp/xyzlcu-upgrade-1234/file",
                  ".xyzlcu/agent-control.json", ".xyzlcu/old_shot.png", ".xyzlcu/aliyun.jpg",
                  ".xyzlcu/kb_en_full.txt", ".xyzlcu/page.html", ".xyzlcu/rb.sh",
                  ".xyzlcu/dns5/s1.png", ".xyzlcu/verify_upload/a.png", ".xyzlcu/wp661/a.png",
                  ".xyzlcu/t2/a.html", ".xyzlcu/qa-0142-rc3/xyzlcu-core",
                  ".xyzlcu/sessions/s/state.json", ".xyzlcu/transactions/pid-1.lock",
                  ".xyzlcu/latency.jsonl", ".xyzlcu/notes.txt"] {
            try write(p, p.hasSuffix("agent-control.json") ? "{\"mode\":\"open\"}" : "data")
        }
    }

    func testLegacyScanFindsOnlyLegacyItems() throws {
        try makeLegacyFixture()
        let report = CacheCleanupPolicy.scanLegacy(locations: legacyLocations())
        let paths = Set(report.items.map { ($0.path as NSString).lastPathComponent })
        for expected in ["macctl", "xyzlcu-0.7.1", "xyzlcu-core-0.8.1", "0.7.1", "0.8.1",
                         "saved-v0.12.2-20261206", "XYZLCU Agent.app", "xyzlcu-axdump", "xyzlcu-axdump.swift",
                         "old_shot.png", "aliyun.jpg", "kb_en_full.txt", "page.html", "rb.sh",
                         "dns5", "verify_upload", "wp661", "t2", "qa-0142-rc3"] {
            XCTAssertTrue(paths.contains(expected), expected)
        }
        for kept in ["xyzlcu", "xyzlcu-core", "active", "previous", ".stage-abc", "XYZLCU.app",
                     "xyzlcu-demo-0151-54384.sock.lock", "xyzlcu-upgrade-1234", "agent-control.json",
                     "sessions", "transactions", "latency.jsonl", "notes.txt"] {
            XCTAssertFalse(paths.contains(kept), kept)
        }
        XCTAssertGreaterThan(report.bytes, 0)
    }

    func testLegacyCleanRemovesLegacyAndKeepsActiveInstall() throws {
        try makeLegacyFixture()
        let dry = CacheCleanupPolicy.cleanLegacy(locations: legacyLocations(), dryRun: true)
        XCTAssertTrue(dry.errors.isEmpty)
        XCTAssertTrue(exists(".local/bin/macctl"), "dry run deletes nothing")

        let result = CacheCleanupPolicy.cleanLegacy(locations: legacyLocations(), dryRun: false)
        XCTAssertTrue(result.errors.isEmpty, "\(result.errors)")
        for gone in [".local/bin/macctl", ".local/bin/xyzlcu-0.7.1", ".local/bin/xyzlcu-core-0.8.1",
                     ".local/lib/xyzlcu", ".local/bin/.xyzlcu-install/saved-v0.12.2-20261206",
                     "Applications/XYZLCU Agent.app", "tmp/xyzlcu-axdump", "tmp/xyzlcu-axdump.swift",
                     ".xyzlcu/old_shot.png", ".xyzlcu/aliyun.jpg", ".xyzlcu/kb_en_full.txt",
                     ".xyzlcu/page.html", ".xyzlcu/rb.sh", ".xyzlcu/dns5",
                     ".xyzlcu/verify_upload", ".xyzlcu/wp661", ".xyzlcu/t2", ".xyzlcu/qa-0142-rc3"] {
            XCTAssertFalse(exists(gone), gone)
        }
        for kept in [".local/bin/xyzlcu", ".local/bin/xyzlcu-core",
                     ".local/bin/.xyzlcu-install/active", ".local/bin/.xyzlcu-install/active/previous",
                     ".local/bin/.xyzlcu-install/previous", ".local/bin/.xyzlcu-install/.stage-abc",
                     "Applications/XYZLCU.app", "tmp/xyzlcu-demo-0151-54384.sock.lock",
                     "tmp/xyzlcu-upgrade-1234", ".xyzlcu/agent-control.json", ".xyzlcu/sessions",
                     ".xyzlcu/transactions", ".xyzlcu/latency.jsonl", ".xyzlcu/notes.txt"] {
            XCTAssertTrue(exists(kept), kept)
        }
        XCTAssertEqual(try String(contentsOfFile: root + "/.xyzlcu/agent-control.json", encoding: .utf8), "{\"mode\":\"open\"}")
        let again = CacheCleanupPolicy.scanLegacy(locations: legacyLocations())
        XCTAssertEqual(again.items.count, 0)
        XCTAssertEqual(again.bytes, 0)
    }

    func testLegacyKeepsSymlinkedRollbackSlotAndReferencedEntries() throws {
        try write(".local/bin/.xyzlcu-install/releases-a/xyzlcu", "a")
        try write(".local/bin/.xyzlcu-install/releases-b/xyzlcu", "b")
        try write(".local/bin/.xyzlcu-install/saved-old/xyzlcu", "o")
        let install = root + "/.local/bin/.xyzlcu-install"
        try FileManager.default.createSymbolicLink(atPath: install + "/active", withDestinationPath: "releases-a")
        try FileManager.default.createSymbolicLink(atPath: install + "/previous", withDestinationPath: "releases-b")
        try FileManager.default.createSymbolicLink(atPath: root + "/.local/bin/macctl", withDestinationPath: "xyzlcu")
        let result = CacheCleanupPolicy.cleanLegacy(locations: legacyLocations(), dryRun: false)
        XCTAssertTrue(result.errors.isEmpty)
        XCTAssertTrue(exists(".local/bin/.xyzlcu-install/releases-a/xyzlcu"))
        XCTAssertTrue(exists(".local/bin/.xyzlcu-install/releases-b/xyzlcu"))
        XCTAssertTrue(exists(".local/bin/.xyzlcu-install/active"))
        XCTAssertTrue(exists(".local/bin/.xyzlcu-install/previous"))
        XCTAssertFalse(exists(".local/bin/.xyzlcu-install/saved-old"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root + "/.local/bin/macctl")
                       || (try? FileManager.default.destinationOfSymbolicLink(atPath: root + "/.local/bin/macctl")) != nil)
    }

    func testQuickCleanableBytesIncludesLegacy() throws {
        try write("store_shots/a.png", String(repeating: "x", count: 300))
        try write(".local/bin/xyzlcu-0.8.1", String(repeating: "y", count: 50))
        let locations = CacheCleanupPolicy.LegacyCleanupLocations.under(home: root + "")
        XCTAssertEqual(CacheCleanupPolicy.quickCleanableBytes(directory: root, legacy: locations), 350)
        XCTAssertEqual(CacheCleanupPolicy.quickCleanableBytes(directory: root, legacy: nil), 300)
    }
}
