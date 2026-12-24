import Foundation

/// Parse and interpolate multi-point drag / stroke paths. Coordinates are
/// window-relative points when a background target is bound.
public enum StrokePathPolicy {
    public static let schema = "xyzlcu-stroke-path-v1"
    public static let defaultSteps = 12
    public static let maxPoints = 256
    public static let maxSteps = 240

    public enum Failure: String, Equatable, Error, Sendable {
        case invalidPoints = "STROKE_INVALID_POINTS"
        case tooFewPoints = "STROKE_TOO_FEW_POINTS"
        case tooManyPoints = "STROKE_TOO_MANY_POINTS"
        case invalidSteps = "STROKE_INVALID_STEPS"
        case invalidDuration = "STROKE_INVALID_DURATION"
    }

    public struct Point: Equatable, Sendable {
        public var x: Double
        public var y: Double
        public init(x: Double, y: Double) { self.x = x; self.y = y }
        public var object: [String: Double] { ["x": x, "y": y] }
    }

    public struct Plan: Equatable, Sendable {
        public var waypoints: [Point]
        public var samples: [Point]
        public var steps: Int
        public var durationMs: Int
        public init(waypoints: [Point], samples: [Point], steps: Int, durationMs: Int) {
            self.waypoints = waypoints
            self.samples = samples
            self.steps = steps
            self.durationMs = durationMs
        }
    }

    public static func parsePoints(_ raw: String?) -> Result<[Point], Failure> {
        guard let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .failure(.invalidPoints)
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("[") { return parseJSON(trimmed) }
        var points: [Point] = []
        for chunk in trimmed.split(separator: ";") {
            let parts = chunk.split(separator: ",", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2, let x = Double(parts[0]), let y = Double(parts[1]),
                  x.isFinite, y.isFinite else { return .failure(.invalidPoints) }
            points.append(Point(x: x, y: y))
        }
        return validate(points)
    }

    public static func parseDrag(x1: Double, y1: Double, x2: Double, y2: Double) -> Result<[Point], Failure> {
        validate([Point(x: x1, y: y1), Point(x: x2, y: y2)])
    }

    public static func parseSteps(_ raw: String?) -> Result<Int, Failure> {
        guard let raw, !raw.isEmpty else { return .success(defaultSteps) }
        guard let value = Int(raw), (1...maxSteps).contains(value) else { return .failure(.invalidSteps) }
        return .success(value)
    }

    public static func parseDuration(_ raw: String?) -> Result<Int, Failure> {
        guard let raw, !raw.isEmpty else { return .success(0) }
        guard let value = Int(raw), (0...10_000).contains(value) else { return .failure(.invalidDuration) }
        return .success(value)
    }

    public static func plan(points: [Point], steps: Int, durationMs: Int) -> Result<Plan, Failure> {
        switch validate(points) {
        case .failure(let error): return .failure(error)
        case .success(let waypoints):
            guard (1...maxSteps).contains(steps) else { return .failure(.invalidSteps) }
            guard (0...10_000).contains(durationMs) else { return .failure(.invalidDuration) }
            return .success(Plan(waypoints: waypoints, samples: interpolate(waypoints, steps: steps),
                                 steps: steps, durationMs: durationMs))
        }
    }

    public static func interpolate(_ points: [Point], steps: Int) -> [Point] {
        guard points.count >= 2, steps >= 1 else { return points }
        var samples: [Point] = [points[0]]
        let segments = points.count - 1
        for step in 1...steps {
            let t = Double(step) / Double(steps)
            let scaled = t * Double(segments)
            let index = min(segments - 1, Int(scaled))
            let local = scaled - Double(index)
            let a = points[index], b = points[index + 1]
            samples.append(Point(x: a.x + (b.x - a.x) * local, y: a.y + (b.y - a.y) * local))
        }
        return samples
    }

    private static func parseJSON(_ raw: String) -> Result<[Point], Failure> {
        guard let data = raw.data(using: .utf8),
              let array = try? JSONSerialization.jsonObject(with: data) as? [Any] else {
            return .failure(.invalidPoints)
        }
        var points: [Point] = []
        for item in array {
            if let pair = item as? [Double], pair.count == 2, pair[0].isFinite, pair[1].isFinite {
                points.append(Point(x: pair[0], y: pair[1]))
            } else if let object = item as? [String: Any],
                      let x = number(object["x"]), let y = number(object["y"]) {
                points.append(Point(x: x, y: y))
            } else {
                return .failure(.invalidPoints)
            }
        }
        return validate(points)
    }

    private static func validate(_ points: [Point]) -> Result<[Point], Failure> {
        if points.count < 2 { return .failure(.tooFewPoints) }
        if points.count > maxPoints { return .failure(.tooManyPoints) }
        if points.contains(where: { !$0.x.isFinite || !$0.y.isFinite }) { return .failure(.invalidPoints) }
        return .success(points)
    }

    private static func number(_ raw: Any?) -> Double? {
        if let value = raw as? Double, value.isFinite { return value }
        if let value = raw as? Int { return Double(value) }
        if let value = raw as? NSNumber { let d = value.doubleValue; return d.isFinite ? d : nil }
        return nil
    }
}
