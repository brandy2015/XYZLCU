#if os(macOS)
import Darwin
import Foundation

/// The menu and CLI share the same bounded reads and sibling lock. A missing
/// record is the default configuration. Unrecognised state is never "open".
public enum AgentControlStorage {
    public enum Failure: Error {
        case unreadable
        case lockUnavailable
        case resetFailed
        case resetRequired
        case invalidCommand
        case publication(String)
    }

    public static func readData(at path: String, limit: Int = 8_192) throws -> Data? {
        guard (1...1_048_576).contains(limit) else { throw Failure.unreadable }
        let fd = open(path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
        guard fd >= 0 else {
            if errno == ENOENT { return nil }
            throw Failure.unreadable
        }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { file.closeFile() }
        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
              info.st_uid == getuid(), info.st_nlink == 1, info.st_size > 0, info.st_size <= limit,
              let data = try file.read(upToCount: limit + 1), data.count == info.st_size else {
            throw Failure.unreadable
        }
        return data
    }

    public static func read(at path: String) throws -> AgentControlRecord? {
        guard let data = try readData(at: path) else { return nil }
        // Reject duplicate keys and NSNumber's 0/1 to Bool bridging before
        // interpreting the one-shot authorisation field.
        let value = try JSONValue.parse(data, maximumBytes: 8_192)
        guard value["allowOnce"] == nil || value["allowOnce"]?.bool != nil,
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let record = AgentControlRecord.parse(object) else { throw Failure.unreadable }
        return record
    }

    /// Only a missing preference means the user has not configured it.
    /// In particular a damaged Guide record must never enable input.
    public static func readGuideMode(at path: String) throws -> Bool {
        guard let data = try readData(at: path) else { return false }
        let value = try JSONValue.parse(data, maximumBytes: 8_192)
        guard value["schema"]?.string == GuideModeState.schema,
              let enabled = value["enabled"]?.bool else { throw Failure.unreadable }
        return enabled
    }

    public static func readSessionScope(at path: String) throws -> SessionScopePolicy.Scope {
        guard let data = try readData(at: path, limit: 262_144) else { return .init() }
        let value = try JSONValue.parse(data)
        // Older files used "apps" and did not always store clipboard
        // preferences. Never reinterpret an invalid list as unrestricted.
        let versioned = value["schema"] != nil
        guard !versioned || value["schema"]?.string == SessionScopePolicy.schema,
              value["allowedBundleIds"] == nil || value["apps"] == nil,
              let apps = (value["allowedBundleIds"] ?? value["apps"])?.array else { throw Failure.unreadable }
        let ids = try apps.map { entry -> String in
            guard let id = entry.string, SessionScopePolicy.looksLikeBundleId(id) else { throw Failure.unreadable }
            return id
        }
        let allowed = try SessionScopePolicy.normalize(ids).get()
        if let flag = value["unrestricted"], flag.bool != allowed.isEmpty { throw Failure.unreadable }
        func clipboard(_ key: String) throws -> Bool {
            if !versioned, value[key] == nil { return true }
            guard let flag = value[key]?.bool else { throw Failure.unreadable }
            return flag
        }
        return try .init(allowedBundleIds: allowed, clipboardRead: clipboard("clipboardRead"),
                         clipboardWrite: clipboard("clipboardWrite"))
    }

    /// The caller supplies an absolute deadline so queued work cannot extend
    /// the time for which a user's decision is valid. Never wait on AppKit.
    public static func withLock<T>(at path: String,
                                   until end: ContinuousClock.Instant = .now + .milliseconds(500),
                                   waitForLock: Bool = true,
                                   checkpoint: () throws -> Void = {},
                                   _ body: () throws -> T) throws -> T {
        try checkpoint()
        let directory = (path as NSString).deletingLastPathComponent
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let fd = open(directory + "/agent-control.lock", O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK, 0o600)
        guard fd >= 0 else { throw Failure.lockUnavailable }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
              info.st_uid == getuid(), info.st_nlink == 1 else { throw Failure.lockUnavailable }
        while ContinuousClock.now < end {
            try checkpoint()
            if flock(fd, LOCK_EX | LOCK_NB) == 0 {
                defer { _ = flock(fd, LOCK_UN) }
                var current = stat()
                guard lstat(directory + "/agent-control.lock", &current) == 0,
                      current.st_dev == info.st_dev, current.st_ino == info.st_ino,
                      ContinuousClock.now < end else { throw Failure.lockUnavailable }
                try checkpoint()
                return try body()
            }
            guard waitForLock, errno == EWOULDBLOCK || errno == EINTR else { break }
            Thread.sleep(forTimeInterval: 0.005)
        }
        try checkpoint()
        throw Failure.lockUnavailable
    }

    /// The menu writes account-wide state, independently of the current CLI
    /// socket. Authorising requests must not queue behind an unrelated writer
    /// and clear a later stop. The UI reports contention instead.
    public static func applyMenuCommand(_ command: String, at path: String,
                                        until end: ContinuousClock.Instant) throws {
        let directory = (path as NSString).deletingLastPathComponent
        try withLock(at: path, until: end, waitForLock: false) {
            let current: AgentControlRecord
            do { current = try read(at: path) ?? AgentControlRecord() }
            catch {
                // Only explicit recovery or a restrictive command may
                // replace an unreadable record. Speed and Allow cannot.
                guard ["resume", "loop-reset", "deny", "takeover", "emergency-stop"].contains(command)
                else { throw Failure.unreadable }
                current = AgentControlRecord(mode: .stopped)
            }
            let now = Int(Date().timeIntervalSince1970)
            if (command == "resume" || command == "allow"), requiresReset(in: directory) {
                throw Failure.resetRequired
            }
            let next: AgentControlRecord
            if let speed = AgentControlCenterState.speedSelection(command) {
                next = AgentControlCenterState.setSpeed(speed, in: current, now: now)
            } else {
                let action = command == "loop-reset" ? "resume" : command
                guard let record = AgentControlCenterState.apply(action, to: current, now: now)
                else { throw Failure.invalidCommand }
                next = record
            }
            try commit(next, at: path, resetting: command == "loop-reset" ? directory : nil) {
                guard ContinuousClock.now < end else { throw Failure.lockUnavailable }
            }
        }
    }

    /// An emergency stop that lost the control lock still needs to reach
    /// running commands. Unlike a one-shot notification this requires reset.
    public static func latchStop(in directory: String) throws {
        let data = try JSONSerialization.data(withJSONObject: [
            "schema": UserTakeoverPolicy.schema, "reason": "emergency-stop",
            "at": Date().timeIntervalSince1970
        ])
        try publishPrivateRecord(data, to: directory + "/user-takeover.json")
    }

    public static func takeoverReason(_ data: Data) throws -> String {
        let object = try JSONValue.parse(data, maximumBytes: 8_192)
        guard object["schema"] == nil || object["schema"]?.string == UserTakeoverPolicy.schema,
              let reason = object["reason"]?.string,
              ["mouse-override", "double-escape", "emergency-stop"].contains(reason)
        else { throw Failure.unreadable }
        return reason
    }

    public static func requiresReset(in directory: String) -> Bool {
        do {
            guard let data = try readData(at: directory + "/user-takeover.json") else { return false }
            return try takeoverReason(data) == "emergency-stop"
        } catch { return true }
    }

    /// All reset operations share the lock with admission. In particular a
    /// failed unlink or a busy lock must never trigger an independent resume.
    private static func clearTakeover(in directory: String) throws {
        for name in ["action-loop.json", "user-takeover.json"] {
            guard unlink(directory + "/" + name) == 0 || errno == ENOENT else { throw Failure.resetFailed }
        }
    }

    /// Stage the entire replacement first. A late deadline, write failure
    /// or lock refusal must leave the old marker in place. If the final
    /// rename fails after unlink, request a persistent stop again.
    public static func commit(_ record: AgentControlRecord, at path: String,
                              resetting directory: String? = nil,
                              checkpoint: () throws -> Void = {}) throws {
        let data = try JSONSerialization.data(withJSONObject: record.object, options: [.sortedKeys])
        guard data.count <= 8_192 else { throw Failure.unreadable }
        var cleared = false
        do {
            try publishPrivateRecord(data, to: path) {
                try checkpoint()
                if let directory {
                    try clearTakeover(in: directory)
                    cleared = true
                }
            }
        } catch {
            if cleared, let directory { try latchStop(in: directory) }
            throw error
        }
    }

    /// Publish only complete owner-readable/writable data. Foundation's atomic
    /// write followed by chmod can briefly expose a record with broader mode
    /// bits; concurrent reservation readers are deliberately strict about mode.
    /// The temporary inode is private from creation and the rename is local to
    /// the destination directory. This is process-crash atomicity, not a promise
    /// of filesystem durability after power loss.
    public static func publishPrivateRecord(_ data: Data, to path: String,
                                            beforeCommit: () throws -> Void = {}) throws {
        guard !data.isEmpty, data.count <= 65536, path.hasPrefix("/") else {
            throw Failure.publication("Invalid bounded private record.")
        }
        let directory = (path as NSString).deletingLastPathComponent
        let temporary = directory + "/.xyzlcu-record-" + UUID().uuidString
        let fd = open(temporary, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw Failure.publication("Cannot create private record.") }
        defer {
            close(fd)
            _ = unlink(temporary)
        }
        // An unusually restrictive umask must not leave the published file
        // inaccessible. Set the exact mode before any bytes are written.
        guard fchmod(fd, 0o600) == 0 else { throw Failure.publication("Cannot set private record permissions.") }
        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
              info.st_uid == getuid(), info.st_nlink == 1,
              info.st_mode & 0o777 == 0o600 else {
            throw Failure.publication("Cannot prove the private record inode.")
        }
        try data.withUnsafeBytes { bytes in
            guard let base = bytes.baseAddress else { throw Failure.publication("Missing private record data.") }
            var offset = 0
            while offset < bytes.count {
                let written = Darwin.write(fd, base.advanced(by: offset), bytes.count - offset)
                if written < 0, errno == EINTR { continue }
                guard written > 0 else { throw Failure.publication("Incomplete private record write.") }
                offset += written
            }
        }
        try beforeCommit()
        guard rename(temporary, path) == 0 else { throw Failure.publication("Cannot publish private record atomically.") }
    }
}
#endif
