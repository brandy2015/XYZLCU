import Foundation

/// Distinguishes XYZLCU-caused pointer/focus contention from a human moving
/// their own mouse during a non-disruptive background command.
public enum ContentionClassifier {
    public static let schema = "xyzlcu-contention-classifier-v1"

    public enum Kind: String, Equatable, Sendable {
        case none
        case userPointer
        case xyzlcuPointer
        case foreground
        case globalEvents
    }

    public struct Sample: Equatable, Sendable {
        public var beforePid: Int
        public var afterPid: Int
        public var beforeX: Double
        public var beforeY: Double
        public var afterX: Double
        public var afterY: Double
        public var globalEventsPosted: Int
        public var xyzlcuMovedCursor: Bool
        public var background: Bool
        public init(beforePid: Int, afterPid: Int, beforeX: Double, beforeY: Double,
                    afterX: Double, afterY: Double, globalEventsPosted: Int,
                    xyzlcuMovedCursor: Bool, background: Bool) {
            self.beforePid = beforePid
            self.afterPid = afterPid
            self.beforeX = beforeX
            self.beforeY = beforeY
            self.afterX = afterX
            self.afterY = afterY
            self.globalEventsPosted = globalEventsPosted
            self.xyzlcuMovedCursor = xyzlcuMovedCursor
            self.background = background
        }
        public var pointerMoved: Bool {
            beforeX != afterX || beforeY != afterY
        }
        public var foregroundChanged: Bool { beforePid != afterPid }
    }

    public static func classify(_ sample: Sample) -> Kind {
        if sample.globalEventsPosted > 0 { return .globalEvents }
        if sample.foregroundChanged { return .foreground }
        if sample.xyzlcuMovedCursor { return .xyzlcuPointer }
        if sample.pointerMoved {
            return sample.background ? .userPointer : .xyzlcuPointer
        }
        return .none
    }

    /// `--assert-no-contention` fails when XYZLCU posted global events, moved
    /// the shared cursor, or the frontmost application changed. User-initiated
    /// pointer drift during a background command with zero global events is
    /// reported but does not fail the assertion.
    public static func assertFails(_ sample: Sample) -> Bool {
        switch classify(sample) {
        case .none, .userPointer: return false
        case .xyzlcuPointer, .foreground, .globalEvents: return true
        }
    }

    public static func observedContention(_ sample: Sample) -> Bool {
        classify(sample) != .none
    }

    public static func receipt(_ sample: Sample) -> [String: Any] {
        let kind = classify(sample)
        return [
            "schema": schema,
            "kind": kind.rawValue,
            "assertFails": assertFails(sample),
            "observed": observedContention(sample),
            "background": sample.background,
            "globalEventsPosted": sample.globalEventsPosted,
            "xyzlcuMovedCursor": sample.xyzlcuMovedCursor,
            "pointerMoved": sample.pointerMoved,
            "foregroundChanged": sample.foregroundChanged,
        ]
    }
}
