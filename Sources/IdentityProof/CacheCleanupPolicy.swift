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
}
