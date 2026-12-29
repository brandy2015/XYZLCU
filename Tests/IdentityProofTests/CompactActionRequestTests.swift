import XCTest
@testable import IdentityProof

final class CompactActionRequestTests: XCTestCase {
    func testLegacyPositionalAndExplicitRefCanPress() throws {
        for request in [["#1"], ["--ref", "#1"], ["--action", "press", "#1"]] {
            let result = try XCTUnwrap(CompactActionRequest(request))
            XCTAssertEqual(result.action, "press")
            XCTAssertEqual(result.refRaw, "#1")
            XCTAssertFalse(result.observe)
        }
    }

    func testObserveCannotBecomeAnOptionWhenItIsText() throws {
        let base = ["--ref", "#1", "--action", "set_text"]
        let text = try XCTUnwrap(CompactActionRequest(base + ["--", "--observe", "--ref", "#9"]))
        XCTAssertFalse(text.observe)
        XCTAssertEqual(text.text, "--observe --ref #9")
        let flagged = try XCTUnwrap(CompactActionRequest(["--observe"] + base + ["--text", "--observe"]))
        XCTAssertTrue(flagged.observe)
        XCTAssertEqual(flagged.text, "--observe")
    }

    func testNoActionWithMalformedReferencesMissingValuesOrRepeatedOptions() {
        let cases: [[String]] = [
            [], ["#1", "#2"], ["#1", "--ref", "#2"], ["--ref", "--observe", "#1"],
            ["#1", "--observe", "--observe"], ["--ref", "#1", "--action"],
            ["#1", "--action", "press", "--action", "press"], ["#1", "--extra"],
            ["#1", "--action", "point"], ["#1", "--"], ["#1", "--text", "ignored"],
            ["#1", "--action", "set_text"], ["#1", "--action", "set_text", "--", ""],
            ["#1", "--action", "set_text", "--", "x\0y"],
            ["#1", "--action", "set_text", "--text", "a", "--", "b"]
        ]
        for malformed in cases { XCTAssertNil(CompactActionRequest(malformed), "\(malformed)") }
    }
}
