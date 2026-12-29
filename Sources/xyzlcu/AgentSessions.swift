import AppKit
import ApplicationServices
import Darwin
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// Names isolate cooperative agents under the same macOS account. They are not
/// operating-system security principals, and do not isolate uncooperative tools.
let namedAgentSession = ProcessInfo.processInfo.environment["XYZLCU_SESSION"]

private func privateDirectory(_ path: String) throws {
    if mkdir(path, 0o700) != 0, errno != EEXIST {
        try fail("Cannot create private agent session directory.", code: 6)
    }
    var info = stat()
    guard lstat(path, &info) == 0, (info.st_mode & S_IFMT) == S_IFDIR,
          info.st_uid == getuid(), info.st_mode & 0o077 == 0 else {
        try fail("Agent session directory must be private, owned and not a symlink.", code: 6)
    }
}

func agentSessionSocketPath(_ name: String) -> String {
    NSHomeDirectory() + "/.xyzlcu/sessions/" + name + "/sock"
}

func validateAgentEnvironment() throws {
    guard let name = namedAgentSession else { return }
    guard AgentSessionPolicy.validName(name),
          ProcessInfo.processInfo.environment["XYZLCU_SOCKET"] == nil else {
        try fail("XYZLCU_SESSION must be 1–24 lowercase ASCII letters/digits/hyphen/underscore (start with letter/digit); do not combine with XYZLCU_SOCKET.", code: 4)
    }
    let root = NSHomeDirectory() + "/.xyzlcu"
    try privateDirectory(root)
    try privateDirectory(root + "/sessions")
    try privateDirectory(root + "/sessions/" + name)
}

/// All current-version focused writers, including the default session, share
/// this per-process gate. App-level focus/menu state can be shared even across
/// two document windows, so serialize same-PID mutations conservatively.
func appTransactionPath(_ pid: pid_t) throws -> String {
    let root = NSHomeDirectory() + "/.xyzlcu"
    try privateDirectory(root)
    try privateDirectory(root + "/transactions")
    return root + "/transactions/pid-" + String(pid) + ".lock"
}

func acquireAppTransaction(_ pid: pid_t) throws -> Int32 {
    guard pid > 0 else { try fail("Invalid app transaction PID.", code: 4) }
    let path = try appTransactionPath(pid)
    let fd = open(path, O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0o600)
    guard fd >= 0 else { try fail("Cannot open application transaction lock.", code: 6) }
    var info = stat()
    guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
          info.st_uid == getuid(), info.st_nlink == 1, info.st_mode & 0o077 == 0 else {
        close(fd); try fail("Invalid application transaction lock.", code: 6)
    }
    guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
        let reason = errno
        close(fd)
        if reason == EWOULDBLOCK || reason == EAGAIN {
            throw XErr(msg: "Another XYZLCU session is mutating this application. No action sent.",
                       code: 6, policyCode: "APP_TRANSACTION_BUSY")
        }
        try fail("Cannot acquire the application transaction lock.", code: 6)
    }
    return fd
}

var activeFocusMutationFD: Int32?
var activeAppMutationFD: Int32?
var namedMutationPID: pid_t?

func verifyNamedMutationForeground() throws {
    if let pid = namedMutationPID, !AgentSessionPolicy.permitsBackgroundMutation(targetPID: pid, frontPID: frontPid()) {
        throw XErr(msg: "The target application is frontmost or the foreground identity is unknown; the background-only agent yielded.",
                   code: 6, policyCode: "AGENT_TARGET_FOREGROUND")
    }
}

