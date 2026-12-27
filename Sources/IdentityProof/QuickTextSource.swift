#if os(macOS)
import Foundation
import Darwin

/// A snapshot explicitly chosen by the user. Never retain a URL, a file name,
/// or an open descriptor in the draft history or pass one to the planner.
struct QuickTextSource: Equatable, Sendable {
    enum Failure: Error, Equatable {
        case unsupported, tooLarge, invalidText, unavailable, changed, stopped, timeout, busy
    }

    static let maximumBytes = 24 * 1024
    static let extensions = ["txt", "md", "markdown"]
    let text: String

    /// Count UTF-8 before allocating a second copy of editor text. Never
    /// trim, truncate, or reinterpret a pasted path as a file selection.
    init(text: String) throws {
        guard text.utf8.prefix(Self.maximumBytes + 1).count <= Self.maximumBytes else {
            throw Failure.tooLarge
        }
        try self.init(bytes: Data(text.utf8))
    }

    init(bytes: Data) throws {
        guard bytes.count <= Self.maximumBytes else { throw Failure.tooLarge }
        // Foundation's encoding initializer strips a leading UTF-8 BOM.
        // Decode without stripping it and reject any replacement or byte loss.
        let value = String(decoding: bytes, as: UTF8.self)
        guard !bytes.isEmpty, value.utf8.elementsEqual(bytes) else { throw Failure.invalidText }
        var visible = false
        for (index, scalar) in value.unicodeScalars.enumerated() {
            // Preserve original line endings, indentation and an initial BOM.
            if index == 0 && scalar.value == 0xfeff { continue }
            if scalar.value == 9 || scalar.value == 10 || scalar.value == 13 { continue }
            guard !scalar.properties.isBidiControl, scalar.properties.generalCategory != .control,
                  scalar.value != 0xfeff else { throw Failure.invalidText }
            if !scalar.properties.isWhitespace && !scalar.properties.isDefaultIgnorableCodePoint {
                visible = true
            }
        }
        guard visible else { throw Failure.invalidText }
        text = value
    }

    static func read(_ url: URL, cancelled: () -> Bool = { false }) throws -> Self {
        try Self(bytes: snapshot(url, allowed: extensions, limit: maximumBytes, cancelled: cancelled))
    }

    /// File origins must be explicit. Different decoders use the same
    /// descriptor, size, locality and concurrent replacement checks.
    static func snapshot(_ url: URL, allowed: [String], limit: Int, cancelled: () -> Bool) throws -> Data {
        guard url.isFileURL, (url.host ?? "").isEmpty, url.query == nil, url.fragment == nil,
              !url.hasDirectoryPath, !url.path.utf8.contains(0), !url.lastPathComponent.hasPrefix("."),
              allowed.contains(url.pathExtension.lowercased()) else { throw Failure.unsupported }
        func check() throws {
            if cancelled() { throw Failure.stopped }
        }
        try check()
        // Reject non-regular entries before asking Foundation about the file.
        // Open a fresh descriptor and repeat the identity check after the read.
        let path = url.path
        var entry = stat()
        guard lstat(path, &entry) == 0 else { throw Failure.unavailable }
        guard entry.st_mode & S_IFMT == S_IFREG, entry.st_flags & UInt32(SF_DATALESS) == 0
        else { throw Failure.unsupported }
        guard entry.st_size > 0 else { throw Failure.invalidText }
        guard entry.st_size <= limit else { throw Failure.tooLarge }
        let keys: Set<URLResourceKey> = [.volumeIsLocalKey, .isAliasFileKey]
        let location = URL(fileURLWithPath: path)
        let properties: URLResourceValues
        do { properties = try location.resourceValues(forKeys: keys) }
        catch { throw Failure.unavailable }
        guard properties.volumeIsLocal == true, properties.isAliasFile == false,
              !FileManager.default.isUbiquitousItem(at: location) else { throw Failure.unsupported }

        func sameFile(_ other: stat) -> Bool {
            entry.st_dev == other.st_dev && entry.st_ino == other.st_ino &&
            entry.st_size == other.st_size && other.st_mode & S_IFMT == S_IFREG &&
            other.st_flags & UInt32(SF_DATALESS) == 0 && other.st_nlink > 0 &&
            entry.st_mtimespec.tv_sec == other.st_mtimespec.tv_sec &&
            entry.st_mtimespec.tv_nsec == other.st_mtimespec.tv_nsec &&
            entry.st_ctimespec.tv_sec == other.st_ctimespec.tv_sec &&
            entry.st_ctimespec.tv_nsec == other.st_ctimespec.tv_nsec
        }

        try check()
        let fd = Darwin.open(path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { throw Failure.unavailable }
        defer { Darwin.close(fd) }
        var opened = stat()
        guard fstat(fd, &opened) == 0, sameFile(opened) else { throw Failure.changed }

        let expected = Int(opened.st_size)
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while true {
            try check()
            let count = min(buffer.count, expected + 1 - data.count)
            let n = buffer.withUnsafeMutableBytes { Darwin.read(fd, $0.baseAddress, count) }
            if n < 0 && errno == EINTR { continue }
            guard n >= 0 else { throw Failure.unavailable }
            if n == 0 { break }
            guard data.count + n <= expected else { throw Failure.changed }
            data.append(contentsOf: buffer.prefix(n))
        }
        try check()
        var final = stat(), linked = stat()
        guard data.count == expected, fstat(fd, &final) == 0, lstat(path, &linked) == 0,
              sameFile(final), sameFile(linked) else { throw Failure.changed }
        try check()
        return data
    }
}
#endif
