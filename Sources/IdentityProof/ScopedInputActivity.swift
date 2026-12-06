import Foundation
import CoreGraphics

/// Snapshot-based policy, not proof of the absence of human input.
/// Only passive activity outside a proven, background AX scope may be tolerated.
public enum ScopedInputActivity {
    public struct Sample: Equatable {
        public let frontPID: Int32
        public let pointer: CGPoint
        public let discreteEvents: [UInt32]
        public init(frontPID: Int32, pointer: CGPoint, discreteEvents: [UInt32]) {
            self.frontPID = frontPID
            self.pointer = pointer
            self.discreteEvents = discreteEvents
        }
    }

    public enum Decision: String {
        case unchanged
        case unrelatedPassiveActivity
        case uncertain
    }

    public static func evaluate(before: Sample, after: Sample, targetPID: Int32,
                                beforeBounds: [CGRect], afterBounds: [CGRect],
                                strict: Bool) -> Decision {
        func valid(_ bounds: [CGRect]) -> Bool {
            !bounds.isEmpty && bounds.allSatisfy {
                !$0.isNull && !$0.isInfinite && !$0.isEmpty &&
                [$0.minX, $0.minY, $0.width, $0.height].allSatisfy(\.isFinite)
            }
        }
        guard targetPID > 0, before.frontPID > 0, after.frontPID > 0,
              before.pointer.x.isFinite, before.pointer.y.isFinite,
              after.pointer.x.isFinite, after.pointer.y.isFinite,
              valid(beforeBounds), valid(afterBounds),
              beforeBounds == afterBounds,
              !before.discreteEvents.isEmpty,
              before.discreteEvents == after.discreteEvents else { return .uncertain }
        if before.frontPID == after.frontPID && before.pointer == after.pointer { return .unchanged }
        guard !strict, before.frontPID != targetPID, after.frontPID != targetPID,
              !beforeBounds.contains(where: { $0.contains(before.pointer) || $0.contains(after.pointer) }) else {
            return .uncertain
        }
        return .unrelatedPassiveActivity
    }
}
