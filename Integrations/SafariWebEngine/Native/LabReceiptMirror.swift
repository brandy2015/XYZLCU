import Foundation
import CoreFoundation
import Security
import Darwin

/// Immutable historical browser metadata, never a command or binding.
struct LabReceiptRecord: Codable, Equatable, Sendable {
    struct Receipt: Codable, Equatable, Sendable {
        let version: Int
        let requestId: String
        let code: String
        let verified: Bool
        let changed: Bool
        let dispatched: Bool
    }

    let schema: Int
    let contextId: String
    let requestId: String
    let operation: String
    let startedAt: Int64
    let completedAt: Int64
    let receipt: Receipt

    private static let denialCodes: Set<String> = [
        "INVALID_REQUEST", "TARGET_NOT_AUTHORIZED", "REPLAY_REFUSED", "SESSION_CAPACITY",
        "DOM_BUDGET", "FIELD_NOT_UNIQUE", "FIELD_NOT_EDITABLE", "STALE_VALUE",
        "TEXT_NOT_REPRESENTABLE", "SETTER_UNAVAILABLE", "VALUE_MISMATCH",
        "VERIFICATION_UNAVAILABLE", "TARGET_CHANGED"
    ]

    static func validUUID(_ value: String) -> Bool {
        value.utf8.count == 36 &&
        value.range(of: #"\A[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\z"#,
                    options: .regularExpression) != nil
    }

    fileprivate static func integer(_ value: Any?) -> Int64? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        let d = number.doubleValue
        guard d.isFinite, d >= 0, d <= 9_007_199_254_740_991, d.rounded(.towardZero) == d else { return nil }
        return Int64(d)
    }

    private static func boolean(_ value: Any?) -> Bool? {
        guard let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else { return nil }
        return number.boolValue
    }

    static func parse(_ input: Any?) -> Self? {
        guard let row = input as? [String: Any],
              Set(row.keys) == ["schema", "contextId", "requestId", "operation", "startedAt", "completedAt", "receipt"],
              integer(row["schema"]) == 1,
              let context = row["contextId"] as? String, validUUID(context),
              let id = row["requestId"] as? String, validUUID(id),
              let op = row["operation"] as? String, ["replaceText", "verifyText"].contains(op),
              let start = integer(row["startedAt"]), let end = integer(row["completedAt"]),
              let r = row["receipt"] as? [String: Any],
              Set(r.keys) == ["version", "requestId", "code", "verified", "changed", "dispatched"],
              integer(r["version"]) == 1, r["requestId"] as? String == id,
              let code = r["code"] as? String,
              let verified = boolean(r["verified"]), let changed = boolean(r["changed"]),
              let dispatched = boolean(r["dispatched"]) else { return nil }
        let write = op == "replaceText"
        let consistent: Bool
        switch code {
        case "VERIFIED_DOM_VALUE": consistent = verified && changed == write && dispatched == write
        case "UNCHANGED": consistent = write && verified && !changed && !dispatched
        case "OUTCOME_UNCERTAIN": consistent = !verified && !changed && (write || !dispatched)
        default: consistent = denialCodes.contains(code) && !verified && !changed && !dispatched
        }
        guard consistent else { return nil }
        return Self(schema: 1, contextId: context, requestId: id, operation: op,
                    startedAt: start, completedAt: end, receipt: Receipt(version: 1, requestId: id,
                    code: code, verified: verified, changed: changed, dispatched: dispatched))
    }

    func object() throws -> [String: Any] {
        let data = try JSONEncoder().encode(self)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw LabReceiptStore.Failure.invalid
        }
        return object
    }
}

/// One bounded atomic snapshot in the dedicated group. The read-only path
/// never creates a container, lock or snapshot. Test roots are injected only
/// by the owned native fixture, never by the shipped CLI.
struct LabReceiptStore {
    enum Failure: Error { case invalid, unavailable, contention, conflict }
    enum Publication: String { case stored = "MIRROR_STORED", alreadyStored = "MIRROR_ALREADY_STORED" }

