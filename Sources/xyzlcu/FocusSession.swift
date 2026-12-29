import AppKit
import ApplicationServices
import CoreGraphics
import Darwin
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

// A direct CLI and a daemon may share a lock directory. Protect the check and
// the subsequent state update together, including legacy lock/unlock commands.
func acquireLockMutation() throws -> Int32 {
    let path = lockPath()
    let directory = URL(fileURLWithPath: path).deletingLastPathComponent()
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                           attributes: [.posixPermissions: 0o700])
    let fd = open(path + ".mutation", O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0o600)
    guard fd >= 0 else { try fail("Cannot open window lock for update", code: 6) }
    var info = stat()
    guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
          info.st_uid == getuid(), info.st_nlink == 1, info.st_mode & 0o077 == 0 else {
        close(fd)
        try fail("Invalid private session transaction lock.", code: 6)
    }
    guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
        let reason = errno
        close(fd)
        if reason == EWOULDBLOCK || reason == EAGAIN {
            throw XErr(msg: "Another command is updating the window lock. Retry after it completes.",
                       code: 6, policyCode: "SESSION_TRANSACTION_BUSY")
        }
        try fail("Cannot acquire the session transaction lock.", code: 6)
    }
    return fd
}

private func processBirth(_ pid: pid_t) -> String? {
    guard let (seconds, microseconds, uid) = try? NativeProcessIdentity.start(pid), uid == getuid() else { return nil }
    return "\(seconds).\(microseconds)"
}

func focusWindowInfo(_ lock: LockInfo) -> [String: Any]? {
    guard let birth = lock.processStart, birth == processBirth(lock.pid),
          let row = cgWindowInfo(lock.windowId),
          row[kCGWindowOwnerPID as String] as? Int == Int(lock.pid),
          row[kCGWindowLayer as String] as? Int == 0,
          row[kCGWindowIsOnscreen as String] as? Bool == true,
          !cgBounds(row).isEmpty else { return nil }
    return row
}

func focusWindowSample(_ lock: LockInfo) -> FocusRestoreGuard.WindowSample {
    let birthMatches = lock.processStart != nil && lock.processStart == processBirth(lock.pid)
    guard let row = cgWindowInfo(lock.windowId) else {
        return .init(exists: false, ownerMatches: false, processBirthMatches: birthMatches,
                     layerZero: false, onscreen: false, minimized: false, emptyBounds: true)
    }
    let ownerMatches = row[kCGWindowOwnerPID as String] as? Int == Int(lock.pid)
    let layerZero = row[kCGWindowLayer as String] as? Int == 0
    let onscreen = row[kCGWindowIsOnscreen as String] as? Bool == true
    let emptyBounds = cgBounds(row).isEmpty
    var minimized = !onscreen
    if let app = Optional(AXUIElementCreateApplication(lock.pid)),
       let window = axWindowFor(app, lock.windowId, frame: cgBounds(row), title: lock.title) {
        minimized = (attr(window, kAXMinimizedAttribute) as? Bool) ?? minimized
    }
    return .init(exists: true, ownerMatches: ownerMatches, processBirthMatches: birthMatches,
                 layerZero: layerZero, onscreen: onscreen, minimized: minimized, emptyBounds: emptyBounds)
}

func focusTargetAdmitted(_ lock: LockInfo, restoreRequested: Bool) -> Bool {
    FocusRestoreGuard.admitsAction(sample: focusWindowSample(lock), restoreRequested: restoreRequested)
}

func exactApplicationPID(_ name: String) throws -> pid_t {
    drainRunLoop()
    let matches = NSWorkspace.shared.runningApplications.filter {
        $0.bundleIdentifier?.caseInsensitiveCompare(name) == .orderedSame ||
        $0.localizedName?.caseInsensitiveCompare(name) == .orderedSame
    }
    guard matches.count == 1 else { try fail("Choose a running application by exact name or use --pid", code: 4) }
    return matches[0].processIdentifier
}

private struct FocusTarget {
    var app: String?
    var pid: pid_t?
    var windowID: CGWindowID?
    var border = true

    init(_ args: [String]) throws {
        var options = args.makeIterator()
        var seen = Set<String>()
        while let option = options.next() {
            guard seen.insert(option).inserted else { try fail("Duplicate focus option \(option)") }
            if option == "--no-border" { border = false; continue }
            guard let value = options.next(), !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !value.hasPrefix("-") else {
                try fail("Missing value for focus option \(option)")
            }
            switch option {
            case "--app": app = value
            case "--pid":
                guard let number = Int32(value), number > 0 else { try fail("Invalid process ID") }
                pid = number
            case "--window-id":
                guard let number = UInt32(value), number > 0 else { try fail("Invalid window ID") }
                windowID = number
            default: try fail("Unknown focus option \(option)")
            }
        }
        if app != nil && pid != nil { try fail("Choose --app or --pid") }
    }

