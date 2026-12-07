import Foundation

public enum ReadIsolationPolicy {
    public static let outputLimit = 1_048_576
    public static let commands: Set<String> = ["wait-text", "find", "value", "wait"]

    public static func milliseconds(_ raw: String) -> Int? {
        guard let value = Int(raw), (100...10_000).contains(value) else { return nil }
        return value
    }

    // Restricted grammar. No reference cache, app menu, numeric sleep,
    // identity flags, mutation, arbitrary command or scope bypass.
    public static func accepts(_ argv: [String]) -> Bool {
        guard let verb = argv.first, commands.contains(verb), argv.count <= 24,
              argv.reduce(0, { $0 + $1.utf8.count }) <= 16_384,
              argv.allSatisfy({ !$0.utf8.contains(0) }) else { return false }
        var valued: Set<String> = ["--pid", "--app", "--window"]
        var flags: Set<String> = ["--background", "--assert-no-contention"]
        if verb == "wait-text" {
            valued.formUnion(["--window-title", "--timeout"])
            flags.insert("--gone")
        } else {
            valued.formUnion(["--role", "--subrole", "--title", "--index"])
            flags.insert("--contains")
            if verb == "value" { valued.insert("--id") }
            else {
                valued.formUnion(["--limit", "--max-nodes"])
                flags.insert("--all")
            }
            if verb == "wait" {
                valued.insert("--timeout")
                flags.insert("--gone")
            }
        }
        var seen = Set<String>(), positional = 0, i = 1
        while i < argv.count {
            let token = argv[i]
            if valued.contains(token) {
                guard seen.insert(token).inserted, i + 1 < argv.count,
                      !argv[i + 1].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      !argv[i + 1].hasPrefix("-") else { return false }
                i += 2
            } else if flags.contains(token) {
                guard seen.insert(token).inserted else { return false }
                i += 1
            } else {
                guard !token.isEmpty, !token.hasPrefix("-") else { return false }
                positional += 1; i += 1
            }
        }
        guard !(seen.contains("--pid") && seen.contains("--app")),
              !(seen.contains("--window") && seen.contains("--window-title")),
              !(seen.contains("--title") && seen.contains("--id")) else { return false }
        let explicitApp = seen.contains("--pid") || seen.contains("--app")
        if verb == "wait-text" {
            return explicitApp ? positional == 1 : (1...2).contains(positional)
        }
        guard positional <= (explicitApp ? 0 : 1) else { return false }
        // Require explicit selectors for find/wait; never allow numeric wait
        // to become a sleep or a positional title to be mistaken for an app.
        let selector = !seen.isDisjoint(with: ["--role", "--subrole", "--title", "--id"])
        return verb == "value" || selector
    }
}
