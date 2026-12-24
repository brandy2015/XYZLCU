import Foundation

/// Whether the token after a valued option can be that option's value.
///
/// Most values that start with "-" are rejected because they are usually the next flag
/// (a missing value). A plain negative number such as `-1472` is accepted, and for the
/// coordinate-list options (`--region x,y,w,h`, `--at x,y`) a comma-separated list of
/// numbers is accepted too, so displays placed left of / above the main display work:
/// `--region "-1024,120,600,860"`, `--at -1472,920`.
public enum CLIOptionValuePolicy {
    /// Options whose value is a comma-separated list of numbers (global point coordinates).
    public static let coordinateListOptions: Set<String> = ["--region", "--at"]
    /// Options added by the 0.15.3 breakthrough commands. Runtime option
    /// validation consumes this set so `--lang zh-Hans,en-US` is never treated
    /// as a missing value.
    public static let breakthroughValuedOptions: Set<String> = [
        "--lang", "--min-confidence", "--cdp-port", "--selector", "--udid", "--serial",
        "--platform", "--device", "--bundle", "--package", "--url", "--duration",
        "--query", "--x", "--y", "--x2", "--y2", "--browser", "--target-id",
        "--eval-js", "--ocr-text",
        "--fps", "--target", "--verify-target", "--max-drift-pt", "--provider",
        "--max-duration", "--jpeg-quality",
    ]

    /// True when `value` is two or more comma-separated finite numbers.
    public static func isNumericList(_ value: String) -> Bool {
        let parts = value.split(separator: ",", omittingEmptySubsequences: false)
        guard parts.count >= 2 else { return false }
        return parts.allSatisfy { part in
            let t = part.trimmingCharacters(in: .whitespaces)
            guard !t.isEmpty, let d = Double(t) else { return false }
            return d.isFinite
        }
    }

    /// Mirrors the CLI rule: non-empty, not `--flag`, and not `-flag` unless numeric
    /// (or a numeric list for coordinate-list options).
    public static func accepts(option: String, value: String) -> Bool {
        guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        if value.hasPrefix("--") { return false }
        if value.hasPrefix("-") && Double(value) == nil {
            return coordinateListOptions.contains(option) && isNumericList(value)
        }
        return true
    }
}
