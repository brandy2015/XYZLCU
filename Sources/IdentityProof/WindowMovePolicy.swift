import Foundation

/// Quartz points, top-left origin. Negative origins are normal on adjacent
/// displays. Test each display separately so a gap never counts as a screen.
public enum WindowMovePolicy {
    public enum Failure: String, Error {
        case invalid = "WINDOW_GEOMETRY_INVALID"
        case unreachable = "WINDOW_TOP_UNREACHABLE"
    }

    public struct Plan: Equatable, Sendable {
        public let initial: CGRect
        public let positioned: CGRect
        public let target: CGRect
        public var moves: Bool { initial.origin != positioned.origin }
        public var resizes: Bool { initial.size != target.size }
    }

    private static func valid(_ rect: CGRect) -> Bool {
        let components = [rect.origin.x, rect.origin.y, rect.size.width, rect.size.height, rect.maxX, rect.maxY]
        return rect.size.width >= 1 && rect.size.height >= 1 &&
            components.allSatisfy { $0.isFinite && abs($0) <= CGFloat(Int32.max) }
    }

    /// Allow deliberate partial placement. Keep at least a small patch of
    /// the upper edge on a single display, for ordinary window dragging.
    public static func reachable(_ frame: CGRect, on displays: [CGRect]) -> Bool {
        guard valid(frame) else { return false }
        return displays.contains { display in
            guard valid(display) else { return false }
            let overlap = min(frame.maxX, display.maxX) - max(frame.minX, display.minX)
            return overlap >= min(32, frame.width) && frame.minY >= display.minY &&
                frame.minY + min(16, frame.height) <= display.maxY
        }
    }

    public static func plan(from frame: CGRect, x: CGFloat, y: CGFloat, width: CGFloat?, height: CGFloat?,
                            displays: [CGRect]) throws -> Plan {
        let positioned = CGRect(x: x, y: y, width: frame.size.width, height: frame.size.height)
        let target = CGRect(x: x, y: y, width: width ?? frame.size.width, height: height ?? frame.size.height)
        guard valid(frame), valid(positioned), valid(target) else { throw Failure.invalid }
        // A stop or a rejected resize may leave only the position applied.
        guard reachable(positioned, on: displays), reachable(target, on: displays) else { throw Failure.unreachable }
        return Plan(initial: frame, positioned: positioned, target: target)
    }

    /// AX frame readback in the CLI reports whole points. Allow sub-point
    /// rounding without accepting a full point of unexpected displacement.
    public static func matches(_ actual: CGRect, _ expected: CGRect) -> Bool {
        valid(actual) && valid(expected) &&
            abs(actual.minX - expected.minX) < 1 && abs(actual.minY - expected.minY) < 1 &&
            abs(actual.width - expected.width) < 1 && abs(actual.height - expected.height) < 1
    }

    public enum Readback: Equatable { case verified, pending, changed }

    /// WindowServer and AX can publish a committed frame at different
    /// times. Only the exact pre-write geometry can justify another read.
    public static func readback(ax: CGRect, server: CGRect, expected: CGRect, previous: CGRect?) -> Readback {
        let axReady = matches(ax, expected), serverReady = matches(server, expected)
        if axReady && serverReady { return .verified }
        guard let previous, axReady || matches(ax, previous), serverReady || matches(server, previous) else {
            return .changed
        }
        return .pending
    }
}
