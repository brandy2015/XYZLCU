import Foundation

/// Rank AX and OCR grounding candidates. AX is the fast path; OCR is used
/// only when AX does not expose the requested text/label.
public enum GroundingPolicy {
    public static let schema = "xyzlcu-grounding-v1"

    public enum Source: String, Equatable, Sendable {
        case ax, ocr
    }

    public enum Failure: String, Equatable, Error, Sendable {
        case emptyQuery = "LOCATE_QUERY_REQUIRED"
        case notFound = "LOCATE_NOT_FOUND"
        case ambiguous = "LOCATE_AMBIGUOUS"
    }

    public struct Query: Equatable, Sendable {
        public var text: String?
        public var role: String?
        public var title: String?
        public var identifier: String?
        public var contains: Bool
        public init(text: String? = nil, role: String? = nil, title: String? = nil,
                    identifier: String? = nil, contains: Bool = true) {
            self.text = text
            self.role = role
            self.title = title
            self.identifier = identifier
            self.contains = contains
        }
        public var needle: String? {
            let raw = text ?? title
            guard let raw else { return nil }
            let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            return value.isEmpty ? nil : value
        }
    }

    public struct Candidate: Equatable, Sendable {
        public var source: Source
        public var text: String
        public var role: String
        public var identifier: String
        public var confidence: Double
        public var x: Double
        public var y: Double
        public var w: Double
        public var h: Double
        public var enabled: Bool
        public init(source: Source, text: String, role: String = "", identifier: String = "",
                    confidence: Double, x: Double, y: Double, w: Double, h: Double, enabled: Bool = true) {
            self.source = source
            self.text = text
            self.role = role
            self.identifier = identifier
            self.confidence = confidence
            self.x = x; self.y = y; self.w = w; self.h = h
            self.enabled = enabled
        }
        public var centerX: Double { x + w / 2 }
        public var centerY: Double { y + h / 2 }
        public var object: [String: Any] {
            [
                "source": source.rawValue,
                "text": text,
                "role": role,
                "id": identifier,
                "confidence": confidence,
                "enabled": enabled,
                "window": ["x": x, "y": y, "w": w, "h": h, "cx": centerX, "cy": centerY],
            ]
        }
    }

    public static func admit(_ query: Query) -> Result<Query, Failure> {
        if query.needle == nil && (query.role ?? "").isEmpty && (query.identifier ?? "").isEmpty {
            return .failure(.emptyQuery)
        }
        return .success(query)
    }

    public static func score(_ candidate: Candidate, query: Query) -> Double {
        if !candidate.enabled { return -.infinity }
        if let role = query.role, !role.isEmpty {
            let wanted = BackgroundClickSelectorPolicy.normalizeRole(role) ?? role
            let actual = BackgroundClickSelectorPolicy.normalizeRole(candidate.role) ?? candidate.role
            if actual.caseInsensitiveCompare(wanted) != .orderedSame { return -.infinity }
        }
        if let identifier = query.identifier, !identifier.isEmpty {
            if candidate.identifier.caseInsensitiveCompare(identifier) != .orderedSame { return -.infinity }
        }
        var score = candidate.source == .ax ? 1000.0 : 0
        score += min(max(candidate.confidence, 0), 1) * 100
        if let needle = query.needle {
            let hay = candidate.text
            if hay.compare(needle, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame {
                score += 200
            } else if query.contains && hay.localizedCaseInsensitiveContains(needle) {
                score += 80
            } else if query.role == nil && query.identifier == nil {
                return -.infinity
            }
        }
        let area = max(candidate.w * candidate.h, 1)
        score += min(40, 8_000 / area)
        return score
    }

    public static func rank(_ candidates: [Candidate], query: Query) -> [Candidate] {
        candidates.compactMap { candidate -> (Candidate, Double)? in
            let value = score(candidate, query: query)
            return value.isFinite ? (candidate, value) : nil
        }
        .sorted { $0.1 > $1.1 }
        .map(\.0)
    }

    public static func pick(_ candidates: [Candidate], query: Query) -> Result<Candidate, Failure> {
        switch admit(query) {
        case .failure(let error): return .failure(error)
        case .success:
            let ax = rank(candidates.filter { $0.source == .ax }, query: query)
            if let best = uniqueWinner(ax, query: query) { return .success(best) }
            if ax.count > 1 { return .failure(.ambiguous) }
            let ocr = rank(candidates.filter { $0.source == .ocr }, query: query)
            if let best = uniqueWinner(ocr, query: query) { return .success(best) }
            if ocr.count > 1 { return .failure(.ambiguous) }
            return .failure(.notFound)
        }
    }

    private static func uniqueWinner(_ ranked: [Candidate], query: Query) -> Candidate? {
        guard let best = ranked.first else { return nil }
        if ranked.count == 1 { return best }
        let bestScore = score(best, query: query)
        let second = score(ranked[1], query: query)
        return bestScore >= second + 25 ? best : nil
    }
}
