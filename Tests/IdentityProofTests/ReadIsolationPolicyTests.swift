import XCTest
@testable import IdentityProof

final class ReadIsolationPolicyTests: XCTestCase {
    func testRestrictedReadGrammar() {
        XCTAssertTrue(ReadIsolationPolicy.accepts(["wait-text", "target"]))
        XCTAssertTrue(ReadIsolationPolicy.accepts(["wait-text", "--pid", "42", "text", "--timeout", "0", "--gone"]))
        XCTAssertTrue(ReadIsolationPolicy.accepts(["wait-text", "app", "text", "--window", "title"]))
        for argv in [
            ["press", "text"], ["run", "wait-text foo"], ["batch", "foo"],
            ["wait-text", "--no-lock", "foo"], ["wait-text", "--consumer", "foo"],
            ["wait-text", "--delay", "1", "foo"], ["wait-text", "--pid", "--gone"],
            ["wait-text", "foo", "--gone", "--gone"], ["wait-text", "--", "foo"],
            ["wait-text", "a", "b", "c"], ["wait-text", String(repeating: "a", count: 16_385)]
        ] {
            XCTAssertFalse(ReadIsolationPolicy.accepts(argv), "\(argv.prefix(2))")
        }
    }

    func testBudgetBoundaries() {
        XCTAssertEqual(ReadIsolationPolicy.milliseconds("100"), 100)
        XCTAssertEqual(ReadIsolationPolicy.milliseconds("10000"), 10_000)
        for raw in ["0", "99", "10001", "nan", "1.5", "999999999999999999999999"] {
            XCTAssertNil(ReadIsolationPolicy.milliseconds(raw))
        }
    }
}
