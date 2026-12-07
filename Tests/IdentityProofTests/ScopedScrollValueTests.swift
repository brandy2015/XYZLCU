import XCTest
@testable import IdentityProof

final class ScopedScrollValueTests: XCTestCase {
    func testClampingAndBoundaryNoChange() {
        XCTAssertEqual(ScopedScrollValue.plan(before: 0.9, low: 0, high: 1, visible: 100, content: 500, delta: -100)?.value, 1)
        XCTAssertEqual(ScopedScrollValue.plan(before: 0, low: 0, high: 1, visible: 100, content: 500, delta: 10)?.value, 0)
    }

    func testFractionAndGeometry() throws {
        let plan = try XCTUnwrap(ScopedScrollValue.plan(before: 0.5, low: 0, high: 1, visible: 100, content: 500, delta: 1))
        XCTAssertEqual(plan.value, 0.4, accuracy: 0.000001)
        let fraction = try XCTUnwrap(ScopedScrollValue.plan(before: 5, low: 0, high: 10, visible: 100, content: 500, delta: -1, fraction: -0.2))
        XCTAssertEqual(fraction.value, 7, accuracy: 0.000001)
    }

    func testRejectsNonfiniteOrInvalidInputs() {
        for delta in [Double.nan, .infinity, -.infinity, .greatestFiniteMagnitude] {
            XCTAssertNil(ScopedScrollValue.plan(before: 0.5, low: 0, high: 1, visible: 100, content: 500, delta: delta))
        }
        XCTAssertNil(ScopedScrollValue.plan(before: 2, low: 0, high: 1, visible: 100, content: 500, delta: 1))
        XCTAssertNil(ScopedScrollValue.plan(before: 0, low: 0, high: 0, visible: 100, content: 500, delta: 1))
        XCTAssertNil(ScopedScrollValue.plan(before: 0.5, low: 0, high: 1, visible: 100, content: 500, delta: 1, fraction: .nan))
    }
}
