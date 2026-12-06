import XCTest
import CoreGraphics
@testable import IdentityProof

final class ScopedInputActivityTests: XCTestCase {
    typealias S = ScopedInputActivity.Sample
    let region = CGRect(x: 100, y: 100, width: 200, height: 200)
    func sample(_ pid: Int32 = 20, _ x: CGFloat = 0, _ y: CGFloat = 0, _ events: [UInt32] = [1, 2]) -> S {
        .init(frontPID: pid, pointer: CGPoint(x: x, y: y), discreteEvents: events)
    }
    func decide(_ a: S, _ b: S, strict: Bool = false, after: [CGRect]? = nil) -> ScopedInputActivity.Decision {
        ScopedInputActivity.evaluate(before: a, after: b, targetPID: 10,
            beforeBounds: [region], afterBounds: after ?? [region], strict: strict)
    }
    func testUnrelatedPassiveMovementCanProceed() {
        XCTAssertEqual(decide(sample(), sample(20, 10, 10)), .unrelatedPassiveActivity)
        XCTAssertEqual(decide(sample(), sample(30, -20, -10)), .unrelatedPassiveActivity)
        XCTAssertEqual(decide(sample(), sample()), .unchanged)
    }
    func testStrictAndTargetInteractionRemainRefused() {
        XCTAssertEqual(decide(sample(), sample(20, 10, 10), strict: true), .uncertain)
        XCTAssertEqual(decide(sample(10), sample(10, 10, 10)), .uncertain)
        XCTAssertEqual(decide(sample(), sample(10)), .uncertain)
        XCTAssertEqual(decide(sample(), sample(20, 150, 150)), .uncertain)
        XCTAssertEqual(decide(sample(20, 150, 150), sample()), .uncertain)
    }
    func testDiscreteEventAndChangedOrUnknownBoundsRefused() {
        XCTAssertEqual(decide(sample(), sample(20, 0, 0, [2, 2])), .uncertain)
        XCTAssertEqual(decide(sample(20, 0, 0, []), sample(20, 0, 0, [])), .uncertain)
        XCTAssertEqual(decide(sample(), sample(), after: []), .uncertain)
        XCTAssertEqual(decide(sample(), sample(), after: [region.offsetBy(dx: 1, dy: 0)]), .uncertain)
        XCTAssertEqual(decide(sample(), sample(-1)), .uncertain)
    }
}
