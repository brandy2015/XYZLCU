import XCTest
@testable import IdentityProof

final class StrokePathPolicyTests: XCTestCase {
    func testSemicolonWaypointsInterpolate() {
        switch StrokePathPolicy.parsePoints("0,0;10,0;10,10") {
        case .success(let points):
            XCTAssertEqual(points.count, 3)
            switch StrokePathPolicy.plan(points: points, steps: 4, durationMs: 40) {
            case .success(let plan):
                XCTAssertEqual(plan.samples.first, points.first)
                XCTAssertEqual(plan.samples.last?.x ?? -1, 10, accuracy: 0.001)
                XCTAssertEqual(plan.samples.last?.y ?? -1, 10, accuracy: 0.001)
                XCTAssertEqual(plan.samples.count, 5)
            case .failure:
                XCTFail("plan")
            }
        case .failure:
            XCTFail("parse")
        }
    }

    func testJSONWaypointsAndDragPair() {
        switch StrokePathPolicy.parsePoints(#"[{"x":1,"y":2},{"x":3,"y":4}]"#) {
        case .success(let points):
            XCTAssertEqual(points, [.init(x: 1, y: 2), .init(x: 3, y: 4)])
        case .failure:
            XCTFail("json")
        }
        switch StrokePathPolicy.parseDrag(x1: 0, y1: 0, x2: 8, y2: 0) {
        case .success(let points): XCTAssertEqual(points.count, 2)
        case .failure: XCTFail("drag")
        }
        switch StrokePathPolicy.parsePoints("1,2") {
        case .failure(let error): XCTAssertEqual(error, .tooFewPoints)
        case .success: XCTFail("one point")
        }
    }
}
