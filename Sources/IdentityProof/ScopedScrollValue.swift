import Foundation

public enum ScopedScrollValue {
    public struct Plan: Equatable {
        public let value: Double
        public let tolerance: Double
    }

    public static func plan(before: Double, low: Double, high: Double,
                            visible: Double, content: Double, delta: Double,
                            fraction: Double? = nil) -> Plan? {
        guard [before, low, high, visible, content, delta].allSatisfy(\.isFinite),
              fraction?.isFinite ?? true,
              low <= before, before <= high, visible >= 0, content >= 0 else { return nil }
        let span = high - low
        guard span.isFinite, span > 0 else { return nil }
        let step = fraction.map { $0 * span } ?? (content > visible ? delta * 40 / (content - visible) * span : delta * 0.1 * span)
        guard step.isFinite else { return nil }
        let value = min(high, max(low, before - step))
        guard value.isFinite else { return nil }
        return .init(value: value, tolerance: max(0.001, span * 0.01))
    }
}
