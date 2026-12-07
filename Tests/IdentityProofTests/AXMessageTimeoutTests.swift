import XCTest
@testable import IdentityProof

final class AXMessageTimeoutTests: XCTestCase {
    func testBoundedConversion() {
        XCTAssertEqual(AXMessageTimeout.seconds(250), 0.25)
        XCTAssertEqual(AXMessageTimeout.seconds(1000), 1)
        XCTAssertEqual(AXMessageTimeout.seconds(10000), 10)
        for value in [Int.min, -1, 0, 249, 10001, Int.max] {
            XCTAssertNil(AXMessageTimeout.seconds(value))
        }
    }
}
