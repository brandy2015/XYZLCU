#if os(macOS)
import Darwin
import Foundation

/// Only this finite set and a numeric exit status can reach the menu or
/// readiness panel. Neither raw stderr nor provider-controlled error text
/// belongs in view state, even for malformed or double-escaped JSON.
enum UpgradeFailure: Equatable, Sendable {
    case missingCLI
    case launch
    case output
    case active
    case usage
    case network
    case verification
    case installation
    case status(Int32)
    case uncertain

    var localizationKey: String {
        switch self {
        case .missingCLI: return "menu.updates.failure.missing"
        case .launch: return "menu.updates.failure.launch"
        case .output: return "menu.updates.failure.output"
        case .active: return "menu.updates.failure.active"
        case .usage: return "menu.updates.failure.usage"
        case .network: return "menu.updates.failure.network"
        case .verification: return "menu.updates.failure.verification"
        case .installation: return "menu.updates.failure.installation"
        case .status: return "menu.updates.failure.status"
        case .uncertain: return "menu.updates.failure.uncertain"
        }
    }
}

enum UpgradeDiagnostics {
    static let maximumBytes = 64 * 1024

    /// The CLI prints one pretty-printed JSON object to stdout and may also
    /// write the same error to stderr. Either stream may be flushed first.
    /// Only accept a complete object, with at most its own matching message.
    static func classify(_ data: Data, exitCode: Int32) -> UpgradeFailure {
        let fallback = UpgradeFailure.status(exitCode)
        guard !data.isEmpty, data.count <= maximumBytes,
              let string = String(data: data, encoding: .utf8) else { return fallback }
        let text = string.trimmingCharacters(in: .newlines)
        let json: Substring, duplicate: Substring?
        if text.hasPrefix("error: "), let start = text.range(of: "\n{", options: .backwards) {
            json = text[text.index(after: start.lowerBound)...]
            duplicate = text[..<start.lowerBound]
        } else if text.hasPrefix("{"), let end = text.range(of: "}\nerror: ") {
            let after = text.index(after: end.lowerBound)
            json = text[..<after]
            duplicate = text[text.index(after: after)...]
        } else {
            json = text[...]
            duplicate = nil
        }
        guard var object = try? JSONValue.parse(Data(json.utf8), maximumBytes: maximumBytes, maximumDepth: 4).object else {
            return fallback
        }
        if let write = object.removeValue(forKey: "cacheWrite") {
            guard let raw = write.string, UpdateStatusRecord.CacheWrite(rawValue: raw) != nil else { return fallback }
        }
        guard Set(object.keys) == ["ok", "code", "error"], object["ok"]?.bool == false,
              let code = object["code"]?.string, let message = object["error"]?.string, !message.isEmpty else {
            return fallback
        }
        if let duplicate, !duplicate.utf8.elementsEqual(("error: " + message).utf8) { return fallback }
        switch (exitCode, code) {
        case (2, "UPDATE_USAGE_ERROR"): return .usage
        case (1, "UPDATE_NETWORK_ERROR"): return .network
        case (1, "UPDATE_VERIFICATION_FAILED"): return .verification
        case (1, "UPDATE_INSTALL_FAILED"): return .installation
        default: return fallback
        }
    }

    /// Read only the original descriptor, without seeking the child's shared
    /// output position. Oversized files need no allocation or prefix guess.
    static func read(_ fd: Int32, exitCode: Int32) -> UpgradeFailure {
        guard let data = UpdateFileRead.data(fd, limit: maximumBytes) else { return .status(exitCode) }
        return classify(data, exitCode: exitCode)
    }
}

enum UpdateFileRead {
    static func data(_ fd: Int32, limit: Int) -> Data? {
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
              info.st_uid == geteuid(), info.st_size > 0, info.st_size <= limit else { return nil }
        let size = Int(info.st_size)
        var data = Data(count: size)
        let complete = data.withUnsafeMutableBytes { (bytes: UnsafeMutableRawBufferPointer) -> Bool in
            guard let start = bytes.baseAddress else { return false }
            var offset = 0
            while offset < size {
                let count = pread(fd, start.advanced(by: offset), size - offset, off_t(offset))
                if count < 0, errno == EINTR { continue }
                guard count > 0 else { return false }
                offset += count
            }
            return true
        }
        var after = stat()
        guard complete, fstat(fd, &after) == 0, after.st_size == info.st_size else { return nil }
        return data
    }

    static func cache(path: String, limit: Int) -> Data? {
        guard !path.isEmpty, !path.utf8.contains(0) else { return nil }
        let fd = open(path, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_nlink == 1 else { return nil }
        return data(fd, limit: limit)
    }

}

/// Publish a private, complete cache in its original directory. Do not
/// chmod by pathname after publication, which could follow a replacement.
enum UpdateCacheWriter {
    private static func replaceableCache(in dir: Int32, name: String) -> Bool {
        var info = stat()
        guard fstatat(dir, name, &info, AT_SYMLINK_NOFOLLOW) == 0 else { return errno == ENOENT }
        return info.st_mode & S_IFMT == S_IFREG && info.st_uid == geteuid() && info.st_nlink == 1
    }

    static func write(_ data: Data, directory: String, name: String) throws {
        let unsafe = UpdateStatusRecord.CacheFailure.unsafeDestination
        guard !name.isEmpty, name != ".", name != "..", !name.contains("/"), !name.utf8.contains(0),
              !directory.utf8.contains(0) else { throw unsafe }
        let dir = open(directory, O_DIRECTORY | O_RDONLY | O_CLOEXEC)
        guard dir >= 0 else { throw unsafe }
        defer { close(dir) }
        guard replaceableCache(in: dir, name: name) else { throw unsafe }
        let stage = ".update-status-\(UUID().uuidString)"
        let fd = openat(dir, stage, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw unsafe }
        func ownsStage() -> Bool {
            var file = stat(), entry = stat()
            return fstat(fd, &file) == 0 && fstatat(dir, stage, &entry, AT_SYMLINK_NOFOLLOW) == 0
                && file.st_ino == entry.st_ino && file.st_dev == entry.st_dev && file.st_nlink == 1
                && file.st_mode & S_IFMT == S_IFREG && file.st_uid == geteuid()
        }
        var published = false
        defer {
            if !published && ownsStage() { unlinkat(dir, stage, 0) }
            close(fd)
        }
        guard fchmod(fd, 0o600) == 0 else { throw unsafe }
        try FileHandle(fileDescriptor: fd, closeOnDealloc: false).write(contentsOf: data)
        guard ownsStage(), replaceableCache(in: dir, name: name),
              renameat(dir, stage, dir, name) == 0 else { throw unsafe }
        published = true
    }
}
#endif
