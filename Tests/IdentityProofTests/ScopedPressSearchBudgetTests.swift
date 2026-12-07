import XCTest
@testable import IdentityProof

final class ScopedPressSearchBudgetTests: XCTestCase {
    func testNodeLimit() {
        XCTAssertTrue(ScopedPressSearchBudget.validNodeLimit(1))
        XCTAssertTrue(ScopedPressSearchBudget.validNodeLimit(12_000))
        for value in [Int.min, 0, 12_001, Int.max] {
            XCTAssertFalse(ScopedPressSearchBudget.validNodeLimit(value))
        }
    }

    func testChildAdmissionRefusesInsteadOfTruncating() {
        XCTAssertTrue(ScopedPressSearchBudget.permitsChildren(2048, remaining: 2048))
        XCTAssertTrue(ScopedPressSearchBudget.permitsChildren(0, remaining: 0))
        XCTAssertFalse(ScopedPressSearchBudget.permitsChildren(2049, remaining: 12000))
        XCTAssertFalse(ScopedPressSearchBudget.permitsChildren(2, remaining: 1))
        XCTAssertFalse(ScopedPressSearchBudget.permitsChildren(-1, remaining: 100))
    }

    func testLabelLookaheadLimits() {
        XCTAssertTrue(ScopedPressSearchBudget.permitsChildren(100, remaining: 100, width: 100))
        XCTAssertFalse(ScopedPressSearchBudget.permitsChildren(101, remaining: 1000, width: 100))
        XCTAssertFalse(ScopedPressSearchBudget.permitsChildren(1, remaining: 0, width: 100))
    }
}
