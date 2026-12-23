import Foundation

/// Session-wide Guide mode. Pointing and highlighting stay allowed; every
/// mutating command is refused. Dry-run remains a per-command preview.
public enum GuideSessionPolicy {
    public static let schema = "xyzlcu-guide-session-v1"

    public static let mutating: Set<String> = [
        "click", "click-el", "move", "drag", "scroll", "type", "key", "set-text", "settext",
        "insert", "menu", "press", "select", "file-panel", "scroll-to", "activate", "open",
        "hide", "movewin", "replay", "act", "request",
    ]

    public static let pointing: Set<String> = ["guide", "dry-run", "observe", "screenshot", "ax", "find", "windows"]

    public static func isGuideMode(_ value: String?) -> Bool {
        guard let raw = value?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else { return false }
        return raw == "guide"
    }

    public static func permits(command: String, guideMode: Bool) -> Bool {
        guard guideMode else { return true }
        if mutating.contains(command) { return false }
        return true
    }

    public static func receipt(command: String, guideMode: Bool) -> [String: Any] {
        [
            "schema": schema,
            "guideMode": guideMode,
            "command": command,
            "mutatesTarget": mutating.contains(command),
            "allowed": permits(command: command, guideMode: guideMode),
        ]
    }
}