/// This entry guard applies to direct CLI and MCP. A missing/failed binding
/// never turns a named session into an unlocked/global input route.
func enforceNamedSession(_ argv: [String], focus: LockInfo?) throws {
    guard namedAgentSession != nil else { return }
    guard let verb = commandVerb(argv) else { return }
    let options = argv.prefix { $0 != "--" }
    if verb == "__ax-press" {
        guard ProcessInfo.processInfo.environment["XYZLCU_AX_PRESS_WORKER"] == "1",
              focus != nil else { try refuseFocusScope("Private worker requires an active named session.") }
        return // Worker also verifies inherited transaction descriptors before AXPress.
    }
    guard AgentSessionPolicy.permitsCommand(verb),
          Set(options).isDisjoint(with: AgentSessionPolicy.forbiddenFlags) else {
        try refuseFocusScope("Named agents only support background AX operations; no HID, PID typing, app activation, or shared clipboard.")
    }
    if verb == "focus" {
        if argv.dropFirst().first == "start" {
            guard options.contains("--window-id") else {
                try refuseFocusScope("Named agents must explicitly select a document window ID.")
            }
        }
        return
    }
    if AgentSessionPolicy.discovery.contains(verb) { return }
    guard focus != nil else { try refuseFocusScope("Start a named focus session before inspecting or modifying a window.") }
    if let i = options.firstIndex(of: "--via") {
        let next = options.index(after: i)
        guard next < options.endIndex,
              ["auto", "ax"].contains(options[next]) ||
                (["set-text", "settext"].contains(verb) && options[next] == "ax-selection") else {
            try refuseFocusScope("Named agent route must be AX-only.")
        }
    }
}

/// A direct, verified write to the named field. No AX focus change, PID events,
/// app activation or shared clipboard. Never retry with a different input path.
func namedAXWrite(_ element: AXUIElement, text: String, replaceAll: Bool,
                  target: BGTarget, session: LockInfo, recheckBeforeSet: (() throws -> Void)? = nil,
                  recordSetStatus: ((AXError) -> Void)? = nil) throws -> [String: Any] {
    func checkedValue(afterDispatch: Bool) throws -> String {
        try verifyFocusTarget(session)
        guard sameWindow(element, target),
              (attr(element, kAXEnabledAttribute) as? NSNumber)?.boolValue == true,
              let value = axStringValue(element),
              sameWindow(element, target) else {
            try refuseFocusScope(afterDispatch
                ? "Named field identity, enabled state or value unavailable after dispatch; outcome uncertain."
                : "Named field identity, enabled state or value unavailable before dispatch.")
        }
        try verifyFocusTarget(session)
        return value
    }
    let original = try checkedValue(afterDispatch: false)
    guard axSettable(element, kAXValueAttribute) else {
        try refuseFocusScope("The named field does not expose a writable AXValue.")
    }
    let range = replaceAll ? nil : axSelectionRange(element)
    let expected: String
    if replaceAll { expected = text }
    else {
        guard let range, let inserted = insertedTextValue(original, text, location: range.location, length: range.length) else {
            try refuseFocusScope("Insertion requires an exact readable UTF-16 selection.")
        }
        expected = inserted
    }
    guard AXTextReadback.exact(try checkedValue(afterDispatch: false), original),
          axSettable(element, kAXValueAttribute) else {
        try refuseFocusScope("Named text field changed before the write.")
    }
    if let range {
        guard axSettable(element, kAXSelectedTextRangeAttribute),
              axSelectionRange(element).map({ $0.location == range.location && $0.length == range.length }) == true else {
            try refuseFocusScope("Text selection changed or is not writable before insertion.")
        }
    }
    try recheckBeforeSet?()
    if replaceAll, AXTextReadback.exact(original, expected) {
        return ["method": "ax-value", "route": "ax-direct-value", "verified": true,
                "changed": false, "length": expected.count]
    }
    try verifyFocusTarget(session)
    guard sameWindow(element, target) else {
        try refuseFocusScope("Named field changed immediately before dispatch.")
    }
    let status = try deadlineAXSet(element, kAXValueAttribute as CFString, expected as CFString)
    recordSetStatus?(status)
    guard status == .success else { try fail("AXValue write returned \(status.rawValue); inspect before retrying.", code: 5) }
    var readback = AXTextReadback(expected: expected)
    for _ in 0..<20 {
        switch readback.observe(try checkedValue(afterDispatch: true)) {
        case .pending:
            sleepMs(25)
        case .unstable, .unavailable:
            try fail("Named AX write readback became unstable or unavailable; outcome uncertain; no fallback sent.", code: 5)
        case .verified:
            if let range {
                var caret = CFRange(location: range.location + text.utf16.count, length: 0)
                guard AXTextReadback.exact(try checkedValue(afterDispatch: true), expected),
                      axSettable(element, kAXSelectedTextRangeAttribute),
                      let value = AXValueCreate(.cfRange, &caret) else {
                    try fail("Text written, but insertion caret cannot be proven before dispatch; inspect before retrying.", code: 5)
                }
                try verifyFocusTarget(session)
                guard sameWindow(element, target),
                      try deadlineAXSet(element, kAXSelectedTextRangeAttribute as CFString, value) == .success,
                      AXTextReadback.exact(try checkedValue(afterDispatch: true), expected),
                      axSelectionRange(element).map({ $0.location == caret.location && $0.length == 0 }) == true else {
                    try fail("Text written, but insertion caret is unverified; inspect before retrying.", code: 5)
                }
                try verifyFocusTarget(session)
            }
            return ["method": "ax-value", "route": "ax-direct-value", "verified": true,
                    "changed": !AXTextReadback.exact(original, expected), "length": expected.count]
        }
    }
    try fail("Named AX write was dispatched, but stable exact value readback did not match; no fallback sent.", code: 5)
}

