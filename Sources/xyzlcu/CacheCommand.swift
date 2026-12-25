import Foundation

/// xyzlcu cache [status] [--json] | xyzlcu cache clean [--dry-run] [--json]
/// Reports and removes disposable caches under ~/.xyzlcu (see CacheCleanupPolicy).
func runCacheCommand(_ argv: [String]) -> Int32 {
    let directory = absorbedStateDir()
    var args = argv
    let json = args.contains("--json")
    args.removeAll { $0 == "--json" }
    let dryRun = args.contains("--dry-run")
    args.removeAll { $0 == "--dry-run" }
    let action = args.first ?? "status"
    func emitJSON(_ object: [String: Any]) {
        if let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) {
            FileHandle.standardOutput.write(data)
            FileHandle.standardOutput.write(Data("\n".utf8))
        }
    }
    if args.contains("-h") || args.contains("--help") || action == "help" {
        print("usage: xyzlcu cache [status] [--json] | xyzlcu cache clean [--dry-run] [--json]")
        return 0
    }
    guard args.count <= 1, action == "status" || action == "clean" else {
        emitJSON(["ok": false, "schema": CacheCleanupPolicy.schema, "error": "usage: xyzlcu cache [status] [--json] | xyzlcu cache clean [--dry-run] [--json]"])
        return 2
    }
    guard !dryRun || action == "clean" else {
        emitJSON(["ok": false, "schema": CacheCleanupPolicy.schema, "error": "--dry-run is only valid with xyzlcu cache clean"])
        return 2
    }
    if action == "status" {
        let report = CacheCleanupPolicy.scan(directory: directory)
        let categories: [[String: Any]] = report.entries.map {
            ["category": $0.category, "kind": $0.kind.rawValue, "path": $0.path, "files": $0.files,
             "bytes": $0.bytes, "size": CacheCleanupPolicy.formatBytes($0.bytes)]
        }
        emitJSON([
            "ok": true,
            "schema": CacheCleanupPolicy.schema,
            "directory": directory,
            "categories": categories,
            "cleanableFiles": report.totalFiles,
            "cleanableBytes": report.totalBytes,
            "cleanableSize": CacheCleanupPolicy.formatBytes(report.totalBytes),
            "latencyLines": report.latencyLines,
            "latencyBytes": report.latencyBytes,
            "latencySize": CacheCleanupPolicy.formatBytes(report.latencyBytes),
            "maxLatencyLines": CacheCleanupPolicy.maxLatencyLines,
            "maxLatencyBytes": CacheCleanupPolicy.maxLatencyBytes,
        ])
        _ = json
        return 0
    }
    let result = CacheCleanupPolicy.clean(directory: directory, dryRun: dryRun)
    emitJSON([
        "ok": result.ok,
        "schema": CacheCleanupPolicy.schema,
        "directory": directory,
        "dryRun": result.dryRun,
        "removedFiles": result.removedFiles,
        "freedBytes": result.freedBytes,
        "freedSize": CacheCleanupPolicy.formatBytes(result.freedBytes),
        "latencyLinesBefore": result.latencyLinesBefore,
        "latencyLinesAfter": result.latencyLinesAfter,
        "errors": result.errors,
    ])
    return result.ok ? 0 : 1
}
