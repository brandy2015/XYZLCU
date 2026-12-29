import XCTest
@testable import IdentityProof

final class WebReadPolicyTests: XCTestCase {
    func testAtLeastThreeSamplesAndQuietPeriod() throws {
        var p = try XCTUnwrap(WebReadPolicy(marker: "Report", stable: 200))
        XCTAssertFalse(p.sample(["Report"], elapsed: 0))
        XCTAssertFalse(p.sample(["Report"], elapsed: 201))
        XCTAssertTrue(p.sample(["Report"], elapsed: 260))
    }

    func testPlaceholderCannotVerifyFinalRows() throws {
        var p = try XCTUnwrap(WebReadPolicy(marker: "Downloads", stable: 200, minimum: 2))
        XCTAssertFalse(p.sample(["Downloads"], elapsed: 0))
        XCTAssertFalse(p.sample(["Downloads", "0"], elapsed: 120))
        XCTAssertFalse(p.sample(["Downloads", "0"], elapsed: 220))
        XCTAssertFalse(p.sample(["Downloads", "42"], elapsed: 340))
        XCTAssertFalse(p.sample(["Downloads", "42"], elapsed: 420))
        XCTAssertTrue(p.sample(["Downloads", "42"], elapsed: 540))
    }

    func testIncompleteReadOrMissingMarkerResetsHistory() throws {
        for gap: [String]? in [nil, [], ["loading"]] {
            var p = try XCTUnwrap(WebReadPolicy(marker: "完成", stable: 100))
            XCTAssertFalse(p.sample(["已完成"], elapsed: 10))
            XCTAssertFalse(p.sample(["已完成"], elapsed: 80))
            XCTAssertFalse(p.sample(gap, elapsed: 100))
            XCTAssertFalse(p.sample(["已完成"], elapsed: 120))
            XCTAssertFalse(p.sample(["已完成"], elapsed: 220))
            XCTAssertTrue(p.sample(["已完成"], elapsed: 280))
        }
    }

    func testReorderedRowsAndUTF8ChangesRestartInterval() throws {
        var p = try XCTUnwrap(WebReadPolicy(marker: "A", stable: 100))
        XCTAssertFalse(p.sample(["A", "é"], elapsed: 0))
        XCTAssertFalse(p.sample(["A", "é"], elapsed: 90))
        XCTAssertFalse(p.sample(["A", "e\u{301}"], elapsed: 180))
        XCTAssertFalse(p.sample(["e\u{301}", "A"], elapsed: 270))
        XCTAssertFalse(p.sample(["e\u{301}", "A"], elapsed: 330))
        XCTAssertTrue(p.sample(["e\u{301}", "A"], elapsed: 380))
    }

    func testDeadlineAndRegressingTimeCannotVerify() throws {
        for end in [-1, 20, 90, 250, 1000] {
            var p = try XCTUnwrap(WebReadPolicy(marker: "A", timeout: 250, stable: 100))
            XCTAssertFalse(p.sample(["A"], elapsed: 0))
            XCTAssertFalse(p.sample(["A"], elapsed: 90))
            XCTAssertFalse(p.sample(["A"], elapsed: end))
        }
    }

    func testBoundsAndLiteralPayload() {
        for marker in ["", "\n", "a\0b", "--no-lock", String(repeating: "字", count: 171)] {
            XCTAssertNil(WebReadPolicy(marker: marker))
        }
        XCTAssertNil(WebReadPolicy(marker: "A", timeout: 12001))
        XCTAssertNil(WebReadPolicy(marker: "A", timeout: 500, stable: 500))
        XCTAssertNil(WebReadPolicy(marker: "A", stable: 99))
        XCTAssertNil(WebReadPolicy(marker: "A", minimum: 0))
        XCTAssertNil(WebReadPolicy(marker: "A", minimum: 1001))
        XCTAssertEqual(WebReadPolicy(marker: ".*")?.matches(["test"]), false)
    }
}