/// Inherited open-file descriptions keep both transaction flocks held through
/// an asynchronous native-menu AXPress, even if the originating command ends.
/// The child cannot authorize itself merely by choosing a different PID/window.
private let inheritedFocusFD: Int32 = 198
private let inheritedAppFD: Int32 = 199

func launchScopedPressWorker(executable: String, argv: [String], environment: [String: String], messageTimeoutMs: Int? = nil) throws {
    guard let focus = activeFocusMutationFD, let app = activeAppMutationFD else {
        try refuseFocusScope("Asynchronous AX press requires active focused transaction locks.")
    }
    // Duplicate to distinct descriptors outside the destination pair.
    let f = fcntl(focus, F_DUPFD_CLOEXEC, 200)
    guard f >= 0 else { try fail("Cannot duplicate focus transaction descriptor.", code: 6) }
    defer { close(f) }
    let a = fcntl(app, F_DUPFD_CLOEXEC, 200)
    guard a >= 0 else { try fail("Cannot duplicate app transaction descriptor.", code: 6) }
    defer { close(a) }
    var actions: posix_spawn_file_actions_t? = nil
    guard posix_spawn_file_actions_init(&actions) == 0 else { try fail("Cannot initialize AX worker actions.", code: 6) }
    defer { posix_spawn_file_actions_destroy(&actions) }
    var attributes: posix_spawnattr_t? = nil
    guard posix_spawnattr_init(&attributes) == 0 else { try fail("Cannot initialize AX worker attributes.", code: 6) }
    defer { posix_spawnattr_destroy(&attributes) }
    guard posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_CLOEXEC_DEFAULT)) == 0,
          posix_spawn_file_actions_adddup2(&actions, f, inheritedFocusFD) == 0,
          posix_spawn_file_actions_adddup2(&actions, a, inheritedAppFD) == 0,
          posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0) == 0,
          posix_spawn_file_actions_addopen(&actions, 1, "/dev/null", O_WRONLY, 0) == 0,
          posix_spawn_file_actions_adddup2(&actions, 1, 2) == 0 else {
        try fail("Cannot configure inherited AX worker descriptors.", code: 6)
    }
    guard let session = commandFocusLock else { try refuseFocusScope("Missing focused worker session.") }
    var receipt = try AXWorkerReceipt.prepare(session: session, messageTimeoutMs: messageTimeoutMs)
    var workerEnvironment = environment
    workerEnvironment["XYZLCU_AX_WORKER_ID"] = receipt.id.uuidString
    let arguments = ([executable] + argv).map { strdup($0) } + [nil]
    let env = workerEnvironment.map { strdup("\($0.key)=\($0.value)") } + [nil]
    defer { for p in arguments { free(p) }; for p in env { free(p) } }
    var pid: pid_t = 0
    do { try checkCommandDeadline() }
    catch {
        try receipt.transition(to: .launchFailed)
        throw error
    }
    let rc = posix_spawn(&pid, executable, &actions, &attributes, arguments, env)
    guard rc == 0, pid > 0 else {
        try receipt.transition(to: .launchFailed, status: rc)
        try fail("Cannot launch scoped AX worker: \(rc).", code: 6)
    }
    latestDispatchedAXTask = receipt.id
    // Reap only the process we spawned, without waiting in the menu caller.
    let childPID = pid
    DispatchQueue.global(qos: .utility).async {
        var status: Int32 = 0
        while waitpid(childPID, &status, 0) == -1 && errno == EINTR {}
    }
}

