import Darwin
import Foundation

/// Called only after the user has confirmed the exact command. This value has
/// no client, launch, or credential lookup capability.
enum CodexRegistration {
    static let byteLimit = 1_048_576
    private static let fileName = "config.toml"
    private static let writeError = "readiness.error.write_config"
    private static let changed = "readiness.error.changed_config"

    enum RegistrationResult: Equatable, Sendable {
        case success(backup: String?)
        case alreadyPresent
        case readConfigFailed
        case backupFailed(String)
        case writeFailed(String)
        case uncertain
    }

    static func escapedCommand(_ command: String) -> String? {
        let forbidden = CharacterSet.controlCharacters.union(.newlines)
        guard command.hasPrefix("/"), command.utf8.count < Int(PATH_MAX),
              !command.unicodeScalars.contains(where: forbidden.contains) else { return nil }
        return command.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }

    private enum Entry { case absent, present, unsupported, interrupted }

    /// A conservative check of the table namespace, not a general TOML
    /// validator. Never append inside a value or extend a sealed inline table.
    private static func entry(in data: Data, deadline: ContinuousClock.Instant) -> Entry {
        guard data.count <= byteLimit, !data.contains(0), data.last != 13,
              String(data: data, encoding: .utf8) != nil else { return .unsupported }
        var stack = [UInt8]()
        var section = [String]()
        var found = false
        for raw in data.split(separator: 10, maxSplits: 65_536, omittingEmptySubsequences: false) {
            if Task.isCancelled || ContinuousClock.now >= deadline { return .interrupted }
            if raw.contains(10) { return .unsupported }
            var line = Array(raw)
            if line.last == 13 { line.removeLast() }
            let continued = !stack.isEmpty
            var quote: UInt8?
            var escaped = false
            var assignment: Int?
            var end = line.count
            for (index, ch) in line.enumerated() {
                guard ch == 9 || (ch >= 32 && ch != 127) else { return .unsupported }
                if let delimiter = quote {
                    if escaped { escaped = false }
                    else if ch == delimiter { quote = nil }
                    else if ch == 92 && delimiter == 34 { escaped = true }
                } else if ch == 35 {  // Comment outside a string.
                    end = index
                    break
                } else if ch == 34 || ch == 39 {
                    if index + 2 < line.count && line[index + 1] == ch && line[index + 2] == ch { return .unsupported }
                    quote = ch
                } else if ch == 91 || ch == 123 {
                    guard stack.count < 64 else { return .unsupported }
                    stack.append(ch + 2)
                } else if ch == 93 || ch == 125 {
                    guard stack.popLast() == ch else { return .unsupported }
                } else if ch == 61 && stack.isEmpty {
                    guard assignment == nil, !continued else { return .unsupported }
                    assignment = index
                }
            }
            guard quote == nil else { return .unsupported }
            if continued { continue }
            let body = String(decoding: line[..<end], as: UTF8.self).trimmingCharacters(in: .whitespaces)
            if body.isEmpty { continue }
            if body.hasPrefix("[") {
                let array = body.hasPrefix("[[")
                guard assignment == nil, stack.isEmpty, body.hasSuffix(array ? "]]" : "]"),
                      let keys = keys(body.dropFirst(array ? 2 : 1).dropLast(array ? 2 : 1)) else { return .unsupported }
                section = keys
                if keys.first == "mcp_servers" {
                    guard !array else { return .unsupported }
                    if keys.dropFirst().first == "xyzlcu" { found = true }
                }
            } else {
                guard let assignment, assignment + 1 < end,
                      !body.hasSuffix("=") || !stack.isEmpty,
                      let name = keys(Substring(String(decoding: line[..<assignment], as: UTF8.self))) else { return .unsupported }
                let path = section + name
                if path.first == "mcp_servers" {
                    guard path.count > 1 else { return .unsupported }
                    if path[1] == "xyzlcu" { found = true }
                }
            }
        }
        guard stack.isEmpty else { return .unsupported }
        return found ? .present : .absent
    }

