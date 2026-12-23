import Foundation

/// Detects identical-click, duplicate-type, and A-B-A-B click loops so a stuck
/// agent cannot keep dispatching the same mutation. Refusal is fail-closed and
/// never authorizes replay of an earlier action.
public struct ActionLoopBreaker: Equatable, Sendable {
    public static let schema = "xyzlcu-action-loop-v1"
    public static let identicalClickLimit = 3
    public static let clickProximityPx: Double = 18
    public static let historyLimit = 16

    public struct Action: Equatable, Sendable {
        public var kind: String
        public var x: Double?
        public var y: Double?
        public var text: String?
        public init(kind: String, x: Double? = nil, y: Double? = nil, text: String? = nil) {
            self.kind = kind
            self.x = x
            self.y = y
            self.text = text
        }
    }

    public enum Verdict: String, Equatable, Sendable {
        case allow
        case identicalClick = "LOOP_IDENTICAL_CLICK"
        case duplicateType = "LOOP_DUPLICATE_TYPE"
        case alternatingClick = "LOOP_ALTERNATING_CLICK"
    }

    public private(set) var history: [Action] = []
    public private(set) var typedTexts: [String] = []

    public init() {}

    public static func isEnabled(_ value: String?) -> Bool {
        UserTakeoverPolicy.isEnabled(value)
    }

    public static func normalizeTyped(_ raw: String) -> String {
        raw.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    public static func clicksAreIdentical(_ a: Action, _ b: Action, proximity: Double = clickProximityPx) -> Bool {
        guard a.kind == b.kind, let ax = a.x, let ay = a.y, let bx = b.x, let by = b.y,
              [ax, ay, bx, by].allSatisfy(\.isFinite) else { return false }
        return hypot(ax - bx, ay - by) < proximity
    }

    /// Records `action` and returns whether this dispatch must be refused.
    public mutating func admit(_ action: Action) -> Verdict {
        if action.kind == "type", let text = action.text {
            let normalized = Self.normalizeTyped(text)
            if !normalized.isEmpty && typedTexts.contains(normalized) {
                append(action)
                return .duplicateType
            }
            if !normalized.isEmpty { typedTexts.append(normalized) }
        }

        if ["click", "double_click", "right_click", "click-el"].contains(action.kind),
           action.x != nil, action.y != nil {
            let clicks = history.filter { ["click", "double_click", "right_click", "click-el"].contains($0.kind) }
            if clicks.count >= Self.identicalClickLimit - 1 {
                let recent = Array(clicks.suffix(Self.identicalClickLimit - 1))
                if recent.allSatisfy({ Self.clicksAreIdentical($0, action) }) {
                    append(action)
                    return .identicalClick
                }
            }
            if clicks.count >= 3 {
                let window = Array(clicks.suffix(3)) + [action]
                if window.count == 4,
                   Self.clicksAreIdentical(window[0], window[2]),
                   Self.clicksAreIdentical(window[1], window[3]),
                   !Self.clicksAreIdentical(window[0], window[1]) {
                    append(action)
                    return .alternatingClick
                }
            }
        }

        append(action)
        return .allow
    }

    public mutating func reset() {
        history.removeAll()
        typedTexts.removeAll()
    }

    private mutating func append(_ action: Action) {
        history.append(action)
        if history.count > Self.historyLimit {
            history.removeFirst(history.count - Self.historyLimit)
        }
        if typedTexts.count > Self.historyLimit {
            typedTexts.removeFirst(typedTexts.count - Self.historyLimit)
        }
    }

    public static func receipt(verdict: Verdict) -> [String: Any] {
        [
            "schema": schema,
            "verdict": verdict.rawValue,
            "stopped": verdict != .allow,
            "rolledBack": false,
            "replay": false,
        ]
    }
}
