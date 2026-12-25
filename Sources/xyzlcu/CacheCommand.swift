import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// xyzlcu cache [status] [--no-legacy] [--json] | xyzlcu cache clean [--dry-run] [--no-legacy] [--json]
/// Reports and removes disposable caches under ~/.xyzlcu plus legacy XYZLCU leftovers
/// (old aliases such as macctl, versioned xyzlcu-* binaries, ~/.local/lib/xyzlcu,
/// .xyzlcu-install/saved-*, XYZLCU Agent.app, /tmp/xyzlcu-* temp files and old scratch
/// screenshots/QA folders in ~/.xyzlcu). See CacheCleanupPolicy.
func runCacheCommand(_ argv: [String]) -> Int32 {
    let directory = absorbedStateDir()
    var args = argv
    let json = args.contains("--json")
    args.removeAll { $0 == "--json" }
    let dryRun = args.contains("--dry-run")
    args.removeAll { $0 == "--dry-run" }
    let includeLegacy = !args.contains("--no-legacy")
    args.removeAll { $0 == "--no-legacy" }
    let action = args.first ?? "status"
    let usage = "usage: xyzlcu cache [status] [--no-legacy] [--json] | xyzlcu cache clean [--dry-run] [--no-legacy] [--json]"
    func emitJSON(_ object: [String: Any]) {
        if let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) {
            FileHandle.standardOutput.write(data)
            FileHandle.standardOutput.write(Data("\n".utf8))
        }
    }
    if args.contains("-h") || args.contains("--help") || action == "help" {
        print(usage)
        return 0
    }
    guard args.count <= 1, action == "status" || action == "clean" else {
        emitJSON(["ok": false, "schema": CacheCleanupPolicy.schema, "error": usage])
        return 2
    }
    guard !dryRun || action == "clean" else {
        emitJSON(["ok": false, "schema": CacheCleanupPolicy.schema, "error": "--dry-run is only valid with xyzlcu cache clean"])
        return 2
    }
    var locations = CacheCleanupPolicy.LegacyCleanupLocations.standard
    locations.stateDir = directory
    if action == "status" {
        let report = CacheCleanupPolicy.scan(directory: directory)
        var categories: [[String: Any]] = report.entries.map {
            ["category": $0.category, "kind": $0.kind.rawValue, "path": $0.path, "files": $0.files,
             "bytes": $0.bytes, "size": CacheCleanupPolicy.formatBytes($0.bytes)]
        }
        let legacy = includeLegacy ? CacheCleanupPolicy.scanLegacy(locations: locations) : CacheCleanupPolicy.LegacyReport(items: [], files: 0, bytes: 0)
        for item in legacy.items {
            categories.append(["category": item.category, "kind": "legacy", "path": item.path, "files": item.files,
                               "bytes": item.bytes, "size": CacheCleanupPolicy.formatBytes(item.bytes)])
        }
        let total = report.totalBytes + legacy.bytes
        emitJSON([
            "ok": true,
            "schema": CacheCleanupPolicy.schema,
            "directory": directory,
            "categories": categories,
            "cleanableFiles": report.totalFiles + legacy.files,
            "cleanableBytes": total,
            "cleanableSize": CacheCleanupPolicy.formatBytes(total),
            "cacheBytes": report.totalBytes,
            "legacyIncluded": includeLegacy,
            "legacyFiles": legacy.files,
            "legacyBytes": legacy.bytes,
            "legacySize": CacheCleanupPolicy.formatBytes(legacy.bytes),
            "legacyPaths": legacy.items.map { $0.path },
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
    let legacy = includeLegacy
        ? CacheCleanupPolicy.cleanLegacy(locations: locations, dryRun: dryRun)
        : CacheCleanupPolicy.LegacyCleanResult(removed: [], removedFiles: 0, freedBytes: 0, errors: [])
    let freed = result.freedBytes + legacy.freedBytes
    let ok = result.ok && legacy.errors.isEmpty
    emitJSON([
        "ok": ok,
        "schema": CacheCleanupPolicy.schema,
        "directory": directory,
        "dryRun": result.dryRun,
        "removedFiles": result.removedFiles + legacy.removedFiles,
        "freedBytes": freed,
        "freedSize": CacheCleanupPolicy.formatBytes(freed),
        "cacheFreedBytes": result.freedBytes,
        "legacyIncluded": includeLegacy,
        "removedLegacy": legacy.removed,
        "removedLegacyFiles": legacy.removedFiles,
        "legacyFreedBytes": legacy.freedBytes,
        "legacyFreedSize": CacheCleanupPolicy.formatBytes(legacy.freedBytes),
        "latencyLinesBefore": result.latencyLinesBefore,
        "latencyLinesAfter": result.latencyLinesAfter,
        "errors": result.errors + legacy.errors,
    ])
    return ok ? 0 : 1
}
