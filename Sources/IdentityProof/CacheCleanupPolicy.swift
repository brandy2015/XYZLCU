import Foundation

/// Rules for what under ~/.xyzlcu is disposable cache versus protected runtime state,
/// plus the latency.jsonl size budget and tail trimming used by the cache command
/// and the menu-bar app. File-system helpers never follow symbolic links and never
/// touch protected names.
public enum CacheCleanupPolicy {
    public static let schema = "xyzlcu-cache-v1"
    /// Keep at most this many newest latency samples after a trim.
    public static let maxLatencyLines = 1000
    /// Trim latency.jsonl once it grows past this size.
    public static let maxLatencyBytes = 512 * 1024
    public static let latencyFileName = "latency.jsonl"
    /// Dedicated cache directories (direct children of ~/.xyzlcu). Their contents are disposable.
    public static let cacheDirectoryNames: [String] = ["store_shots", "shots", "captures", "tmp", "cache"]
    /// Runtime state that cleanup must never delete, even if it appears inside a cache directory.
    public static let protectedNames: Set<String> = [
        "agent-control.json", "agent-control.lock", "sock", "sock.lock", "sock.restart", "daemon.pid",
        "update-status.json", "scope.json", "session-scope.json", "guide.json", "guide-mode.json",
        "speed.json", "lock.json", "lock.json.mutation", "user-takeover.json", "action-loop.json",
        "latency.jsonl",
    ]

    public enum Kind: String {
        case cacheDirectory = "cache-directory"
        case rotatedLatency = "rotated-latency"
        case latencyExcess = "latency-excess"
    }

    public struct Entry: Equatable {
        public var category: String
        public var kind: Kind
        public var path: String
        public var files: Int
        /// Bytes that cleanup would free.
        public var bytes: Int64
        public init(category: String, kind: Kind, path: String, files: Int, bytes: Int64) {
            self.category = category
            self.kind = kind
            self.path = path
            self.files = files
            self.bytes = bytes
        }
    }

    public struct Report: Equatable {
        public var entries: [Entry]
        public var totalFiles: Int
        public var totalBytes: Int64
        public var latencyLines: Int
        public var latencyBytes: Int64
    }

    public struct CleanResult: Equatable {
        public var ok: Bool
        public var dryRun: Bool
        public var removedFiles: Int
        public var freedBytes: Int64
        public var latencyLinesBefore: Int
        public var latencyLinesAfter: Int
        public var errors: [String]
    }

    // MARK: - Classification

    public static func isProtectedName(_ name: String) -> Bool {
        protectedNames.contains(name) || name.hasSuffix(".lock") || name.hasSuffix(".pid")
    }

    public static func isCacheDirectoryName(_ name: String) -> Bool {
        cacheDirectoryNames.contains(name)
    }

    /// latency.jsonl.1, latency.jsonl.old, ... but never latency.jsonl itself.
    public static func isRotatedLatencyBackup(_ name: String) -> Bool {
        name.hasPrefix(latencyFileName + ".") && name.count > latencyFileName.count + 1
    }

    public static func latencyNeedsTrim(bytes: Int64, lines: Int,
                                        maxBytes: Int = maxLatencyBytes,
                                        maxLines: Int = maxLatencyLines) -> Bool {
        bytes > Int64(maxBytes) || lines > maxLines
    }

    // MARK: - Formatting

    public static func formatBytes(_ bytes: Int64) -> String {
        let value = Double(max(0, bytes))
        if value < 1024 { return "\(Int(value)) B" }
        let units = ["KB", "MB", "GB", "TB"]
        var scaled = value / 1024
        var index = 0
        while scaled >= 1024 && index < units.count - 1 {
            scaled /= 1024
            index += 1
        }
        let rounded = (scaled * 10).rounded() / 10
        if rounded == rounded.rounded() { return "\(Int(rounded)) \(units[index])" }
        return String(format: "%.1f %@", rounded, units[index])
    }

    // MARK: - JSONL tail

