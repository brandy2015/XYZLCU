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

    func testAdditionalReadGrammars() {
        for argv in [
            ["find", "--role", "AXButton", "--all", "--limit", "2"],
            ["find", "--pid", "42", "--title", "text"],
            ["value"], ["value", "--role", "AXTextField"], ["value", "--id", "field"],
            ["wait", "--role", "AXButton", "--gone", "--timeout", "0"]
        ] { XCTAssertTrue(ReadIsolationPolicy.accepts(argv), "\(argv)") }
        for argv in [
            ["find", "--menu", "--title", "File"], ["find"],
            ["value", "--ref", "1"], ["value", "--title", "x", "--id", "y"],
            ["wait", "1000"], ["wait", "--gone"],
            ["find", "--pid", "42", "--app", "x", "--title", "y"],
            ["find", "--pid", "42", "x", "--role", "AXButton"],
            ["find", "--title", "x\u{0}--no-lock"],
            ["wait-text", "x", "--window", "a", "--window-title", "b"]
        ] { XCTAssertFalse(ReadIsolationPolicy.accepts(argv), "\(argv)") }
    }

    func testBudgetBoundaries() {
        XCTAssertEqual(ReadIsolationPolicy.milliseconds("100"), 100)
        XCTAssertEqual(ReadIsolationPolicy.milliseconds("10000"), 10_000)
        for raw in ["0", "99", "10001", "nan", "1.5", "999999999999999999999999"] {
            XCTAssertNil(ReadIsolationPolicy.milliseconds(raw))
        }
    }
}
