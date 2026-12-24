import Foundation

/// Session-wide Guide mode. Pointing and highlighting stay allowed; every
/// mutating command is refused. Dry-run remains a per-command preview.
/// Read-only `ocr`, `dom status|query|text`, and `mobile devices|screenshot`
/// stay available so an agent can still inspect without dispatching.
public enum GuideSessionPolicy {
    public static let schema = "xyzlcu-guide-session-v1"

    public static let mutating: Set<String> = [
        "click", "click-el", "move", "drag", "scroll", "type", "key", "set-text", "settext",
        "insert", "menu", "press", "select", "file-panel", "scroll-to", "activate", "open",
        "hide", "movewin", "replay", "act", "request", "dom", "mobile",
        "locate-click", "locate_click", "stroke", "plan",
        "checked-click", "checked_click", "live",
    ]

    public static let pointing: Set<String> = [
        "guide", "dry-run", "observe", "screenshot", "ax", "find", "windows", "ocr", "locate",
        "stream",
    ]

    public static let readOnlyDOM: Set<String> = ["status", "query", "text"]
    public static let readOnlyMobile: Set<String> = ["devices", "screenshot"]

    public static func isGuideMode(_ value: String?) -> Bool {
        guard let raw = value?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else { return false }
        return raw == "guide"
    }

    public static func permits(command: String, guideMode: Bool) -> Bool {
        permits(command: command, subcommand: nil, guideMode: guideMode)
    }

    public static func permits(command: String, subcommand: String?, guideMode: Bool) -> Bool {
        guard guideMode else { return true }
        let verb = command.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let sub = subcommand?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if verb == "dom" {
            return readOnlyDOM.contains(sub ?? "status")
        }
        if verb == "mobile" {
            return readOnlyMobile.contains(sub ?? "devices")
        }
        if verb == "ocr" || verb == "guide-mode" { return true }
        if mutating.contains(verb) { return false }
        return true
    }

    public static func receipt(command: String, guideMode: Bool) -> [String: Any] {
        receipt(command: command, subcommand: nil, guideMode: guideMode)
    }

    public static func receipt(command: String, subcommand: String?, guideMode: Bool) -> [String: Any] {
        var payload: [String: Any] = [
            "schema": schema,
            "guideMode": guideMode,
            "command": command,
            "mutatesTarget": mutating.contains(command)
                && !permits(command: command, subcommand: subcommand, guideMode: true),
            "allowed": permits(command: command, subcommand: subcommand, guideMode: guideMode),
        ]
        if let subcommand { payload["subcommand"] = subcommand }
        return payload
    }
}