    func resolve() throws -> LockInfo {
        let owner: pid_t
        if let name = app { owner = try exactApplicationPID(name) }
        else if let pid { owner = pid }
        else if let windowID, let row = cgWindowInfo(windowID), let pid = row[kCGWindowOwnerPID as String] as? Int32 { owner = pid }
        else if windowID == nil, let app = NSWorkspace.shared.frontmostApplication { owner = app.processIdentifier }
        else { try fail("Cannot resolve the current application or selected window", code: 4) }

        guard let birth = processBirth(owner), let application = NSRunningApplication(processIdentifier: owner) else {
            try fail("Cannot identify the target application process", code: 4)
        }
        // CG lists visible windows in front-to-back order. Pick the current
        // normal window in that app, even if another document is larger.
        let rows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        guard let row = rows.first(where: {
            $0[kCGWindowOwnerPID as String] as? Int == Int(owner) &&
            $0[kCGWindowLayer as String] as? Int == 0 &&
            !cgBounds($0).isEmpty &&
            (windowID == nil || $0[kCGWindowNumber as String] as? UInt32 == windowID)
        }), let id = row[kCGWindowNumber as String] as? UInt32, id > 0 else {
            try fail("The selected application has no matching visible window", code: 4)
        }
        if app == nil && pid == nil && windowID == nil && NSWorkspace.shared.frontmostApplication?.processIdentifier != owner {
            try fail("The foreground application changed during selection. Select it again.", code: 4)
        }
        let lock = LockInfo(pid: owner, app: application.localizedName ?? "\(owner)", bundleId: application.bundleIdentifier ?? "",
                            windowId: id, title: row[kCGWindowName as String] as? String ?? "",
                            at: Date().timeIntervalSince1970, focusSession: UUID().uuidString,
                            processStart: birth, borderRequested: border)
        guard focusWindowInfo(lock) != nil else { try fail("The target window changed during selection", code: 4) }
        return lock
    }
}

private func focusReport(_ lock: LockInfo) -> [String: Any] {
    let info = focusWindowInfo(lock)
    var report: [String: Any] = ["active": true, "available": info != nil, "session": lock.focusSession ?? "",
                                 "pid": Int(lock.pid), "windowId": Int(lock.windowId), "app": lock.app,
                                 "window": info?[kCGWindowName as String] as? String ?? lock.title,
                                 "borderRequested": lock.borderRequested, "borderRunning": false,
                                 "borderStatus": lock.borderRequested ? "unavailable" : "disabled"]
    if let name = namedAgentSession { report["agentSession"] = name; report["inputPolicy"] = "background-ax-only" }
    if let pid = lock.borderPID, let birth = lock.borderStart {
        let running = processBirth(pid) == birth
        report["borderPID"] = Int(pid)
        report["borderRunning"] = running
        report["borderStatus"] = running ? "running" : "stopped"
    }
    return report
}

// Chromium creates parts of its web accessibility tree on demand. Notify only
// the selected browser after macOS has already granted Accessibility. Never
// turn it off on stop: another assistive client may also use this app's tree.
private func enableWebAccessibility(_ target: LockInfo) -> String? {
    guard let app = NSRunningApplication(processIdentifier: target.pid) else { return nil }
    let attribute: String
    switch app.bundleIdentifier {
    case "com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.dev", "com.google.Chrome.canary", "org.chromium.Chromium":
        attribute = "AXEnhancedUserInterface"
    default:
        guard let bundle = app.bundleURL,
              FileManager.default.fileExists(atPath: bundle.appendingPathComponent("Contents/Frameworks/Electron Framework.framework").path) else { return nil }
        attribute = "AXManualAccessibility"
    }
    guard axTrusted(), focusWindowInfo(target) != nil else { return nil }
    let root = AXUIElementCreateApplication(target.pid)
    AXUIElementSetMessagingTimeout(root, 1)
    if (attr(root, attribute) as? Bool) == true { return "already-enabled" }
    do {
        let status = try deadlineAXSet(root, attribute as CFString, kCFBooleanTrue)
        if status == .success { return "enabled" }
        if status == .attributeUnsupported || status == .notImplemented { return "unavailable" }
        return "outcome-uncertain"
    } catch { return "deadline-expired-binding-retained" }
}

