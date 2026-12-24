import Foundation

/// Chooses which accessibility element `type --background` writes into when the
/// caller did not name one, and how the new text combines with existing text.
/// Pure decisions only; the AX tree walk lives in the command implementation.
public enum BackgroundTypeTargetPolicy {
    /// Standard editable roles (same set as foreground `type`).
    public static let textRoles: Set<String> = ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"]
    /// Roles that can host an editable web/contenteditable region.
    public static let webEditableRoles: Set<String> = ["AXWebArea", "AXGroup", "AXGenericElement"]
    public static let maxCandidates = 32
    public static let maxVisitedNodes = 6000

    public enum Mode: String, Sendable { case insert, append, replace }

    /// `--replace` wins over `--append`; otherwise keep `type`'s insert-at-caret behaviour.
    public static func mode(append: Bool, replace: Bool) -> Mode {
        if replace { return .replace }
        if append { return .append }
        return .insert
    }

    public static func isStandardTextRole(_ role: String?) -> Bool {
        guard let role else { return false }
        return textRoles.contains(role)
    }

    /// A focused element is usable when it is an enabled standard text control, or a
    /// web region that exposes an editable value / selected-text attribute.
    public static func focusedIsEditable(role: String?, enabled: Bool, valueSettable: Bool, selectedTextSettable: Bool) -> Bool {
        guard enabled, let role else { return false }
        if textRoles.contains(role) { return valueSettable || selectedTextSettable || role != "AXTextField" }
        if webEditableRoles.contains(role) { return selectedTextSettable }
        return false
    }

    public struct Candidate: Equatable, Sendable {
        public var role: String
        public var enabled: Bool
        public var focused: Bool
        public var settable: Bool
        public var width: Double
        public var height: Double
        public var label: String
        public init(role: String, enabled: Bool, focused: Bool, settable: Bool, width: Double, height: Double, label: String) {
            self.role = role; self.enabled = enabled; self.focused = focused; self.settable = settable
            self.width = width; self.height = height; self.label = label
        }
    }

    /// Composer-like labels used by chat apps when several fields exist.
    static let composerHints = ["提示词", "输入", "消息", "prompt", "message", "ask", "chat", "reply", "回复", "随心"]

    static func score(_ c: Candidate) -> Double {
        guard c.enabled, c.width >= 20, c.height >= 8 else { return -.infinity }
        guard textRoles.contains(c.role) else { return -.infinity }
        var s = 0.0
        if c.focused { s += 1000 }
        if c.settable { s += 100 }
        if c.role == "AXTextArea" { s += 50 }
        if c.role == "AXSearchField" { s -= 40 }
        let l = c.label.lowercased()
        if composerHints.contains(where: { l.contains($0) }) { s += 30 }
        // Prefer the larger input (chat composers are wider than filter boxes).
        s += min(c.width * c.height, 400_000) / 20_000
        return s
    }

    /// Index of the best fallback text input, or nil when nothing is editable.
    public static func bestCandidate(_ candidates: [Candidate]) -> Int? {
        var best: (Int, Double)? = nil
        for (i, c) in candidates.enumerated() {
            let s = score(c)
            guard s.isFinite else { continue }
            if best == nil || s > best!.1 { best = (i, s) }
        }
        return best?.0
    }
}
