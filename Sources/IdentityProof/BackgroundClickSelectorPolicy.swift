import Foundation

/// Selector matching for background `click`. Clickable AX nodes are resolved
/// by role / title / identifier / compact ref. Editable-field lookup is a
/// separate path and must not be reused here.
public enum BackgroundClickSelectorPolicy {
    public static let schema = "xyzlcu-background-click-selector-v1"

    public enum Failure: String, Equatable, Error, Sendable {
        case emptySelector = "CLICK_SELECTOR_REQUIRED"
        case notFound = "CLICK_TARGET_NOT_FOUND"
        case ambiguous = "BACKGROUND_SELECTOR_AMBIGUOUS"
        case identifierMismatch = "CLICK_IDENTIFIER_MISMATCH"
    }

    public struct Selector: Equatable, Sendable {
        public var role: String?
        public var title: String?
        public var identifier: String?
        public var ref: String?
        public var contains: Bool
        public var index: Int
        public init(role: String? = nil, title: String? = nil, identifier: String? = nil,
                    ref: String? = nil, contains: Bool = false, index: Int = 1) {
            self.role = role
            self.title = title
            self.identifier = identifier
            self.ref = ref
            self.contains = contains
            self.index = max(1, index)
        }
        public var isEmpty: Bool {
            trimmed(role) == nil && trimmed(title) == nil && trimmed(identifier) == nil && trimmed(ref) == nil
        }
    }

    public struct Candidate: Equatable, Sendable {
        public var role: String
        public var title: String
        public var identifier: String
        public var description: String
        public var value: String
        public var enabled: Bool
        public var actions: [String]
        public init(role: String, title: String = "", identifier: String = "", description: String = "",
                    value: String = "", enabled: Bool = true, actions: [String] = []) {
            self.role = role
            self.title = title
            self.identifier = identifier
            self.description = description
            self.value = value
            self.enabled = enabled
            self.actions = actions
        }
    }

    public static let compactRoles: [String: String] = [
        "button": "AXButton", "checkbox": "AXCheckBox", "radiobutton": "AXRadioButton",
        "popupbutton": "AXPopUpButton", "menubutton": "AXMenuButton", "menuitem": "AXMenuItem",
        "tab": "AXTab", "link": "AXLink", "textarea": "AXTextArea", "textfield": "AXTextField",
        "searchfield": "AXSearchField", "combobox": "AXComboBox", "statictext": "AXStaticText",
        "image": "AXImage", "row": "AXRow", "cell": "AXCell", "switch": "AXSwitch",
        "toggle": "AXToggle", "disclosuretriangle": "AXDisclosureTriangle",
        "slider": "AXSlider", "window": "AXWindow",
    ]

    public static func normalizeRole(_ raw: String?) -> String? {
        guard let value = trimmed(raw) else { return nil }
        if value.lowercased().hasPrefix("ax") { return "AX" + value.dropFirst(2) }
        return compactRoles[value.lowercased()] ?? value
    }

    public static func parse(role: String?, title: String?, identifier: String?,
                             ref: String?, contains: Bool, index: Int) -> Result<Selector, Failure> {
        let selector = Selector(role: normalizeRole(role), title: trimmed(title),
                                identifier: trimmed(identifier), ref: trimmed(ref),
                                contains: contains, index: index)
        return selector.isEmpty ? .failure(.emptySelector) : .success(selector)
    }

    public static func matches(_ candidate: Candidate, selector: Selector) -> Bool {
        if let role = selector.role {
            let wanted = normalizeRole(role) ?? role
            let actual = normalizeRole(candidate.role) ?? candidate.role
            if actual.caseInsensitiveCompare(wanted) != .orderedSame { return false }
        }
        if let identifier = selector.identifier {
            if candidate.identifier.caseInsensitiveCompare(identifier) != .orderedSame { return false }
        }
        if let title = selector.title {
            let texts = [candidate.title, candidate.description, candidate.value, candidate.identifier]
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            let hit = texts.contains { text in
                selector.contains
                    ? text.localizedCaseInsensitiveContains(title)
                    : text.compare(title, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
            }
            if !hit { return false }
        }
        return true
    }

    /// Prefer enabled pressable nodes, then any enabled match, then the
    /// remaining matches. Index is 1-based within that ranked list.
    public static func select(_ candidates: [Candidate], selector: Selector) -> Result<Int, Failure> {
        let matched = candidates.enumerated().filter { matches($0.element, selector: selector) }
        guard !matched.isEmpty else { return .failure(.notFound) }
        let ranked = matched.sorted { lhs, rhs in
            let lp = pressableScore(lhs.element), rp = pressableScore(rhs.element)
            if lp != rp { return lp > rp }
            return lhs.offset < rhs.offset
        }
        let idx = selector.index - 1
        guard ranked.indices.contains(idx) else { return .failure(.notFound) }
        if selector.index == 1, ranked.count > 1, pressableScore(ranked[0].element) == pressableScore(ranked[1].element),
           selector.title == nil, selector.identifier == nil, selector.ref == nil {
            return .failure(.ambiguous)
        }
        return .success(ranked[idx].offset)
    }

    public static func pressableScore(_ candidate: Candidate) -> Int {
        var score = 0
        if candidate.enabled { score += 4 }
        if candidate.actions.contains("AXPress") || candidate.actions.contains("AXConfirm")
            || candidate.actions.contains("AXShowMenu") { score += 8 }
        let role = normalizeRole(candidate.role) ?? candidate.role
        if ["AXButton", "AXLink", "AXCheckBox", "AXRadioButton", "AXPopUpButton",
            "AXMenuButton", "AXMenuItem", "AXTab", "AXSwitch"].contains(role) { score += 2 }
        return score
    }

    public static func notFoundMessage(selector: Selector, visited: Int) -> String {
        var parts: [String] = []
        if let role = selector.role { parts.append("role=\(role)") }
        if let title = selector.title { parts.append("title=\(title)") }
        if let identifier = selector.identifier { parts.append("id=\(identifier)") }
        if let ref = selector.ref { parts.append("ref=\(ref)") }
        return "找不到可点击的元素（\(parts.joined(separator: " "))，搜索了 \(visited) 个节点）"
    }

    private static func trimmed(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}