    public static func lineCount(_ text: String) -> Int {
        if text.isEmpty { return 0 }
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false).count
        if text.hasSuffix("\n") { lines -= 1 }
        return lines
    }

    /// Returns the newest maxLines lines of JSONL text, terminated by a newline.
    /// Text that already fits is returned unchanged.
    public static func trimmedJSONLTail(_ text: String, maxLines: Int = maxLatencyLines) -> String {
        guard maxLines > 0 else { return "" }
        guard lineCount(text) > maxLines else { return text }
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        if text.hasSuffix("\n") { lines.removeLast() }
        return lines.suffix(maxLines).joined(separator: "\n") + "\n"
    }

    /// Drops a leading partial line from a tail read that did not start at offset 0.
    public static func droppingPartialFirstLine(_ tail: String, startedMidFile: Bool) -> String {
        guard startedMidFile else { return tail }
        guard let newline = tail.firstIndex(of: "\n") else { return "" }
        return String(tail[tail.index(after: newline)...])
    }

    // MARK: - File system

    private static func lstatInfo(_ path: String) -> stat? {
        var st = stat()
        guard lstat(path, &st) == 0 else { return nil }
        return st
    }

    private static func isDirectory(_ st: stat) -> Bool { (st.st_mode & S_IFMT) == S_IFDIR }
    private static func isRegular(_ st: stat) -> Bool { (st.st_mode & S_IFMT) == S_IFREG }
    private static func isSymlink(_ st: stat) -> Bool { (st.st_mode & S_IFMT) == S_IFLNK }

    /// Regular files and symlinks inside a cache directory, recursively.
    /// Protected names and symlinked directories are skipped.
    static func disposableItems(in directory: String) -> [(path: String, bytes: Int64, isDirectory: Bool)] {
        var result: [(path: String, bytes: Int64, isDirectory: Bool)] = []
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: directory) else { return result }
        for name in names.sorted() {
            if isProtectedName(name) { continue }
            let path = directory + "/" + name
            guard let st = lstatInfo(path) else { continue }
            if isDirectory(st) {
                result.append(contentsOf: disposableItems(in: path))
                result.append((path: path, bytes: 0, isDirectory: true))
            } else if isRegular(st) || isSymlink(st) {
                result.append((path: path, bytes: Int64(st.st_size), isDirectory: false))
            }
        }
        return result
    }

    public static func latencyStats(directory: String) -> (bytes: Int64, lines: Int, text: String?) {
        let path = directory + "/" + latencyFileName
        guard let st = lstatInfo(path), isRegular(st) else { return (0, 0, nil) }
        let text = try? String(contentsOfFile: path, encoding: .utf8)
        return (Int64(st.st_size), text.map(lineCount) ?? 0, text)
    }

    public static func scan(directory: String) -> Report {
        var entries: [Entry] = []
        for name in cacheDirectoryNames {
            let path = directory + "/" + name
            guard let st = lstatInfo(path), isDirectory(st) else { continue }
            let items = disposableItems(in: path)
            let files = items.filter { !$0.isDirectory }.count
            let bytes = items.reduce(Int64(0)) { $0 + $1.bytes }
            entries.append(Entry(category: name, kind: .cacheDirectory, path: path, files: files, bytes: bytes))
        }
        if let names = try? FileManager.default.contentsOfDirectory(atPath: directory) {
            var files = 0
            var bytes: Int64 = 0
            for name in names.sorted() where isRotatedLatencyBackup(name) {
                guard let st = lstatInfo(directory + "/" + name), isRegular(st) else { continue }
                files += 1
                bytes += Int64(st.st_size)
            }
            if files > 0 {
                entries.append(Entry(category: "latency.jsonl.*", kind: .rotatedLatency, path: directory, files: files, bytes: bytes))
            }
        }
        let latency = latencyStats(directory: directory)
        if let text = latency.text, latencyNeedsTrim(bytes: latency.bytes, lines: latency.lines) {
            let kept = trimmedJSONLTail(text)
            let excess = max(0, latency.bytes - Int64(kept.utf8.count))
            entries.append(Entry(category: "latency.jsonl excess", kind: .latencyExcess,
                                 path: directory + "/" + latencyFileName,
                                 files: max(0, latency.lines - lineCount(kept)), bytes: excess))
        }
        return Report(entries: entries,
                      totalFiles: entries.reduce(0) { $0 + $1.files },
                      totalBytes: entries.reduce(Int64(0)) { $0 + $1.bytes },
                      latencyLines: latency.lines,
                      latencyBytes: latency.bytes)
    }

    /// Fast estimate of cleanable bytes using directory stats only (no file reads).
    /// latency.jsonl counts in full once it exceeds the byte budget.
    public static func quickCleanableBytes(directory: String) -> Int64 {
        var total: Int64 = 0
        for name in cacheDirectoryNames {
            let path = directory + "/" + name
            guard let st = lstatInfo(path), isDirectory(st) else { continue }
            total += disposableItems(in: path).reduce(Int64(0)) { $0 + $1.bytes }
        }
        if let names = try? FileManager.default.contentsOfDirectory(atPath: directory) {
            for name in names where isRotatedLatencyBackup(name) {
                if let st = lstatInfo(directory + "/" + name), isRegular(st) { total += Int64(st.st_size) }
            }
        }
        if let st = lstatInfo(directory + "/" + latencyFileName), isRegular(st), Int64(st.st_size) > Int64(maxLatencyBytes) {
            total += Int64(st.st_size)
        }
        return total
    }

    /// Atomically replaces latency.jsonl with its newest maxLatencyLines lines when it exceeds the budget
    /// (or, with force, whenever it has more than maxLatencyLines lines).
    /// Holds an exclusive flock while deciding, so appenders that take the same lock wait.
    @discardableResult
    public static func trimLatencyIfNeeded(directory: String, force: Bool = false, dryRun: Bool = false) -> (before: Int, after: Int, freed: Int64) {
        let path = directory + "/" + latencyFileName
        guard let st = lstatInfo(path), isRegular(st) else { return (0, 0, 0) }
        let fd = open(path, O_RDWR | O_CLOEXEC)
        guard fd >= 0 else { return (0, 0, 0) }
        defer { close(fd) }
        _ = flock(fd, LOCK_EX)
        defer { _ = flock(fd, LOCK_UN) }
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else { return (0, 0, 0) }
        let text = String(decoding: data, as: UTF8.self)
        let before = lineCount(text)
        let overBudget = force ? before > maxLatencyLines : latencyNeedsTrim(bytes: Int64(data.count), lines: before)
        guard overBudget else { return (before, before, 0) }
        let kept = trimmedJSONLTail(text)
        let after = lineCount(kept)
        let freed = max(0, Int64(data.count) - Int64(kept.utf8.count))
        if dryRun || kept == text { return (before, after, freed) }
        let temp = directory + "/.latency.jsonl.trim-\(getpid())"
        do {
            try Data(kept.utf8).write(to: URL(fileURLWithPath: temp))
            chmod(temp, 0o600)
            guard rename(temp, path) == 0 else {
                unlink(temp)
                return (before, before, 0)
            }
        } catch {
            unlink(temp)
            return (before, before, 0)
        }
        return (before, after, freed)
    }

    public static func clean(directory: String, dryRun: Bool) -> CleanResult {
        var removed = 0
        var freed: Int64 = 0
        var errors: [String] = []
        for name in cacheDirectoryNames {
            let path = directory + "/" + name
            guard let st = lstatInfo(path), isDirectory(st) else { continue }
            let items = disposableItems(in: path)
            for item in items where !item.isDirectory {
                if dryRun {
                    removed += 1
                    freed += item.bytes
                } else if unlink(item.path) == 0 {
                    removed += 1
                    freed += item.bytes
                } else {
                    errors.append("cannot remove \(item.path)")
                }
            }
            if !dryRun {
                for item in items where item.isDirectory { _ = rmdir(item.path) }
            }
        }
        if let names = try? FileManager.default.contentsOfDirectory(atPath: directory) {
            for name in names.sorted() where isRotatedLatencyBackup(name) {
                let path = directory + "/" + name
                guard let st = lstatInfo(path), isRegular(st) else { continue }
                if dryRun {
                    removed += 1
                    freed += Int64(st.st_size)
                } else if unlink(path) == 0 {
                    removed += 1
                    freed += Int64(st.st_size)
                } else {
                    errors.append("cannot remove \(path)")
                }
            }
        }
        let trim = trimLatencyIfNeeded(directory: directory, force: true, dryRun: dryRun)
        freed += trim.freed
        return CleanResult(ok: errors.isEmpty, dryRun: dryRun, removedFiles: removed, freedBytes: freed,
                           latencyLinesBefore: trim.before, latencyLinesAfter: trim.after, errors: errors)
    }

    // MARK: - Legacy leftovers (v1.1.7)

    /// Locations that may hold old XYZLCU versions, aliases and scratch artifacts.
    /// Injectable so unit tests can use temporary directories.
    public struct LegacyCleanupLocations: Equatable {
        public var homeDir: String
        public var binDir: String
        public var libDir: String
        public var installDir: String
        public var applicationsDir: String
        /// Optional /tmp-style directory scanned for non-socket xyzlcu-* temp files.
        public var tmpDir: String?
        public var stateDir: String

        public init(homeDir: String, binDir: String, libDir: String, installDir: String,
                    applicationsDir: String, tmpDir: String?, stateDir: String) {
            self.homeDir = homeDir
            self.binDir = binDir
            self.libDir = libDir
            self.installDir = installDir
            self.applicationsDir = applicationsDir
            self.tmpDir = tmpDir
            self.stateDir = stateDir
        }

        /// Layout rooted at an arbitrary home (tests) — applications and tmp default under it too.
        public static func under(home: String, applicationsDir: String? = nil, tmpDir: String? = nil) -> LegacyCleanupLocations {
            LegacyCleanupLocations(homeDir: home,
                                   binDir: home + "/.local/bin",
                                   libDir: home + "/.local/lib/xyzlcu",
                                   installDir: home + "/.local/bin/.xyzlcu-install",
                                   applicationsDir: applicationsDir ?? home + "/Applications",
                                   tmpDir: tmpDir,
                                   stateDir: home + "/.xyzlcu")
        }

        public static var standard: LegacyCleanupLocations {
            let home = NSHomeDirectory()
            var locations = under(home: home, applicationsDir: "/Applications", tmpDir: "/tmp")
            locations.stateDir = home + "/.xyzlcu"
            return locations
        }
    }

    public struct LegacyItem: Equatable {
        public var category: String
        public var path: String
        public var files: Int
        public var bytes: Int64
        /// Directory that should be removed once it becomes empty (the item's parent lib dir).
        public var removeParentIfEmpty: Bool
        public init(category: String, path: String, files: Int, bytes: Int64, removeParentIfEmpty: Bool) { self.category = category; self.path = path; self.files = files; self.bytes = bytes; self.removeParentIfEmpty = removeParentIfEmpty; }
    }

    public struct LegacyReport: Equatable {
        public var items: [LegacyItem]
        public var files: Int
        public var bytes: Int64
        public init(items: [LegacyItem], files: Int, bytes: Int64) { self.items = items; self.files = files; self.bytes = bytes; }
    }

    public struct LegacyCleanResult: Equatable {
        public var removed: [String]
        public var removedFiles: Int
        public var freedBytes: Int64
        public var errors: [String]
        public init(removed: [String], removedFiles: Int, freedBytes: Int64, errors: [String]) { self.removed = removed; self.removedFiles = removedFiles; self.freedBytes = freedBytes; self.errors = errors; }
    }

    /// Runtime directories directly under ~/.xyzlcu that legacy cleanup never touches.
    public static let stateRuntimeDirectoryNames: Set<String> = [
        "sessions", "transactions", "lanes", "scheduler-history", "scheduler-archive",
        "cursor-clones", "keyboard-clones", "sock",
    ]
    /// Old scratch/QA directories directly under ~/.xyzlcu (plus any "qa-*" directory).
    public static let stateLeftoverDirectoryNames: Set<String> = ["dns5", "verify_upload", "wp661", "t2"]
    static let leftoverImageExtensions: Set<String> = ["png", "jpg", "jpeg", "gif", "webp", "heic"]

    public static func isVersionedLegacyBinaryName(_ name: String) -> Bool {
        if name == "xyzlcu" || name == "xyzlcu-core" { return false }
        for prefix in ["xyzlcu-core-", "xyzlcu-"] where name.hasPrefix(prefix) {
            if let first = name.dropFirst(prefix.count).first, first.isNumber { return true }
        }
        return false
    }

    public static func isStateLeftoverDirectory(_ name: String) -> Bool {
        if stateRuntimeDirectoryNames.contains(name) || isCacheDirectoryName(name) || isProtectedName(name) { return false }
        return stateLeftoverDirectoryNames.contains(name) || name.hasPrefix("qa-")
    }

    /// Loose scratch files directly under ~/.xyzlcu: screenshots/images, saved HTML pages,
    /// kb_/share_ text dumps and the old rb.sh helper. Never protected names.
    public static func isStateLeftoverFile(_ name: String) -> Bool {
        if isProtectedName(name) || isRotatedLatencyBackup(name) || name.hasPrefix(".") { return false }
        let ext = (name as NSString).pathExtension.lowercased()
        if leftoverImageExtensions.contains(ext) || ext == "html" { return true }
        if name == "rb.sh" { return true }
        if ext == "txt" && (name.hasPrefix("kb_") || name.hasPrefix("share_")) { return true }
        return false
    }

    public static func isDisposableTmpName(_ name: String) -> Bool {
        guard name.hasPrefix("xyzlcu-") else { return false }
        if name.contains("sock") || name.hasSuffix(".lock") || name.hasSuffix(".pid") { return false }
        if name.hasPrefix("xyzlcu-upgrade-") || name.hasPrefix("xyzlcu-demo-") { return false }
        return true
    }

    private static func treeSize(_ path: String) -> (files: Int, bytes: Int64) {
        guard let st = lstatInfo(path) else { return (0, 0) }
        if isSymlink(st) || isRegular(st) { return (1, Int64(st.st_size)) }
        guard isDirectory(st) else { return (0, 0) }
        var files = 0
        var bytes: Int64 = 0
        for name in (try? FileManager.default.contentsOfDirectory(atPath: path)) ?? [] {
            let sub = treeSize(path + "/" + name)
            files += sub.files
            bytes += sub.bytes
        }
        return (files, bytes)
    }

    private static func symlinkTarget(_ path: String) -> String? {
        guard let target = try? FileManager.default.destinationOfSymbolicLink(atPath: path) else { return nil }
        if target.hasPrefix("/") { return (target as NSString).standardizingPath }
        return (((path as NSString).deletingLastPathComponent) + "/" + target as NSString).standardizingPath
    }

    public static func scanLegacy(locations: LegacyCleanupLocations) -> LegacyReport {
        var items: [LegacyItem] = []
        func add(_ category: String, _ path: String, parentIfEmpty: Bool = false) {
            let size = treeSize(path)
            items.append(LegacyItem(category: category, path: path, files: max(1, size.files), bytes: size.bytes,
                                    removeParentIfEmpty: parentIfEmpty))
        }
        let fm = FileManager.default

        // 1. Legacy aliases and versioned binaries in the bin dir.
        for name in ((try? fm.contentsOfDirectory(atPath: locations.binDir)) ?? []).sorted() {
            let path = locations.binDir + "/" + name
            guard let st = lstatInfo(path), !isDirectory(st) else { continue }
            if name == "macctl" || isVersionedLegacyBinaryName(name) {
                add(name == "macctl" ? "legacy-alias" : "legacy-binary", path)
            }
        }

        // 2. Old version directories under ~/.local/lib/xyzlcu.
        if let st = lstatInfo(locations.libDir), isDirectory(st) {
            for name in ((try? fm.contentsOfDirectory(atPath: locations.libDir)) ?? []).sorted() {
                add("legacy-lib", locations.libDir + "/" + name, parentIfEmpty: true)
            }
        }

        // 3. Stale entries in .xyzlcu-install (never active, previous, .stage-* or referenced ones).
        if let st = lstatInfo(locations.installDir), isDirectory(st) {
            var referenced: Set<String> = []
            for keep in ["active", "previous"] {
                if let target = symlinkTarget(locations.installDir + "/" + keep) { referenced.insert(target) }
            }
            if let target = symlinkTarget(locations.installDir + "/active/previous") { referenced.insert(target) }
            for name in ((try? fm.contentsOfDirectory(atPath: locations.installDir)) ?? []).sorted() {
                if name == "active" || name == "previous" || name.hasPrefix(".stage-") { continue }
                let path = locations.installDir + "/" + name
                if referenced.contains((path as NSString).standardizingPath) { continue }
                add(name.hasPrefix("saved-") ? "legacy-install-backup" : "legacy-install-stale", path)
            }
        }

        // 4. Legacy app bundle name.
        let legacyApp = locations.applicationsDir + "/XYZLCU Agent.app"
        if let st = lstatInfo(legacyApp), isDirectory(st) || isSymlink(st) {
            add("legacy-app", legacyApp)
        }

        // 5. Non-socket xyzlcu-* temp files in /tmp.
        var tmpSt = stat()
        if let tmp = locations.tmpDir, stat(tmp, &tmpSt) == 0, isDirectory(tmpSt) {
            for name in ((try? fm.contentsOfDirectory(atPath: tmp)) ?? []).sorted() where isDisposableTmpName(name) {
                let path = tmp + "/" + name
                guard let s = lstatInfo(path), !isDirectory(s) else { continue }
                add("legacy-tmp", path)
            }
        }

        // 6. Old scratch screenshots, dumps and QA binaries inside ~/.xyzlcu.
        if let st = lstatInfo(locations.stateDir), isDirectory(st) {
            for name in ((try? fm.contentsOfDirectory(atPath: locations.stateDir)) ?? []).sorted() {
                let path = locations.stateDir + "/" + name
                guard let s = lstatInfo(path) else { continue }
                if isDirectory(s) {
                    if isStateLeftoverDirectory(name) { add("state-leftover-directory", path) }
                } else if isRegular(s), isStateLeftoverFile(name) {
                    add("state-leftover-file", path)
                }
            }
        }

        return LegacyReport(items: items,
                            files: items.reduce(0) { $0 + $1.files },
                            bytes: items.reduce(Int64(0)) { $0 + $1.bytes })
    }

    public static func cleanLegacy(locations: LegacyCleanupLocations, dryRun: Bool) -> LegacyCleanResult {
        let report = scanLegacy(locations: locations)
        var removed: [String] = []
        var removedFiles = 0
        var freed: Int64 = 0
        var errors: [String] = []
        var parents: Set<String> = []
        for item in report.items {
            // Re-check the hard safety rules right before deleting.
            let base = (item.path as NSString).lastPathComponent
            if base == "xyzlcu" && (item.path as NSString).deletingLastPathComponent == locations.binDir { continue }
            if base == "xyzlcu-core" && (item.path as NSString).deletingLastPathComponent == locations.binDir { continue }
            if base == "active" || base == "XYZLCU.app" { continue }
            if dryRun {
                removed.append(item.path)
                removedFiles += item.files
                freed += item.bytes
                continue
            }
            do {
                try FileManager.default.removeItem(atPath: item.path)
                removed.append(item.path)
                removedFiles += item.files
                freed += item.bytes
                if item.removeParentIfEmpty { parents.insert((item.path as NSString).deletingLastPathComponent) }
            } catch {
                errors.append("cannot remove \(item.path)")
            }
        }
        if !dryRun {
            for parent in parents {
                if let names = try? FileManager.default.contentsOfDirectory(atPath: parent), names.isEmpty {
                    _ = rmdir(parent)
                }
            }
            if let st = lstatInfo(locations.libDir), isDirectory(st),
               let names = try? FileManager.default.contentsOfDirectory(atPath: locations.libDir), names.isEmpty {
                _ = rmdir(locations.libDir)
            }
        }
        return LegacyCleanResult(removed: removed, removedFiles: removedFiles, freedBytes: freed, errors: errors)
    }

    /// Cleanable bytes including legacy leftovers when locations are given.
    public static func quickCleanableBytes(directory: String, legacy locations: LegacyCleanupLocations?) -> Int64 {
        var total = quickCleanableBytes(directory: directory)
        if let locations { total += scanLegacy(locations: locations).bytes }
        return total
    }
}
