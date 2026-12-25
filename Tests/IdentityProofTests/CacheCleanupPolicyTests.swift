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
}
