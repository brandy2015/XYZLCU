import XCTest
@testable import IdentityProof

final class AXTextReadbackTests: XCTestCase {
    func testExactUnicodeAndLineEndings() {
        XCTAssertEqual("\u{00e9}", "e\u{0301}")
        XCTAssertFalse(AXTextReadback.exact("\u{00e9}", "e\u{0301}"))
        XCTAssertFalse(AXTextReadback.exact("one\r\ntwo", "one\ntwo"))
        XCTAssertFalse(AXTextReadback.exact(nil, ""))
        XCTAssertTrue(AXTextReadback.exact("Line one\n第二行 🌐\nLine three", "Line one\n第二行 🌐\nLine three"))
    }

    func testThreeMatchingSamplesRequiredAfterInitialDelay() {
        var reader = AXTextReadback(expected: "next")
        XCTAssertEqual(reader.observe("old"), .pending)
        XCTAssertEqual(reader.observe("next"), .pending)
        XCTAssertEqual(reader.observe("next"), .pending)
        XCTAssertEqual(reader.observe("next"), .verified)
    }

    func testTransientMatchCannotBecomeVerified() {
        var reader = AXTextReadback(expected: "next")
        XCTAssertEqual(reader.observe("next"), .pending)
        XCTAssertEqual(reader.observe("old"), .unstable)
        for _ in 0..<4 { XCTAssertEqual(reader.observe("next"), .unstable) }
    }

    func testUnavailableSampleFailsClosed() {
        var reader = AXTextReadback(expected: "next")
        XCTAssertEqual(reader.observe(nil), .unavailable)
        XCTAssertEqual(reader.observe("next"), .unavailable)
        var afterMatch = AXTextReadback(expected: "next")
        XCTAssertEqual(afterMatch.observe("next"), .pending)
        XCTAssertEqual(afterMatch.observe(nil), .unavailable)
        XCTAssertEqual(afterMatch.observe("next"), .unavailable)
    }
}
