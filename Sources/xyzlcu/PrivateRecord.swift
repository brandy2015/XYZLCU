import Darwin
import Foundation

/// Publish only complete owner-readable/writable data. Foundation's atomic
/// write followed by chmod can briefly expose a record with broader mode
/// bits; concurrent reservation readers are deliberately strict about mode.
/// The temporary inode is private from creation and the rename is local to
/// the destination directory. This is process-crash atomicity, not a promise
/// of filesystem durability after power loss.
func publishPrivateRecord(_ data: Data, to path: String) throws {
    guard !data.isEmpty, data.count <= 65536, path.hasPrefix("/") else {
        try fail("Invalid bounded private record.", code: 6)
    }
    let directory = (path as NSString).deletingLastPathComponent
    let temporary = directory + "/.xyzlcu-record-" + UUID().uuidString
    let fd = open(temporary, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
    guard fd >= 0 else { try fail("Cannot create private record.", code: 6) }
    defer {
        close(fd)
        _ = unlink(temporary)
    }
    // An unusually restrictive umask must not leave the published file
    // inaccessible. Set the exact mode before any bytes are written.
    guard fchmod(fd, 0o600) == 0 else { try fail("Cannot set private record permissions.", code: 6) }
    var info = stat()
    guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
          info.st_uid == getuid(), info.st_nlink == 1,
          info.st_mode & 0o777 == 0o600 else {
        try fail("Cannot prove the private record inode.", code: 6)
    }
    try data.withUnsafeBytes { bytes in
        guard let base = bytes.baseAddress else { try fail("Missing private record data.", code: 6) }
        var offset = 0
        while offset < bytes.count {
            let written = Darwin.write(fd, base.advanced(by: offset), bytes.count - offset)
            if written < 0, errno == EINTR { continue }
            guard written > 0 else { try fail("Incomplete private record write.", code: 6) }
            offset += written
        }
    }
    guard rename(temporary, path) == 0 else { try fail("Cannot publish private record atomically.", code: 6) }
}