    private static func keys(_ raw: Substring) -> [String]? {
        guard raw.utf8.count <= 8192 else { return nil }
        var parts = [String]()
        var key = raw
        func skipSpace() { key = key.drop(while: { $0 == " " || $0 == "\t" }) }
        while parts.count < 64 {
            skipSpace()
            guard let first = key.first else { return nil }
            let part: Substring
            if first == "\"" || first == "'" {
                key = key.dropFirst()
                guard let end = key.firstIndex(of: first) else { return nil }
                part = key[..<end]
                if first == "\"" && part.contains("\\") { return nil }
                key = key[end...].dropFirst()
            } else {
                part = key.prefix(while: { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-") })
                guard !part.isEmpty else { return nil }
                key = key[part.endIndex...]
            }
            parts.append(part.lowercased())
            skipSpace()
            if key.isEmpty { return parts }
            guard key.first == "." else { return nil }
            key = key.dropFirst()
        }
        return nil
    }
}

extension CodexRegistration {
    static func register(home: String, command: String) -> RegistrationResult {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        guard let escaped = escapedCommand(command), home.hasPrefix("/"), !home.utf8.contains(0),
              !Task.isCancelled else { return .writeFailed(writeError) }
        let directory = home + "/.codex"
        if mkdir(directory, 0o700) != 0 && errno != EEXIST { return .writeFailed(writeError) }
        let dir = open(directory, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard dir >= 0 else { return .readConfigFailed }
        defer { close(dir) }
        guard ownsDirectory(dir, directory) else { return .readConfigFailed }
        // Cooperating writers serialize the whole operation, including creation
        // and replacement of the config inode. A busy lease never blocks the UI.
        guard flock(dir, LOCK_EX | LOCK_NB) == 0 else { return .writeFailed(changed) }
        var initial = stat()
        let exists = fstatat(dir, fileName, &initial, AT_SYMLINK_NOFOLLOW) == 0
        guard exists ? allowedFile(initial) : errno == ENOENT else { return .readConfigFailed }
        let old = exists ? openat(dir, fileName, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC) : -1
        defer { if old >= 0 { close(old) } }
        let bytes: Data
        if exists {
            guard old >= 0, flock(old, LOCK_EX | LOCK_NB) == 0 else { return .writeFailed(changed) }
            guard let value = readFile(dir, fileName, old, expected: initial) else { return .readConfigFailed }
            bytes = value
        } else {
            bytes = Data()
        }
        switch entry(in: bytes, deadline: deadline) {
        case .present: return .alreadyPresent
        case .unsupported: return .writeFailed("readiness.error.manual_config")
        case .interrupted: return .writeFailed(changed)
        case .absent: break
        }

        let newline = bytes.firstIndex(of: 10).map { $0 > 0 && bytes[$0 - 1] == 13 } == true ? "\r\n" : "\n"
        var updated = bytes
        if !bytes.isEmpty {
            if bytes.last != 10 { updated.append(contentsOf: newline.utf8) }
            updated.append(contentsOf: newline.utf8)
        }
        let lines = ["[mcp_servers.xyzlcu]", "command = \"\(escaped)\"", "args = [\"mcp\"]", ""]
        updated.append(contentsOf: lines.joined(separator: newline).utf8)
        guard updated.count <= byteLimit, !Task.isCancelled, ContinuousClock.now < deadline,
              ownsDirectory(dir, directory) else { return .writeFailed(writeError) }

        let id = UUID().uuidString.lowercased()
        let stageName = ".xyzlcu-swap-\(id)"
        let backupName = "\(fileName).xyzlcu-backup-\(Int(Date().timeIntervalSince1970))-\(id)"
        let mode: mode_t = exists ? initial.st_mode & 0o777 : 0o600
        guard let stage = create(dir, stageName, updated, mode: mode, group: initial.st_gid) else { return .writeFailed(writeError) }
        var published = false
        defer {
            if !published && readFile(dir, stageName, stage) == updated { discardOwned(dir, stageName, stage) }
            close(stage)
        }
        var staged = stat()
        guard fstat(stage, &staged) == 0 else { return .writeFailed(writeError) }
        var backupInfo = stat()
        let backup: Int32
        if exists {
            guard let fd = create(dir, backupName, bytes, mode: 0o600, group: initial.st_gid) else { return .backupFailed(writeError) }
            backup = fd
        } else {
            backup = -1
        }
        defer { if backup >= 0 { close(backup) } }
        guard !exists || (fstat(backup, &backupInfo) == 0 && backupInfo.st_mode & 0o777 == 0o600) else {
            return .backupFailed(writeError)
        }

        #if XYZLCU_REGISTRATION_TEST
        CodexRegistrationChecks.interleave(directory: directory, phase: .beforeCheck)
        #endif
        guard ownsDirectory(dir, directory), readFile(dir, stageName, stage, expected: staged) == updated,
              !exists || readFile(dir, backupName, backup, expected: backupInfo) == bytes,
              !exists || readFile(dir, fileName, old, expected: initial) == bytes,
              !Task.isCancelled, ContinuousClock.now < deadline else { return .writeFailed(changed) }
        #if XYZLCU_REGISTRATION_TEST
        CodexRegistrationChecks.interleave(directory: directory, phase: .beforeRename)
        #endif
        // Preserve any last-moment replacement by an unrelated editor at the
        // swap path. No plain overwrite fallback on an unsupported volume.
        let flags = UInt32(exists ? RENAME_SWAP : RENAME_EXCL)
        guard renameatx_np(dir, stageName, dir, fileName, flags) == 0 else {
            guard readFile(dir, stageName, stage, expected: staged) == updated else { return .uncertain }
            return .writeFailed(changed)
        }
        published = true
        #if XYZLCU_REGISTRATION_TEST
        CodexRegistrationChecks.interleave(directory: directory, phase: .afterRename)
        #endif
        guard ownsDirectory(dir, directory), readFile(dir, fileName, stage, expected: staged) == updated,
              !exists || readFile(dir, backupName, backup, expected: backupInfo) == bytes,
              !exists || readFile(dir, stageName, old, expected: initial) == bytes else { return .uncertain }
        if exists && !discardOwned(dir, stageName, old) { return .uncertain }
        return .success(backup: exists ? directory + "/" + backupName : nil)
    }
}

private extension CodexRegistration {
    static func noExtendedACL(_ fd: Int32) -> Bool {
        errno = 0
        guard let acl = acl_get_fd_np(fd, ACL_TYPE_EXTENDED) else { return errno == ENOENT }
        defer { acl_free(UnsafeMutableRawPointer(acl)) }
        var entry: acl_entry_t?
        return acl_valid(acl) == 0 && acl_get_entry(acl, ACL_FIRST_ENTRY.rawValue, &entry) < 0 && errno == EINVAL
    }

    static func matches(_ a: stat, _ b: stat) -> Bool {
        a.st_dev == b.st_dev && a.st_ino == b.st_ino && a.st_mode == b.st_mode &&
            a.st_uid == b.st_uid && a.st_gid == b.st_gid
    }

    static func ownsDirectory(_ dir: Int32, _ path: String) -> Bool {
        var held = stat(), named = stat()
        return fstat(dir, &held) == 0 && lstat(path, &named) == 0 && matches(held, named) &&
            held.st_mode & S_IFMT == S_IFDIR && held.st_uid == geteuid() &&
            held.st_mode & 0o022 == 0 && noExtendedACL(dir)
    }

    static func allowedFile(_ value: stat) -> Bool {
        value.st_mode & S_IFMT == S_IFREG && value.st_uid == geteuid() && value.st_nlink == 1 &&
            value.st_mode & 0o7733 == 0o600 && value.st_size >= 0 && value.st_size <= byteLimit
    }

    static func stillOwned(_ dir: Int32, _ name: String, _ fd: Int32, _ state: inout stat) -> Bool {
        var named = stat()
        return fstat(fd, &state) == 0 && fstatat(dir, name, &named, AT_SYMLINK_NOFOLLOW) == 0 &&
            matches(state, named) && allowedFile(state) && noExtendedACL(fd)
    }

    static func readFile(_ dir: Int32, _ name: String, _ fd: Int32, expected: stat? = nil) -> Data? {
        var before = stat(), after = stat()
        guard stillOwned(dir, name, fd, &before) else { return nil }
        if let expected, !matches(expected, before) || expected.st_size != before.st_size { return nil }
        var data = Data(count: Int(before.st_size))
        let complete = data.withUnsafeMutableBytes { (buffer: UnsafeMutableRawBufferPointer) -> Bool in
            guard let start = buffer.baseAddress else { return buffer.isEmpty }
            var done = 0
            while done < buffer.count {
                let count = pread(fd, start.advanced(by: done), buffer.count - done, off_t(done))
                guard count > 0 else { return false }
                done += count
            }
            return true
        }
        guard complete, stillOwned(dir, name, fd, &after), matches(before, after),
              before.st_size == after.st_size, before.st_mtimespec.tv_sec == after.st_mtimespec.tv_sec,
              before.st_mtimespec.tv_nsec == after.st_mtimespec.tv_nsec else { return nil }
        return data
    }

    static func create(_ dir: Int32, _ name: String, _ data: Data, mode: mode_t, group: gid_t) -> Int32? {
        let fd = openat(dir, name, O_RDWR | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { return nil }
        var done = false
        defer {
            if !done {
                discardOwned(dir, name, fd)
                close(fd)
            }
        }
        var state = stat()
        guard fchmod(fd, 0o600) == 0, stillOwned(dir, name, fd, &state), flock(fd, LOCK_EX | LOCK_NB) == 0,
              mode & 0o040 == 0 || state.st_gid == group else { return nil }
        let complete = data.withUnsafeBytes { buffer -> Bool in
            guard let start = buffer.baseAddress else { return buffer.isEmpty }
            var offset = 0
            while offset < buffer.count {
                let count = write(fd, start.advanced(by: offset), buffer.count - offset)
                guard count > 0 else { return false }
                offset += count
            }
            return true
        }
        guard complete, fchmod(fd, mode) == 0, fsync(fd) == 0,
              readFile(dir, name, fd) == data, fstat(fd, &state) == 0,
              state.st_mode & 0o777 == mode else { return nil }
        done = true
        return fd
    }

    @discardableResult
    static func discardOwned(_ dir: Int32, _ name: String, _ fd: Int32) -> Bool {
        var state = stat()
        guard stillOwned(dir, name, fd, &state) else { return false }
        return unlinkat(dir, name, 0) == 0
    }
}
