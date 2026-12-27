import XCTest
@testable import IdentityProof

final class QuickWindowSearchTests: XCTestCase {
    private typealias Choice = QuickActionPolicy.WindowChoice

    private func row(_ id: UInt32, _ owner: String, _ title: String?, pid: Int32 = 301) throws -> Choice {
        let window = try XCTUnwrap(QuickActionPolicy.Window(pid: pid, id: id))
        return try XCTUnwrap(Choice(window: window, owner: owner, title: title))
    }

    func testNameAndTitleTermsAreLocalANDMatchesInOriginalOrder() throws {
        let list = try Choice.List([
            row(91, "Notes", "Résumé 2026"), row(9, "Book", "Notes 2025"),
            row(17, "Notes", "Meeting"), row(10, "写作", "项目 2026")
        ])
        XCTAssertEqual(list.filter("  ")?.rows.map(\.window.id), [91, 9, 17, 10])
        XCTAssertNil(list.filter(" ")?.highlight)
        XCTAssertEqual(list.filter("notes")?.rows.map(\.window.id), [91, 9, 17])
        XCTAssertNil(list.filter("notes")?.highlight)
        XCTAssertEqual(list.filter("2026 ＮＯＴＥＳ resume")?.rows.map(\.window.id), [91])
        XCTAssertEqual(list.filter("项目  写作")?.highlight, 0)
        XCTAssertEqual(list.filter("2026 Book")?.rows.count, 0)
    }

    func testExactNumberNeverComesFromApplicationTitleOrSubstring() throws {
        let list = try Choice.List([row(121, "Text", "窗口 #12"), row(12, "Editor", "文稿"),
                                    row(.max, "应用", "项目")])
        XCTAssertEqual(list.filter("#12")?.rows.map(\.window.id), [12])
        XCTAssertEqual(list.filter("editor #12")?.highlight, 0)
        XCTAssertEqual(list.filter("Text #12")?.rows.count, 0)
        XCTAssertEqual(list.filter("#1")?.rows.count, 0)
        XCTAssertEqual(list.filter("#4294967295")?.rows.first?.window.id, UInt32.max)
        for invalid in ["#", "#0012", "#+12", "#-12", "# 12", "#0", "#１２", "＃12",
                        "#4294967296", "#12 #12", "#12 #121", "#12x", "#12\n"] {
            XCTAssertNil(list.filter(invalid), invalid)
        }
    }

    func testDuplicateTitlesAreDistinctAndUnavailableTitleIsNotInvented() throws {
        let list = try Choice.List([row(8, "文本", "项目"), row(7, "文本", "项目", pid: 304),
                                    row(44, "文本", nil)])
        XCTAssertNil(list.filter("项目")?.highlight)
        XCTAssertEqual(list.filter("项目")?.rows.map(\.window.pid), [301, 304])
        XCTAssertEqual(list.filter("文本")?.rows.count, 3)
        XCTAssertEqual(list.filter("#44")?.rows.first?.title, "")
        XCTAssertEqual(list.filter("项目 #44")?.rows.count, 0)
        XCTAssertEqual(list.filter("#7")?.rows.first?.window.pid, 304)
    }

    func testDuplicateNumbersAreExcludedFromTheEntireSample() throws {
        let list = try Choice.List([row(8, "One", "A"), row(7, "Two", "B"),
                                    row(8, "Three", "C", pid: 303), row(8, "One", "A")])
        XCTAssertTrue(list.partial)
        XCTAssertEqual(list.choices.map(\.window.id), [7])
        XCTAssertTrue(list.filter("#8")?.rows.isEmpty == true)
        XCTAssertNil(list.filter("Two")?.highlight)
        XCTAssertEqual(list.filter("#7")?.highlight, 0)
    }

    func testIncompleteSourceAndClippedTextNeedExplicitSelection() throws {
        let one = try row(1, "Notes", nil)
        XCTAssertNil(Choice.List([one]).filter("")?.highlight)
        XCTAssertNil(Choice.List([one], partial: true).filter("Note")?.highlight)
        let long = try row(2, "Writer", String(repeating: "问", count: 500) + "hidden")
        XCTAssertTrue(long.clipped)
        XCTAssertLessThanOrEqual(long.title.count, 120)
        let list = Choice.List([long])
        XCTAssertNil(list.filter("Writer")?.highlight)
        XCTAssertEqual(list.filter("hidden")?.rows.count, 0)
        XCTAssertEqual(list.filter("#2")?.highlight, 0)
    }

    func testBoundedWindowSample() throws {
        let rows = try (1...513).map { try row(UInt32($0), "Owner", "name-\($0)") }
        let list = Choice.List(rows)
        XCTAssertEqual(list.choices.count, 512)
        XCTAssertTrue(list.partial)
        XCTAssertNil(list.filter("name-512")?.highlight)
        XCTAssertEqual(list.filter("#513")?.rows.count, 0)
        XCTAssertEqual(list.filter("#512")?.rows.first?.window.id, 512)
        XCTAssertFalse(Choice.List(Array(rows.prefix(512))).partial)
    }

    func testControlCharactersAndOversizedInputCannotCreateAMatch() throws {
        let value = try row(7, "App\t \nName", "abc\u{202e}View\r\n  2\u{0000}")
        XCTAssertEqual(value.owner, "App Name")
        XCTAssertEqual(value.title, "abc View 2")
        XCTAssertNil(Choice(window: value.window, owner: "\n\u{202e}", title: nil))
        let list = Choice.List([value])
        for raw in ["App\u{2067}", "\u{200b}", "View\u{0}", "App\tName", "a b c d e f g h i",
                    String(repeating: "界", count: 86), String(repeating: "x", count: 257)] {
            XCTAssertNil(list.filter(raw))
        }
        XCTAssertNotNil(list.filter(String(repeating: "x", count: 256)))
        XCTAssertNotNil(list.filter("a b c d e f g h"))
        XCTAssertNotNil(list.filter(String(repeating: "界", count: 85)))
    }
}