    private struct Snapshot: Codable {
        let schema: Int
        let rows: [LabReceiptRecord]
    }

    static let snapshotName = "xyzlcu-receipt-mirror-v1.json"
    static let lockName = "xyzlcu-receipt-mirror-v1.lock"
    static let stagingName = "xyzlcu-receipt-mirror-v1.stage"
    static let capacity = 32
    static let byteLimit = 65_536

    let root: URL

    private func directoryFD() throws -> Int32 {
        let fd = Darwin.open(root.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw Failure.unavailable }
        return fd
    }

    private func regularPrivateFile(_ fd: Int32) throws -> Int64 {
        var info = stat()
        guard fstat(fd, &info) == 0,
              info.st_mode & S_IFMT == S_IFREG, info.st_uid == geteuid(),
              info.st_nlink == 1, info.st_mode & 0o077 == 0,
              info.st_size >= 0 else { throw Failure.invalid }
        return info.st_size
    }

    private func readRows(_ directory: Int32) throws -> [LabReceiptRecord] {
        let fd = openat(directory, Self.snapshotName, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        if fd < 0 && errno == ENOENT { return [] }
        guard fd >= 0 else { throw Failure.unavailable }
        defer { close(fd) }
        let size = try regularPrivateFile(fd)
        guard size <= Self.byteLimit else { throw Failure.invalid }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while true {
            let count = buffer.withUnsafeMutableBytes { ptr in
                Darwin.read(fd, ptr.baseAddress, ptr.count)
            }
            if count < 0 && errno == EINTR { continue }
            guard count >= 0 else { throw Failure.unavailable }
            if count == 0 { break }
            guard data.count + count <= Self.byteLimit else { throw Failure.invalid }
            data.append(contentsOf: buffer.prefix(count))
        }
        guard data.count == size,
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              Set(object.keys) == ["schema", "rows"], LabReceiptRecord.integer(object["schema"]) == 1,
              let raw = object["rows"] as? [Any], raw.count <= Self.capacity else { throw Failure.invalid }
        let rows = raw.compactMap(LabReceiptRecord.parse)
        guard rows.count == raw.count, Set(rows.map(\.requestId)).count == rows.count else {
            throw Failure.invalid
        }
        return rows
    }

    func lookup(_ id: String) throws -> LabReceiptRecord? {
        guard LabReceiptRecord.validUUID(id) else { throw Failure.invalid }
        let directory = try directoryFD()
        defer { close(directory) }
        return try readRows(directory).first { $0.requestId == id }
    }

    func publish(_ record: LabReceiptRecord) throws -> Publication {
        guard LabReceiptRecord.parse(try record.object()) == record else { throw Failure.invalid }
        let directory = try directoryFD()
        defer { close(directory) }
        let lock = openat(directory, Self.lockName, O_RDWR | O_CREAT | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC, 0o600)
        guard lock >= 0 else { throw Failure.unavailable }
        defer { close(lock) }
        _ = try regularPrivateFile(lock)
        let deadline = ProcessInfo.processInfo.systemUptime + 0.5
        while flock(lock, LOCK_EX | LOCK_NB) != 0 {
            guard errno == EWOULDBLOCK || errno == EINTR else { throw Failure.unavailable }
            guard ProcessInfo.processInfo.systemUptime < deadline else { throw Failure.contention }
            Thread.sleep(forTimeInterval: 0.01)
        }
        defer { flock(lock, LOCK_UN) }
        var rows = try readRows(directory)
        if let old = rows.first(where: { $0.requestId == record.requestId }) {
            guard old == record else { throw Failure.conflict }
            return .alreadyStored
        }
        if rows.count == Self.capacity { rows.removeFirst() }
        rows.append(record)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(Snapshot(schema: 1, rows: rows))
        guard data.count <= Self.byteLimit else { throw Failure.invalid }

        // Fixed staging name prevents unbounded leftovers. Only a private
        // regular file of our UID can be reused, under the writer lock.
        let stage = openat(directory, Self.stagingName, O_WRONLY | O_CREAT | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC, 0o600)
        guard stage >= 0 else { throw Failure.unavailable }
        defer { close(stage) }
        _ = try regularPrivateFile(stage)
        guard ftruncate(stage, 0) == 0 else { throw Failure.unavailable }
        try data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { throw Failure.invalid }
            var written = 0
            while written < raw.count {
                let count = Darwin.write(stage, base.advanced(by: written), raw.count - written)
                if count < 0 && errno == EINTR { continue }
                guard count > 0 else { throw Failure.unavailable }
                written += count
            }
        }
        guard fsync(stage) == 0,
              renameat(directory, Self.stagingName, directory, Self.snapshotName) == 0 else {
            throw Failure.unavailable
        }
        // Atomic visibility, not a guarantee of power-loss durability.
        return .stored
    }
}

