import Foundation

/// AX-checked click: inspect the element at (x, y), snap to a verified
/// target when the vision coordinate drifted, and refuse otherwise.
public enum CheckedClickPolicy {
    public static let schema = "xyzlcu-checked-click-v1"
    public static let defaultMaxDriftPt = 400.0
    public static let minMaxDriftPt = 8.0
    public static let maxMaxDriftPt = 800.0

    public enum Source: String, Equatable, Sendable {
        case ax, ocr
    }

    public enum Failure: String, Equatable, Error, Sendable {
        case targetRequired = "CHECKED_CLICK_TARGET_REQUIRED"
        case invalidPoint = "CHECKED_CLICK_INVALID_POINT"
        case invalidDrift = "CHECKED_CLICK_INVALID_DRIFT"
        case notFound = "CHECKED_CLICK_NOT_FOUND"
        case driftExceeded = "CHECKED_CLICK_DRIFT_EXCEEDED"
        case ambiguous = "CHECKED_CLICK_AMBIGUOUS"
    }

    public struct Point: Equatable, Sendable {
        public var x: Double
        public var y: Double
        public init(x: Double, y: Double) { self.x = x; self.y = y }
        public var object: [String: Any] { ["x": x, "y": y] }
    }

    public struct Element: Equatable, Sendable {
        public var label: String
        public var role: String
        public var identifier: String
        public var source: Source
        public var x: Double
        public var y: Double
        public var w: Double
        public var h: Double
        public var enabled: Bool

        public init(label: String, role: String = "", identifier: String = "", source: Source = .ax,
                    x: Double, y: Double, w: Double, h: Double, enabled: Bool = true) {
            self.label = label
            self.role = role
            self.identifier = identifier
            self.source = source
            self.x = x
            self.y = y
            self.w = w
            self.h = h
            self.enabled = enabled
        }

        public var center: Point { Point(x: x + w / 2, y: y + h / 2) }

        public func contains(_ point: Point) -> Bool {
            point.x >= x && point.y >= y && point.x <= x + w && point.y <= y + h
        }
    }

    public struct Decision: Equatable, Sendable {
        public var snapped: Bool
        public var axVerified: Bool
        public var requested: Point
        public var actual: Point
        public var driftPt: Double
        public var matchedLabel: String
        public var role: String
        public var source: Source
        public var route: String

        public var object: [String: Any] {
            [
                "ok": true,
                "schema": CheckedClickPolicy.schema,
                "snapped": snapped,
                "axVerified": axVerified,
                "requestedPoint": requested.object,
                "actualPoint": actual.object,
                "driftPt": driftPt,
                "matchedLabel": matchedLabel,
                "role": role,
                "source": source.rawValue,
                "route": route,
            ]
        }
    }

    public static func parseMaxDrift(_ raw: String?) -> Result<Double, Failure> {
        guard let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .success(defaultMaxDriftPt)
        }
        guard let value = Double(raw), value.isFinite, value >= minMaxDriftPt, value <= maxMaxDriftPt else {
            return .failure(.invalidDrift)
        }
        return .success(value)
    }

    public static func labelsMatch(_ actual: String, target: String, contains: Bool = true) -> Bool {
        let hay = actual.trimmingCharacters(in: .whitespacesAndNewlines)
        let needle = target.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !hay.isEmpty, !needle.isEmpty else { return false }
        if hay.compare(needle, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame { return true }
        return contains && hay.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }

    public static func roleMatches(_ actual: String, expected: String?) -> Bool {
        guard let expected, !expected.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return true }
        let wanted = BackgroundClickSelectorPolicy.normalizeRole(expected) ?? expected
        let got = BackgroundClickSelectorPolicy.normalizeRole(actual) ?? actual
        return got.caseInsensitiveCompare(wanted) == .orderedSame
    }

    public static func distance(_ a: Point, _ b: Point) -> Double {
        hypot(a.x - b.x, a.y - b.y)
    }

    /// Decide whether to click the requested point or snap to a verified element.
    public static func decide(requested: Point, target: String, role: String? = nil,
                              hit: Element?, candidates: [Element],
                              maxDriftPt: Double = defaultMaxDriftPt) -> Result<Decision, Failure> {
        let needle = target.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return .failure(.targetRequired) }
        guard requested.x.isFinite, requested.y.isFinite else { return .failure(.invalidPoint) }
        guard maxDriftPt.isFinite, maxDriftPt >= minMaxDriftPt, maxDriftPt <= maxMaxDriftPt else {
            return .failure(.invalidDrift)
        }

        if let hit, hit.enabled, labelsMatch(hit.label, target: needle), roleMatches(hit.role, expected: role) {
            return .success(Decision(
                snapped: false,
                axVerified: hit.source == .ax,
                requested: requested,
                actual: requested,
                driftPt: 0,
                matchedLabel: hit.label,
                role: hit.role,
                source: hit.source,
                route: hit.source == .ax ? "ax-hit" : "ocr-hit"
            ))
        }

        let matches = candidates.filter {
            $0.enabled && labelsMatch($0.label, target: needle) && roleMatches($0.role, expected: role)
        }
        guard !matches.isEmpty else { return .failure(.notFound) }

        let ranked = matches.sorted { lhs, rhs in
            if lhs.source != rhs.source { return lhs.source == .ax }
            let ld = distance(requested, lhs.center)
            let rd = distance(requested, rhs.center)
            if ld != rd { return ld < rd }
            return (lhs.w * lhs.h) < (rhs.w * rhs.h)
        }
        let best = ranked[0]
        if ranked.count > 1 {
            let second = ranked[1]
            let bestExact = best.label.compare(needle, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
            let secondExact = second.label.compare(needle, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
            if best.source == second.source && bestExact == secondExact
                && abs(distance(requested, best.center) - distance(requested, second.center)) < 1 {
                return .failure(.ambiguous)
            }
        }
        let drift = distance(requested, best.center)
        guard drift <= maxDriftPt else { return .failure(.driftExceeded) }
        return .success(Decision(
            snapped: true,
            axVerified: best.source == .ax,
            requested: requested,
            actual: best.center,
            driftPt: drift,
            matchedLabel: best.label,
            role: best.role,
            source: best.source,
            route: best.source == .ax ? "ax-snap" : "ocr-snap"
        ))
    }
}
