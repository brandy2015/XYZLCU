import Foundation

public enum ReadIsolationPolicy {
    public static let outputLimit = 1_048_576

    public static func milliseconds(_ raw: String) -> Int? {
        guard let value = Int(raw), (100...10_000).contains(value) else { return nil }
        return value
    }

    // Restricted grammar. No batch, arbitrary command, identity flags,
    // reference access, bypass flags or mutation-related options.
    public static func accepts(_ argv: [String]) -> Bool {
        guard argv.first == "wait-text", argv.count <= 24,
              argv.reduce(0, { $0 + $1.utf8.count }) <= 16_384 else { return false }
        let valued: Set<String> = ["--pid", "--app", "--window", "--window-title", "--timeout"]
        let flags: Set<String> = ["--gone", "--background", "--assert-no-contention"]
        var seen = Set<String>(), positional = 0, i = 1
        while i < argv.count {
            let token = argv[i]
            if valued.contains(token) {
                guard seen.insert(token).inserted, i + 1 < argv.count,
                      !argv[i + 1].isEmpty, !argv[i + 1].hasPrefix("-") else { return false }
                i += 2
            } else if flags.contains(token) {
                guard seen.insert(token).inserted else { return false }
                i += 1
            } else {
                guard !token.isEmpty, !token.hasPrefix("-") else { return false }
                positional += 1; i += 1
            }
        }
        return (1...2).contains(positional)
    }
}
