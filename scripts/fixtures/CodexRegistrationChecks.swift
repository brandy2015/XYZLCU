import Darwin
import Foundation

/// Only linked into the test executable. Interleave an uncooperative editor
/// at exact filesystem boundaries without relying on wall-clock sleeps.
@main
enum CodexRegistrationChecks {
    enum Phase { case beforeCheck, beforeRename, afterRename }

    static func interleave(directory: String, phase: Phase) {
        let root = URL(fileURLWithPath: directory)
        let path = root.appendingPathComponent("config.toml")
        let scenario = CommandLine.arguments[1]
        let other = Data("value = 2\n".utf8)
        do {
            switch (phase, scenario) {
            case (.beforeCheck, "replace"):
                try other.write(to: path, options: .atomic)
            case (.beforeCheck, "in-place"):
                try other.write(to: path)
            case (.beforeCheck, "cancel"):
                withUnsafeCurrentTask { $0?.cancel() }
            case (.beforeCheck, "directory"):
                try FileManager.default.moveItem(at: root, to: root.appendingPathExtension("previous"))
                try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
                try other.write(to: path)
            case (.beforeCheck, "stage"), (.beforeCheck, "stage-in-place"), (.beforeCheck, "backup"):
                let prefix = scenario.hasPrefix("stage") ? ".xyzlcu-swap-" : "config.toml.xyzlcu-backup-"
                let entries = try FileManager.default.contentsOfDirectory(atPath: directory).filter { $0.hasPrefix(prefix) }
                guard entries.count == 1, let name = entries.first else { exit(3) }
                try other.write(to: root.appendingPathComponent(name), options: scenario == "stage-in-place" ? [] : .atomic)
            case (.beforeRename, "late-in-place"):
                try other.write(to: path)
            case (.beforeRename, "late-replace"), (.afterRename, "readback"):
                try other.write(to: path, options: .atomic)
            default: break
            }
        } catch {
            exit(4)
        }
    }

    static func main() async {
        let home = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        guard CommandLine.arguments.count == 3, home.lastPathComponent.hasPrefix("case-"),
              home.deletingLastPathComponent().lastPathComponent.hasPrefix("xyzlcu-config-test-"),
              home.path == ProcessInfo.processInfo.environment["HOME"], home.path != NSHomeDirectoryForUser(NSUserName())
        else { exit(2) }
        let command = CommandLine.arguments[2]
        switch CodexRegistration.register(home: home.path, command: command) {
        case .success(let backup): print(backup == nil ? "new" : "saved")
        case .alreadyPresent: print("present")
        case .readConfigFailed: print("refused")
        case .backupFailed: print("backup")
        case .writeFailed(let key): print(key)
        case .uncertain: print("uncertain")
        }
    }
}
