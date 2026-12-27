import AppKit
import Darwin
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// A cooperative reservation for one original document window. The session's
/// lock.json remains the source of truth; a reservation left by a stopped
/// session never authorizes an action. All checks/writes run under the existing
/// per-PID transaction flock, and the caller holds its own session flock.
private struct WindowReservation: Codable, Equatable {
    let pid: Int32
    let windowID: UInt32
    let processStart: String
    let session: String
    let bindingPath: String

    var identityValid: Bool {
        pid > 0 && windowID > 0 && !processStart.isEmpty &&
            UUID(uuidString: session) != nil &&
            bindingPath.hasPrefix("/") &&
            (bindingPath as NSString).lastPathComponent == "lock.json"
    }

    func sameWindow(as other: Self) -> Bool {
        pid == other.pid && windowID == other.windowID && processStart == other.processStart
    }

    func sameOwner(as other: Self) -> Bool {
        session == other.session && bindingPath == other.bindingPath
    }
}

private func reservationError(_ message: String) throws -> Never {
    throw XErr(msg: message, code: 6, policyCode: "WINDOW_RESERVATION_UNAVAILABLE")
}

private func ownerConflict() throws -> Never {
    throw XErr(msg: "This document window already belongs to another focus session. No action sent. Ask its owner to stop or switch first.",
               code: 6, policyCode: "WINDOW_ALREADY_RESERVED")
}

private func canonicalBindingPath(_ path: String) -> String {
    // Normalize directory aliases (/var, /private/var), but never follow a
    // symlink at the actual lock file.
    let parent = URL(fileURLWithPath: path).deletingLastPathComponent()
        .standardizedFileURL.resolvingSymlinksInPath()
    return parent.appendingPathComponent("lock.json").path
}

private func privateRecord(_ path: String) throws -> Data? {
    let fd = open(path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
    if fd < 0 {
        if errno == ENOENT { return nil }
        try reservationError("Cannot open a window reservation record.")
    }
    defer { close(fd) }
    var info = stat()
    guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
          info.st_uid == getuid(), info.st_nlink == 1, info.st_mode & 0o077 == 0,
          info.st_size > 0, info.st_size <= 65536 else {
        try reservationError("Invalid window reservation record; no ownership inferred.")
    }
    let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: false)
    guard let data = try handle.read(upToCount: 65537),
          !data.isEmpty, data.count <= 65536, data.count == Int(info.st_size) else {
        try reservationError("Cannot read a complete bounded window reservation record.")
    }
    return data
}

/// The on-disk focus record is the authority. Legacy non-focus locks and
/// explicit failure tombstones do not reserve a named document window.
/// Never infer that a malformed focus record has been released.
private func binding(at path: String) throws -> WindowReservation? {
    guard let data = try privateRecord(path) else { return nil }
    guard let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
        try reservationError("Malformed focus binding; cannot establish ownership.")
    }
    if j["state"] as? String == "lock-failed" { return nil }
    if j["focusSession"] == nil { return nil }
    guard let pid = j["pid"] as? Int32,
          let wid = j["windowId"] as? UInt32,
          let birth = j["processStart"] as? String,
          let session = j["focusSession"] as? String,
          j["unsafe"] as? Bool == false,
          j["borderRequested"] is Bool else {
        try reservationError("Incomplete focus binding; cannot establish ownership.")
    }
    let result = WindowReservation(pid: pid, windowID: wid, processStart: birth,
                                   session: session, bindingPath: canonicalBindingPath(path))
    guard result.identityValid else { try reservationError("Invalid focus binding identity.") }
    return result
}

/// Discover pre-reservation canonical and named sessions for an upgrade
/// without touching their bindings. Arbitrary pre-upgrade socket roots
/// cannot be enumerated, but newly created custom-root bindings reserve too.
private func knownBindings() throws -> [String] {
    let root = NSHomeDirectory() + "/.xyzlcu"
    let sessions = root + "/sessions"
    var paths = [canonicalBindingPath(root + "/lock.json")]
    var info = stat()
    if lstat(sessions, &info) != 0 {
        if errno == ENOENT { return paths }
        try reservationError("Cannot inspect named session directory.")
    }
    guard (info.st_mode & S_IFMT) == S_IFDIR, info.st_uid == getuid(),
          info.st_mode & 0o077 == 0 else {
        try reservationError("Named session directory is not private.")
    }
    let entries = try FileManager.default.contentsOfDirectory(atPath: sessions)
    guard entries.count <= 4096 else { try reservationError("Session directory exceeds the bounded ownership scan.") }
    for name in entries.sorted() {
        // Existing session names are validated at process entry. Ignore
        // unrelated directory entries, not malformed valid-name bindings.
        guard AgentSessionPolicy.validName(name) else { continue }
        let directory = sessions + "/" + name
        var item = stat()
        if lstat(directory, &item) != 0 {
            if errno == ENOENT { continue } // Concurrent session cleanup.
            try reservationError("Cannot inspect a named session directory.")
        }
        guard (item.st_mode & S_IFMT) == S_IFDIR, item.st_uid == getuid(),
              item.st_mode & 0o077 == 0 else {
            try reservationError("Cannot prove a named session directory.")
        }
        paths.append(canonicalBindingPath(directory + "/lock.json"))
    }
    return paths
}