func verifyInheritedPressLocks(_ session: LockInfo) throws {
    func matching(_ fd: Int32, _ path: String) -> Bool {
        var actual = stat(), expected = stat()
        return fstat(fd, &actual) == 0 && lstat(path, &expected) == 0 &&
            (actual.st_mode & S_IFMT) == S_IFREG && (expected.st_mode & S_IFMT) == S_IFREG &&
            actual.st_uid == getuid() && actual.st_ino == expected.st_ino && actual.st_dev == expected.st_dev &&
            flock(fd, LOCK_EX | LOCK_NB) == 0
    }
    guard matching(inheritedFocusFD, lockPath() + ".mutation"),
          matching(inheritedAppFD, try appTransactionPath(session.pid)) else {
        try refuseFocusScope("AX worker lost its inherited transaction locks.")
    }
    try verifyFocusTarget(session)
}

/// Same-account scheduler admission lease. Child duplicates keep the flock
/// alive after supervisor deadline/exit; never call LOCK_UN on this inode.
func acquireSchedulerLease() throws -> Int32 {
    let root = NSHomeDirectory() + "/.xyzlcu"
    try privateDirectory(root)
    let fd = open(root + "/scheduler.lock", O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0o600)
    guard fd >= 0 else { try fail("Cannot open scheduler lease.", code: 6) }
    var info = stat()
    guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
          info.st_uid == getuid(), info.st_nlink == 1, info.st_mode & 0o077 == 0,
          flock(fd, LOCK_EX | LOCK_NB) == 0 else {
        close(fd)
        throw XErr(msg: "Another scheduler batch or its workers retain the lease; no task sent.",
                   code: 6, policyCode: "SCHEDULER_BUSY")
    }
    return fd
}

func schedulerBinding(_ name: String) throws -> LockInfo? {
    guard AgentSessionPolicy.validName(name) else { return nil }
    let root = NSHomeDirectory() + "/.xyzlcu"
    let directory = root + "/sessions/" + name
    // These are existing same-user records, not a security boundary against
    // a hostile same-account process. Refuse missing or nonprivate records.
    for path in [root, root + "/sessions", directory] {
        var info = stat()
        guard lstat(path, &info) == 0, (info.st_mode & S_IFMT) == S_IFDIR,
              info.st_uid == getuid(), info.st_mode & 0o077 == 0 else { return nil }
    }
    let path = directory + "/lock.json"
    var info = stat()
    guard lstat(path, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
          info.st_uid == getuid(), info.st_nlink == 1, info.st_mode & 0o077 == 0,
          info.st_size > 0, info.st_size <= 65536,
          let lock = readLock(at: path), lock.focusSession != nil, !lock.unsafe else { return nil }
    return lock
}
