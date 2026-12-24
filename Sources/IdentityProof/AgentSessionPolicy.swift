import Foundation

public enum AgentSessionPolicy {
    public static func validName(_ name: String) -> Bool {
        let bytes = Array(name.utf8)
        guard (1...24).contains(bytes.count), let first = bytes.first,
              (97...122).contains(first) || (48...57).contains(first) else { return false }
        return bytes.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 95 }
    }

    public static let discovery: Set<String> = ["help", "-h", "--help", "version", "--version", "-v",
        "check", "apps", "windows", "displays", "cursor", "mcp-config", "worker-status", "worker-ack",
        "bench"]
    public static let reads: Set<String> = ["ax", "observe", "find", "value", "wait", "wait-text", "screenshot", "locate", "ocr"]
    public static let writes: Set<String> = ["click-el", "set-text", "settext", "insert", "scroll", "scroll-to",
        "press", "select", "file-panel", "table-rows", "web-choice", "range-control", "locate-click", "locate_click"]
    public static let forbiddenFlags: Set<String> = ["--allow-global", "--allow-foreground", "--no-lock", "--unsafe",
        "--activate", "--assurance", "--consumer", "--request-fd", "--proof-protocol", "--hmac-key-fd",
        "--thumbnails", "--show-all", "--click", "--double", "--right"]

    public static func permitsBackgroundMutation(targetPID: Int32, frontPID: Int32) -> Bool {
        targetPID > 0 && frontPID > 0 && targetPID != frontPID
    }

    public static func permitsCommand(_ verb: String) -> Bool {
        discovery.contains(verb) || reads.contains(verb) || writes.contains(verb) || verb == "focus"
    }
}
