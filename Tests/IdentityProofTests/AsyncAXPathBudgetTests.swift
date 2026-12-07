import XCTest
@testable import IdentityProof

final class AsyncAXPathBudgetTests: XCTestCase {
    func testWidthAndRemainingBudget() {
        XCTAssertTrue(AsyncAXPathBudget.permitsChildCount(1024, remaining: 1024))
        XCTAssertFalse(AsyncAXPathBudget.permitsChildCount(1025, remaining: 20000))
        XCTAssertFalse(AsyncAXPathBudget.permitsChildCount(2, remaining: 1))
        XCTAssertFalse(AsyncAXPathBudget.permitsChildCount(-1, remaining: 20000))
        XCTAssertTrue(AsyncAXPathBudget.permitsChildCount(0, remaining: 0))
    }

    func testCanonicalPathsAndDepth() {
        XCTAssertEqual(AsyncAXPathBudget.decode(""), [])
        XCTAssertEqual(AsyncAXPathBudget.decode("0,12,1023"), [0, 12, 1023])
        XCTAssertEqual(AsyncAXPathBudget.decode(Array(repeating: "1023", count: 64).joined(separator: ","))?.count, 64)
        XCTAssertNil(AsyncAXPathBudget.decode(Array(repeating: "0", count: 65).joined(separator: ",")))
    }

    func testMalformedAndOversizedIndices() {
        for path in [",", "0,", ",1", "0,,1", "-1", "+1", "01", "1024", " 1", "１", String(repeating: "9", count: 400)] {
            XCTAssertNil(AsyncAXPathBudget.decode(path), path)
        }
    }
}
