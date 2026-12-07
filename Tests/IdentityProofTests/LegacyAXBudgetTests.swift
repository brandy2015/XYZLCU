import XCTest
@testable import IdentityProof

final class LegacyAXBudgetTests: XCTestCase {
    func testIntegerBoundaryAndMalformedInputs() {
        XCTAssertEqual(LegacyAXBudget.positiveInt("1", maximum: 20_000), 1)
        XCTAssertEqual(LegacyAXBudget.positiveInt("20000", maximum: 20_000), 20_000)
        for value in ["0", "-1", "20001", "1.5", "nan", "inf", "999999999999999999999999"] {
            XCTAssertNil(LegacyAXBudget.positiveInt(value, maximum: 20_000))
        }
        XCTAssertTrue(LegacyAXBudget.validFindLimit(20_000))
        XCTAssertFalse(LegacyAXBudget.validFindLimit(20_001))
    }

    func testMenuPathDepthWidthAndByteBudgets() {
        XCTAssertTrue(LegacyAXBudget.validMenuPath([["Edit", "编辑"], ["Undo", "撤销"]]))
        XCTAssertFalse(LegacyAXBudget.validMenuPath([]))
        XCTAssertFalse(LegacyAXBudget.validMenuPath([[]]))
        XCTAssertFalse(LegacyAXBudget.validMenuPath([[""]]))
        XCTAssertFalse(LegacyAXBudget.validMenuPath(Array(repeating: ["Item"], count: 33)))
        XCTAssertFalse(LegacyAXBudget.validMenuPath([Array(repeating: "Item", count: 33)]))
        XCTAssertTrue(LegacyAXBudget.validMenuPath([[String(repeating: "a", count: 8192)]]))
        XCTAssertFalse(LegacyAXBudget.validMenuPath([[String(repeating: "中", count: 2731)]]))
    }
}
