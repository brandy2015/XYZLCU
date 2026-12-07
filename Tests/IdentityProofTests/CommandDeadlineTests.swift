import XCTest
@testable import IdentityProof

final class CommandDeadlineTests: XCTestCase {
    func testLocalAndInheritedDeadlines() throws {
        let local = try XCTUnwrap(CommandDeadline.make(now: 1_000, timeout: 200))
        XCTAssertEqual(local.milliseconds, 1_200)
        XCTAssertEqual(local.remaining(at: 1_100), 100)
        XCTAssertTrue(local.expired(at: 1_200))
        XCTAssertTrue(local.expired(at: 1_201))
        XCTAssertEqual(CommandDeadline.make(now: 1_000, timeout: 200, inherited: 1_050)?.milliseconds, 1_050)
        XCTAssertEqual(CommandDeadline.make(now: 1_000, timeout: 200, inherited: 1_500)?.milliseconds, 1_200)
        XCTAssertTrue(try XCTUnwrap(CommandDeadline.make(now: 1_000, timeout: 200, inherited: 999)).expired(at: 1_000))
    }

    func testInvalidAndOverflowingClockInput() {
        XCTAssertNil(CommandDeadline.make(now: -1, timeout: 100))
        XCTAssertNil(CommandDeadline.make(now: 0, timeout: 99))
        XCTAssertNil(CommandDeadline.make(now: 0, timeout: 120_001))
        XCTAssertNil(CommandDeadline.make(now: Int64.max, timeout: 100))
        XCTAssertEqual(CommandDeadline(milliseconds: Int64.min).remaining(at: 0), 0)
    }
}