private func startFocusBorder(session: String) throws -> (Process, String) {
    let child = Process()
    child.executableURL = URL(fileURLWithPath: selfExecutablePath())
    child.arguments = ["__focus-border", session]
    child.standardInput = FileHandle.nullDevice
    child.standardError = FileHandle.nullDevice
    let signal = Pipe()
    child.standardOutput = signal
    try child.run()
    // Foundation closes the parent's copy of the pipe writer after launch.
    var fd = pollfd(fd: signal.fileHandleForReading.fileDescriptor, events: Int16(POLLIN), revents: 0)
    var byte: UInt8 = 0
    guard poll(&fd, 1, 3000) > 0, Darwin.read(fd.fd, &byte, 1) == 1, byte == 1,
          let birth = processBirth(child.processIdentifier) else {
        if child.isRunning { child.terminate() }
        try fail("The focus border could not start in this graphical session", code: 4)
    }
    return (child, birth)
}

private func attachFocusBorder(to target: LockInfo) throws -> LockInfo {
    guard let session = target.focusSession, target.borderRequested else { return target }
    let child: Process, birth: String
    do {
        (child, birth) = try startFocusBorder(session: session)
    } catch {
        // The window binding is already on disk and works without a display helper.
        return target
    }
    var updated = target
    updated.borderPID = child.processIdentifier
    updated.borderStart = birth
    do {
        try writeLock(updated)
    } catch {
        if child.isRunning { child.terminate() }
        throw error
    }
    return updated
}

func runFocusBorderHelper(session: String) -> Int32 {
    guard let target = readLock(), target.focusSession == session, target.borderRequested,
          focusWindowInfo(target) != nil else { return 4 }
    return runFocusBorder(pid: target.pid, windowID: target.windowId, sessionIsCurrent: {
        readLock()?.focusSession == session && processBirth(target.pid) == target.processStart
    }, ready: {
        var byte: UInt8 = 1
        _ = Darwin.write(STDOUT_FILENO, &byte, 1)
        close(STDOUT_FILENO)
    })
}

func executeFocus(_ args: [String]) throws {
    let lock = readLock()
    let focusFailure = focusFailed()
    switch args.first {
    case "status" where args.count == 1:
        if let lock, lock.focusSession != nil { out(focusReport(lock)) }
        else if focusFailure { out(["active": false, "state": "focus-failed", "hint": "Retry focus start or run focus stop."]) }
        else { out(["active": false]) }
    case "stop" where args.count == 1:
        let active = lock?.focusSession != nil
        if active || focusFailure { try writeLock(nil) }
        resetCompactRefs(pid: 0)
        lastObservationBaseline = nil
        var result: [String: Any] = ["active": false, "stopped": active || focusFailure]
        if active, let lock { result["reservationCleanup"] = cleanupReleasedReservation(lock) }
        out(result)
    case "start", "switch":
        let switching = args.first == "switch"
        var selection = try FocusTarget(Array(args.dropFirst()))
        if switching {
            guard args.count == 3, args[1] == "--window-id", selection.windowID != nil else {
                try fail("Usage: focus switch --window-id ID")
            }
            guard let lock, lock.focusSession != nil else { try fail("Start a focus session before switching windows.", code: 6) }
            if selection.windowID == lock.windowId, focusWindowInfo(lock) != nil {
                let appFD = try acquireAppTransaction(lock.pid)
                defer { close(appFD) }
                try reserveFocusedWindow(lock)
                out(focusReport(lock))
                return
            }
            selection.border = lock.borderRequested
        } else {
            if !focusFailure { try guardLockFailure() }
            guard focusFailure || !FileManager.default.fileExists(atPath: lockPath()) else {
                try fail("A window lock already exists. Use focus status or lock --status before changing targets.", code: 6)
            }
        }
        let target: LockInfo
        do { target = try selection.resolve() }
        catch {
            if !switching { try writeLockFailure(fromFocus: true) }
            throw error
        }
        let appFD = try acquireAppTransaction(target.pid)
        defer { close(appFD) }
        try reserveFocusedWindow(target)
        try writeLock(target)
        let cleanup = switching ? lock.map {
            cleanupReleasedReservation($0, appGateAlreadyHeld: $0.pid == target.pid)
        } : nil
        resetCompactRefs(pid: 0)
        lastObservationBaseline = nil
        if #available(macOS 14.0, *) { for stream in liveStreams.values { (stream as? LiveStream)?.stop() } }
        liveStreams.removeAll()
        prewarmKeys.removeAll()
        let started = try attachFocusBorder(to: target)
        var report = focusReport(started)
        if let cleanup { report["previousReservationCleanup"] = cleanup }
        report["webAccessibility"] = enableWebAccessibility(started)
        out(report)
    default: try fail("Usage: focus start [--app App | --pid PID] [--window-id ID] [--no-border] | focus switch --window-id ID | focus status | focus stop")
    }
}
