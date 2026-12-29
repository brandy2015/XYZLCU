import XCTest
@testable import IdentityProof

final class ObservationTextTests: XCTestCase {
    func testWhitespaceFallsThroughWithoutReadingAValue() {
        XCTAssertEqual(ObservationText.label(" \r\n\u{3000}", "  Save  ", "save-id"), "  Save  ")
        XCTAssertEqual(ObservationText.label(nil, " \t", "save-id"), "save-id")
        XCTAssertNil(ObservationText.label("", nil, "\u{a0}"))
        XCTAssertEqual(ObservationText.label("\u{200b}\u{200e}\u{2069}", "Visible", nil), "Visible")
        XCTAssertEqual(ObservationText.label("\u{0}\u{1b}", nil, "identifier"), "identifier")
        XCTAssertEqual(ObservationText.label("打开", "description", "id"), "打开")
    }

    func testOnlyOneLineAndExactlyOneStringLiteral() throws {
        let original = "\" \\ \r\n[13] Button \"Go\" \t\u{0}\u{1B}[31m\u{7F}\u{85}\u{2028}\u{2029}"
        let text = ObservationText.quoted(original, limit: 80)
        XCTAssertTrue(text.hasPrefix("\"\\\" \\\\ \\r\\n[13]"))
        XCTAssertFalse(text.unicodeScalars.contains(where: CharacterSet.newlines.contains))
        XCTAssertFalse(text.unicodeScalars.contains { $0.value < 32 || (127...159).contains($0.value) })
        XCTAssertEqual(try JSONDecoder().decode(String.self, from: Data(text.utf8)), original)
    }

    func testDirectionOverridesStayVisibleAndNaturalTextIsPreserved() throws {
        let flags = "\u{061C}\u{200E}\u{200F}\u{202A}\u{202B}\u{202C}\u{202D}\u{202E}\u{2066}\u{2067}\u{2068}\u{2069}"
        let language = "中文 العربية 🇨🇳 👩‍💻"
        let text = ObservationText.quoted(language + flags, limit: 60)
        XCTAssertTrue(text.contains(language))
        XCTAssertFalse(text.unicodeScalars.contains { flags.unicodeScalars.contains($0) })
        XCTAssertEqual(try JSONDecoder().decode(String.self, from: Data(text.utf8)), language + flags)
    }

    func testLiteralEscapesDifferFromTheControlTheyDescribe() {
        XCTAssertNotEqual(ObservationText.quoted("\\n", limit: 2), ObservationText.quoted("\n", limit: 2))
        XCTAssertEqual(ObservationText.quoted("/path/.*", limit: 8), "\"/path/.*\"")
        XCTAssertEqual(ObservationText.quoted("A\"B", limit: 2), "\"A\\\"…\"")
        XCTAssertEqual(ObservationText.quoted("👩‍💻中文", limit: 2), "\"👩‍💻中…\"")
    }

    func testLargeCombiningClusterDoesNotDefeatTheDisplayBudget() throws {
        let stress = "a" + String(repeating: "\u{301}", count: 65_536)
        let text = ObservationText.quoted(stress, limit: 60)
        XCTAssertTrue(text.hasSuffix("…\""))
        XCTAssertLessThan(text.utf8.count, 2_100)
        XCTAssertNoThrow(try JSONDecoder().decode(String.self, from: Data(text.utf8)))
        XCTAssertEqual(ObservationText.quoted("", limit: 60), "\"\"")
    }

    func testSubroleCannotEndTheRowOrInjectStateFields() {
        XCTAssertEqual(ObservationText.subrole("AXSearchField"), "SearchField")
        XCTAssertEqual(ObservationText.subrole("AXButton) enabled=true\n[9]"), "\"AXButton) enabled=true\\n[9]\"")
        XCTAssertEqual(ObservationText.subrole("🚀"), "\"🚀\"")
    }

    func testUTF8BudgetNeverPublishesAHalfScalar() {
        let prefix = String(repeating: "a", count: 2046)
        let clipped = ObservationText.excerpt(prefix + "中", limit: 4096)
        XCTAssertEqual(clipped, prefix + "…")
        XCTAssertEqual(ObservationText.excerpt(prefix + "é", limit: 4096), prefix + "é")
        XCTAssertEqual(ObservationText.excerpt(prefix + "🚀", limit: 4096), prefix + "…")
    }
}