/// A matching live binding may only be reused by its own session. An old
/// reservation without a matching binding is stale; it may be replaced under
/// the application gate. A changed process birth is a different identity.
func reserveFocusedWindow(_ target: LockInfo) throws {
    guard let session = target.focusSession, let birth = target.processStart,
          focusTargetAdmitted(target, restoreRequested: unminimizeRestoreFlag) else {
        try reservationError("The document window identity is no longer available.")
    }
    let desired = WindowReservation(pid: target.pid, windowID: target.windowId,
                                    processStart: birth, session: session,
                                    bindingPath: canonicalBindingPath(lockPath()))
    guard desired.identityValid else { try reservationError("Invalid target reservation identity.") }
    let recordPath = try reservationPath(target)

    if let data = try privateRecord(recordPath) {
        guard let prior = try? JSONDecoder().decode(WindowReservation.self, from: data),
              prior.identityValid, prior.pid == desired.pid, prior.windowID == desired.windowID else {
            try reservationError("Corrupt window reservation; refusing ambiguous ownership.")
        }
        if prior.sameWindow(as: desired), let owner = try binding(at: prior.bindingPath),
           owner == prior {
            guard owner.sameOwner(as: desired) else { try ownerConflict() }
            return
        }
    }

    for path in try knownBindings() where path != desired.bindingPath {
        if let owner = try binding(at: path), owner.sameWindow(as: desired),
           !owner.sameOwner(as: desired) {
            try ownerConflict()
        }
    }

    // Atomic record publication precedes the binding update. If a process
    // exits before writeLock(), the unmatched record is stale and recoverable.
    let data = try JSONEncoder().encode(desired)
    try publishPrivateRecord(data, to: recordPath)
}


private func reservationPath(_ target: LockInfo) throws -> String {
    let directory = (try appTransactionPath(target.pid) as NSString).deletingLastPathComponent
    return directory + "/window-" + String(target.pid) + "-" + String(target.windowId) + ".json"
}

/// Binding release is authoritative. Record cleanup is secondary and never
/// deletes another owner's record. If the old app gate is busy, the unmatched
/// record is harmless and reclaimable by the next successful claimant.
func cleanupReleasedReservation(_ old: LockInfo, appGateAlreadyHeld: Bool = false) -> String {
    guard let session = old.focusSession, let birth = old.processStart else { return "notApplicable" }
    do {
        let fd = try appGateAlreadyHeld ? nil : acquireAppTransaction(old.pid)
        defer { if let fd { close(fd) } }
        let path = try reservationPath(old)
        guard let data = try privateRecord(path) else { return "absent" }
        guard let record = try? JSONDecoder().decode(WindowReservation.self, from: data),
              record.identityValid else { return "deferredInvalidRecord" }
        let expected = WindowReservation(pid: old.pid, windowID: old.windowId,
            processStart: birth, session: session, bindingPath: canonicalBindingPath(lockPath()))
        guard record == expected else { return "notOwned" }
        if let live = try binding(at: record.bindingPath), live == record {
            return "retainedLiveBinding"
        }
        try FileManager.default.removeItem(atPath: path)
        return "removed"
    } catch {
        // Release already succeeded; report cleanup separately. Never turn
        // a successful release into a misleading command failure.
        return "deferredRecoverable"
    }
}

/// A direct label click must not adopt another session's document. The caller
/// holds both its session gate and the application's transaction gate.
func guardUnreservedGroundingWindow(_ target: BGTarget, birth: String) throws {
    let lock = LockInfo(pid: target.pid, app: target.appName, bundleId: target.app?.bundleIdentifier ?? "",
                        windowId: target.windowId, title: target.title, at: 0)
    if let data = try privateRecord(reservationPath(lock)) {
        guard let record = try? JSONDecoder().decode(WindowReservation.self, from: data),
              record.identityValid, record.pid == target.pid, record.windowID == target.windowId else {
            try reservationError("Cannot establish the window reservation.")
        }
        if record.processStart == birth, try binding(at: record.bindingPath) == record { try ownerConflict() }
    }
    for path in try knownBindings() {
        if let owner = try binding(at: path), owner.pid == target.pid,
           owner.windowID == target.windowId, owner.processStart == birth { try ownerConflict() }
    }
}
