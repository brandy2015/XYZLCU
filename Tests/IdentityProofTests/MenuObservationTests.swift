import XCTest
@testable import IdentityProof

final class MenuObservationTests: XCTestCase {
    func testLiteralKeepsEverySpellingAndUnicodeByte() {
        let matcher = MenuTitlePolicy.Matcher(["Open", "打开", "Café"], exact: true)
        for title in ["Open", "打开", "Café"] { XCTAssertTrue(matcher.matches(title)) }
        for title in ["open", "Open…", "打开...", " Open", "Open ", "Cafe\u{301}", ""] {
            XCTAssertFalse(matcher.matches(title))
        }
        XCTAssertTrue(MenuTitlePolicy.Matcher(["…"], exact: true).matches("…"))
    }

    func testCompatibilityRetainsBothCandidatesForAmbiguityDetection() {
        let matcher = MenuTitlePolicy.Matcher(["Open", "打开"], exact: false)
        for title in ["Open", " OPEN... ", "open…", "打开…", "打开"] {
            XCTAssertTrue(matcher.matches(title))
        }
        XCTAssertFalse(matcher.matches(""))
        XCTAssertFalse(matcher.matches("Save"))
    }

    func testRejectsSkippedSegmentsAndOversizedOrEmptyAliases() {
        for path in ["", "A>", ">B", "A>>B", "A|>B", "A| |C", "File>...", "A>\nB", "A>B\0C",
                     String(repeating: "x", count: 8193), Array(repeating: "A", count: 33).joined(separator: "|")] {
            XCTAssertNil(MenuTitlePolicy.parse(path, exact: false))
        }
        XCTAssertNil(MenuTitlePolicy.parse("A>|B", exact: true))
        XCTAssertEqual(MenuTitlePolicy.parse(" 文件 |File> 打开… ", exact: false), [["文件", "File"], ["打开…"]])
        XCTAssertEqual(MenuTitlePolicy.parse("文件|File> Open… ", exact: true), [["文件", "File"], [" Open… "]])
    }

    func testOnlySmallSingleCharacterMarksAreExposed() {
        XCTAssertEqual(MenuMarkObservation.fromProvider(""), .unmarked)
        XCTAssertEqual(MenuMarkObservation.fromProvider("✓"), .marked("✓"))
        XCTAssertEqual(MenuMarkObservation.fromProvider("−"), .marked("−"))
        for mark in ["\n", "unexpected", "A" + String(repeating: "\u{301}", count: 20)] {
            XCTAssertEqual(MenuMarkObservation.fromProvider(mark), .unavailable)
        }
    }

    func testBothReadbacksMustAgreeAndBaselineMustBeKnown() {
        let marked = MenuMarkObservation.marked("✓")
        XCTAssertEqual(MenuMarkObservation.unmarked.compare(first: marked, second: marked), .changed)
        XCTAssertEqual(marked.compare(first: .unmarked, second: .unmarked), .changed)
        XCTAssertEqual(marked.compare(first: marked, second: marked), .unchanged)
        XCTAssertEqual(marked.compare(first: .unmarked, second: marked), .unstable)
        XCTAssertEqual(marked.compare(first: .unavailable, second: marked), .unavailable)
        XCTAssertEqual(marked.compare(first: marked, second: .unavailable), .unavailable)
        XCTAssertEqual(MenuMarkObservation.unavailable.compare(first: marked, second: marked), .unavailable)
    }
}