/// Production access exists only for explicitly configured, signed bundles.
/// Never use a guessed container path, environment override or fallback.
enum LabReceiptMirror {
    static let configurationKey = "XYZLCUReceiptMirrorGroup"
    static let entitlement = "com.apple.security.application-groups"

    static func configuredGroup(bundle: Bundle) -> String? {
        guard ["com.xyztech.xyzlcu.weblab", "com.xyztech.xyzlcu.weblab.Extension"].contains(bundle.bundleIdentifier ?? ""),
              let group = bundle.object(forInfoDictionaryKey: configurationKey) as? String,
              group.range(of: #"\A[A-Z0-9]{10}\.com\.xyztech\.xyzlcu\.weblab\.receipts\z"#, options: .regularExpression) != nil,
              let task = SecTaskCreateFromSelf(nil),
              let groups = SecTaskCopyValueForEntitlement(task, entitlement as CFString, nil) as? [String],
              groups == [group] else { return nil }
        return group
    }

    private static func store(bundle: Bundle) throws -> LabReceiptStore? {
        guard let group = configuredGroup(bundle: bundle) else { return nil }
        guard let directory = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else {
            throw LabReceiptStore.Failure.unavailable
        }
        return LabReceiptStore(root: directory)
    }

    static func publication(_ input: Any?, bundle: Bundle, manifestVersion: String?) -> [String: Any] {
        guard let message = input as? [String: Any],
              Set(message.keys) == ["kind", "version", "manifestVersion", "record"],
              message["kind"] as? String == "lab-receipt-publish",
              LabReceiptRecord.integer(message["version"]) == 1,
              let manifestVersion, message["manifestVersion"] as? String == manifestVersion,
              let record = LabReceiptRecord.parse(message["record"]) else {
            return ["code": "INVALID_MIRROR_RECORD", "verified": false]
        }
        var code = "MIRROR_UNAVAILABLE"
        var stored = false
        do {
            if let store = try store(bundle: bundle) {
                code = try store.publish(record).rawValue
                stored = true
            } else {
                code = "MIRROR_DISABLED"
            }
        } catch LabReceiptStore.Failure.conflict {
            code = "MIRROR_CONFLICT"
        } catch {}
        return ["code": code, "version": 1, "requestId": record.requestId,
                "contextId": record.contextId, "stored": stored, "verified": false]
    }

    static func lookup(_ id: String, bundle: Bundle) -> (Bool, [String: Any]) {
        var result: [String: Any] = [
            "requestId": id, "source": "nativeReceiptMirror", "verified": false,
            "bindingVerified": false, "automaticRetry": false
        ]
        do {
            guard let store = try store(bundle: bundle) else {
                result["code"] = "RECEIPT_MIRROR_DISABLED"
                return (false, result)
            }
            guard let record = try store.lookup(id) else {
                result["code"] = "RECEIPT_NOT_FOUND"
                return (false, result)
            }
            result["code"] = "HISTORICAL_RECEIPT_FOUND"
            result["record"] = try record.object()
            return (true, result)
        } catch {
            result["code"] = "RECEIPT_MIRROR_UNAVAILABLE"
            return (false, result)
        }
    }
}
