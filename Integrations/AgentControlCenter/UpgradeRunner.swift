import Darwin
import Foundation

/// Runs on the monitor's utility queue after a user-requested upgrade.
/// Retain the output descriptor across spawn and wait. The app can quit
/// during replacement, so the detached child must own its own output too.
enum AgentUpgradeRunner {
    private static let logName = "last-upgrade.json"

    static func run(cli: String, directory: String) -> UpgradeFailure? {
        guard cli.hasPrefix("/"), !cli.utf8.contains(0),
              directory.hasPrefix("/"), !directory.utf8.contains(0) else { return .launch }
        if mkdir(directory, 0o700) != 0 && errno != EEXIST { return .output }
        let dir = open(directory, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW)
        guard dir >= 0 else { return .output }
        defer { close(dir) }
        var dirInfo = stat()
        guard fstat(dir, &dirInfo) == 0, dirInfo.st_uid == geteuid(), dirInfo.st_mode & 0o022 == 0 else {
            return .output
        }
        // Keep concurrent cooperating monitors from rotating an active log.
        guard flock(dir, LOCK_EX | LOCK_NB) == 0 else { return errno == EWOULDBLOCK ? .active : .output }
        let previous = openat(dir, logName, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
        guard previous >= 0 || errno == ENOENT else { return .output }
        defer { if previous >= 0 { close(previous) } }
        var old = stat()
        if previous >= 0 {
            guard fstat(previous, &old) == 0, old.st_mode & S_IFMT == S_IFREG, old.st_uid == geteuid(),
                  old.st_nlink == 1 else { return .output }
            guard flock(previous, LOCK_EX | LOCK_NB) == 0 else { return errno == EWOULDBLOCK ? .active : .output }
        }

        let staged = ".upgrade-\(UUID().uuidString)"
        let fd = openat(dir, staged, O_RDWR | O_CREAT | O_EXCL | O_NOFOLLOW | O_APPEND | O_CLOEXEC, 0o600)
        guard fd >= 0 else { return .output }
        var published = false
        defer {
            if !published && stillOwns(dir: dir, name: staged, fd: fd) { unlinkat(dir, staged, 0) }
            close(fd)
        }
        guard fd > STDERR_FILENO, flock(fd, LOCK_EX | LOCK_NB) == 0 else { return .output }
        guard let pid = spawn(cli: cli, output: fd) else { return .launch }
        // A failed spawn leaves the previous log intact. A failed publication
        // after spawn cannot authorize launching a second installer.
        if sameDestination(dir: dir, previous: previous),
           stillOwns(dir: dir, name: staged, fd: fd),
           renameat(dir, staged, dir, logName) == 0 { published = true }
        var status: Int32 = 0
        var waited: pid_t
        repeat { waited = waitpid(pid, &status, 0) } while waited < 0 && errno == EINTR
        guard waited == pid, status & 0x7f == 0 else { return .uncertain }
        let exitCode = (status >> 8) & 0xff
        guard exitCode != 0 else { return published ? nil : .uncertain }
        return UpgradeDiagnostics.read(fd, exitCode: exitCode)
    }

    private static func stillOwns(dir: Int32, name: String, fd: Int32) -> Bool {
        var file = stat(), entry = stat()
        return fstat(fd, &file) == 0 && fstatat(dir, name, &entry, AT_SYMLINK_NOFOLLOW) == 0
            && file.st_dev == entry.st_dev && file.st_ino == entry.st_ino
            && file.st_nlink == 1 && file.st_mode & S_IFMT == S_IFREG && file.st_uid == geteuid()
    }

    private static func sameDestination(dir: Int32, previous: Int32) -> Bool {
        if previous >= 0 { return stillOwns(dir: dir, name: logName, fd: previous) }
        var entry = stat()
        return fstatat(dir, logName, &entry, AT_SYMLINK_NOFOLLOW) < 0 && errno == ENOENT
    }

    private static func spawn(cli: String, output: Int32) -> pid_t? {
        var attr: posix_spawnattr_t?
        guard posix_spawnattr_init(&attr) == 0 else { return nil }
        defer { posix_spawnattr_destroy(&attr) }
        // Keep the installer's original new-session contract across app quit.
        guard posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETSID)) == 0 else { return nil }
        var actions: posix_spawn_file_actions_t?
        guard posix_spawn_file_actions_init(&actions) == 0 else { return nil }
        defer { posix_spawn_file_actions_destroy(&actions) }
        guard posix_spawn_file_actions_adddup2(&actions, output, STDOUT_FILENO) == 0,
              posix_spawn_file_actions_adddup2(&actions, output, STDERR_FILENO) == 0 else { return nil }
        var argv = [cli, "upgrade", "--yes", "--json"].map { strdup($0) }
        defer { for pointer in argv { free(pointer) } }
        guard argv.allSatisfy({ $0 != nil }) else { return nil }
        argv.append(nil)
        var pid: pid_t = 0
        let result = argv.withUnsafeMutableBufferPointer { buffer -> Int32 in
            guard let args = buffer.baseAddress else { return EINVAL }
            return posix_spawn(&pid, cli, &actions, &attr, args, environ)
        }
        return result == 0 && pid > 0 ? pid : nil
    }
}
