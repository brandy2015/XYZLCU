import XCTest
@testable import IdentityProof

final class ObservationNodeBudgetTests: XCTestCase {
    func testDuplicateAndCycleDoNotConsumeBudget() {
        var b = ObservationNodeBudget<Int>(limit: 3)
        XCTAssertEqual(b.admit(1), .admitted)
        XCTAssertEqual(b.admit(2), .admitted)
        XCTAssertEqual(b.admit(1), .duplicate)
        XCTAssertEqual(b.admit(3), .admitted)
        XCTAssertEqual(b.admit(4), .exhausted)
        XCTAssertEqual(b.admit(2), .duplicate)
        XCTAssertEqual(b.count, 3)
        XCTAssertEqual(b.remaining, 0)
    }

    func testWideProviderNeverExceedsScheduledBudget() {
        var b = ObservationNodeBudget<Int>(limit: 2500)
        var admitted = 0
        for i in 0..<100_000 {
            if b.admit(i) == .admitted { admitted += 1 }
        }
        XCTAssertEqual(admitted, 2500)
        XCTAssertEqual(b.count, 2500)
    }
}
