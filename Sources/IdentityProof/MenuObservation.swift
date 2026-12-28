import Foundation

/// Preserve ambiguous matches in compatibility mode. No ordering of languages,
/// ellipses, or enabled states is authority to choose between two menu items.
public enum MenuTitlePolicy {
    public static func normalized(_ title: String) -> String {
        var text = title.trimmingCharacters(in: .whitespaces).lowercased()
        for suffix in ["…", "..."] where text.hasSuffix(suffix) {
            text = String(text.dropLast(suffix.count))
        }
        return text.trimmingCharacters(in: .whitespaces)
    }

    public static func parse(_ input: String, exact: Bool) -> [[String]]? {
        guard !input.isEmpty, input.utf8.count <= LegacyAXBudget.menuPathBytes,
              !input.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else { return nil }
        let path = input.components(separatedBy: ">").map { group in
            group.components(separatedBy: "|").map { exact ? $0 : $0.trimmingCharacters(in: .whitespaces) }
        }
        guard LegacyAXBudget.validMenuPath(path),
              path.allSatisfy({ level in
                  level.allSatisfy { !(exact ? $0.trimmingCharacters(in: .whitespaces) : normalized($0)).isEmpty }
              }) else { return nil }
        return path
    }

    public struct Matcher {
        private let literal: Set<Data>
        private let folded: Set<String>

        public init(_ candidates: [String], exact: Bool) {
            literal = exact ? Set(candidates.map { Data($0.utf8) }) : []
            folded = exact ? [] : Set(candidates.map(MenuTitlePolicy.normalized).filter { !$0.isEmpty })
        }

        public func matches(_ title: String) -> Bool {
            guard !title.isEmpty, title.utf8.count <= LegacyAXBudget.menuPathBytes else { return false }
            if !literal.isEmpty { return literal.contains(Data(title.utf8)) }
            return folded.contains(MenuTitlePolicy.normalized(title))
        }
    }
}

/// An absent mark on a provider that implements the attribute is different
/// from a provider that does not expose it. Never interpret a dash as "on".
public enum MenuMarkObservation: Equatable {
    case unavailable
    case unmarked
    case marked(String)

    public static func fromProvider(_ value: String) -> Self {
        guard !value.isEmpty else { return .unmarked }
        guard value.utf8.count <= 16, value.count == 1,
              !value.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else { return .unavailable }
        return .marked(value)
    }

    public var object: [String: Any] {
        switch self {
        case .unavailable: return ["state": "unavailable"]
        case .unmarked: return ["state": "unmarked"]
        case let .marked(mark): return ["state": "marked", "character": mark]
        }
    }

    public enum Outcome: String { case unavailable, unstable, changed, unchanged }

    public func compare(first: Self, second: Self) -> Outcome {
        guard self != .unavailable, first != .unavailable, second != .unavailable else { return .unavailable }
        guard first == second else { return .unstable }
        return self == second ? .unchanged : .changed
    }
}
