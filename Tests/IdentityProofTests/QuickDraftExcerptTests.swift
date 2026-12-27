#if os(macOS)
import XCTest
@testable import IdentityProof

final class QuickDraftExcerptTests: XCTestCase {
    typealias Draft = QuickCodexDraft

    private func sample(_ text: String) throws -> Draft.History {
        var history = Draft.History()
        try history.open(QuickTextSource(text: text))
        return history
    }

    func testExcerptStartsUnsavedWithoutOriginalContext() throws {
        let fragment = "  青松组 👨‍👧\r\n\tCafe\u{301}  "
        let original = "不要发送-左\n" + fragment + "\n不要发送-右"
        let style = try Draft.WritingStyle("保留在原文的要求")
        var history = try sample(original)
        try history.setWritingStyle(style)
        let start = try XCTUnwrap(original.range(of: fragment))
        var workspace = Draft.Workspace()
        let result = try workspace.startExcerpt(NSRange(start, in: original), keeping: history, request: "保留在原文的任务")
        XCTAssertEqual(workspace.active, 2)
        XCTAssertTrue(result.hasUnsaved)
        XCTAssertEqual(result.history.versions.count, 1)
        XCTAssertEqual(result.history.selection, 0)
        XCTAssertNil(result.history.writingStyle)
        XCTAssertEqual(result.request, "")
        let selected = try XCTUnwrap(result.history.selected)
        let text = try XCTUnwrap(selected.source)
        XCTAssertFalse(selected.saved)
        XCTAssertTrue(selected.text.utf8.elementsEqual(fragment.utf8))
        XCTAssertTrue(text.text.utf8.elementsEqual(fragment.utf8))
        let prompts = try [Draft.sourcePrompt(goal: "按原样概括", source: text),
                           Draft.WritingRun(goal: "列两项", source: text.text).planPrompt()]
        for prompt in prompts {
            XCTAssertFalse(prompt.contains("不要发送"))
            XCTAssertFalse(prompt.contains("保留在原文"))
            XCTAssertFalse(prompt.contains("writing_style"))
        }
        let back = try workspace.switchTo(1, keeping: result.history, request: "")
        XCTAssertEqual(back.request, "保留在原文的任务")
        XCTAssertEqual(back.history.writingStyle, style)
        XCTAssertEqual(back.history.versions, history.versions)
        XCTAssertTrue(workspace.hasUnsaved)
    }

    func testBoundariesRejectPartialClustersAndLineEndings() throws {
        for cluster in ["👩🏽‍💻", "👍🏾", "🇨🇳", "e\u{301}", "क्\u{200D}ष", "𐐀", "\r\n"] {
            let history = try sample("a" + cluster + "b")
            for split in 1..<cluster.utf16.count {
                var workspace = Draft.Workspace()
                for range in [NSRange(location: 0, length: split + 1),
                              NSRange(location: 1 + split, length: cluster.utf16.count - split + 1)] {
                    XCTAssertThrowsError(try workspace.startExcerpt(range, keeping: history, request: ""), "\(cluster) \(range)")
                }
                XCTAssertEqual(workspace.active, 1)
                XCTAssertTrue(workspace.isEmpty)
            }
        }
    }

    func testInvalidAndBlankRangesFailBeforeSwitching() throws {
        let history = try sample("a \n\tb")
        for range in [NSRange(location: -1, length: 1), NSRange(location: 1, length: -1),
                      NSRange(location: 1, length: .max), NSRange(location: NSNotFound, length: 3),
                      NSRange(location: 3, length: 10), NSRange(location: 1, length: 0),
                      NSRange(location: 1, length: 3), NSRange(location: 5, length: 1)] {
            var workspace = Draft.Workspace()
            XCTAssertThrowsError(try workspace.startExcerpt(range, keeping: history, request: "a"))
            XCTAssertEqual(workspace.active, 1)
            XCTAssertTrue(workspace.isEmpty)
        }
        var workspace = Draft.Workspace()
        XCTAssertThrowsError(try workspace.startExcerpt(NSRange(location: 0, length: 1), keeping: .init(), request: "a"))
        XCTAssertTrue(workspace.isEmpty)
    }

    func testByteLimitCountsOnlyExactSelectionFromGeneratedVersion() throws {
        let text = String(repeating: "中", count: QuickTextSource.maximumBytes / 3)
        var history = try sample("旧版")
        try history.append(text + "界\n", basedOn: 0)
        var workspace = Draft.Workspace()
        XCTAssertThrowsError(try workspace.startExcerpt(NSRange(location: 0, length: text.utf16.count + 1),
                                                       keeping: history, request: "")) {
            XCTAssertEqual($0 as? QuickTextSource.Failure, .tooLarge)
        }
        XCTAssertTrue(workspace.isEmpty)
        let next = try workspace.startExcerpt(NSRange(location: 0, length: text.utf16.count), keeping: history, request: "")
        XCTAssertEqual(next.history.selected?.text, text)
        let previous = try workspace.switchTo(1, keeping: next.history, request: "")
        XCTAssertEqual(previous.history.selection, 1)
        XCTAssertEqual(previous.history.versions, history.versions)
    }

    func testFullWorkspaceAndLongRequestAreAtomic() throws {
        let history = try sample("甲乙")
        var workspace = Draft.Workspace()
        let range = NSRange(location: 0, length: 1)
        XCTAssertThrowsError(try workspace.startExcerpt(range, keeping: history, request: String(repeating: "你", count: 683))) {
            XCTAssertEqual($0 as? Draft.Workspace.Failure, .longRequest)
        }
        XCTAssertTrue(workspace.isEmpty)
        for _ in 1..<Draft.Workspace.limit { _ = try workspace.switchTo(nil, keeping: history, request: "") }
        let before = workspace.summaries
        let active = workspace.active
        XCTAssertThrowsError(try workspace.startExcerpt(range, keeping: history, request: "")) {
            XCTAssertEqual($0 as? Draft.Workspace.Failure, .full)
        }
        XCTAssertEqual(workspace.active, active)
        XCTAssertEqual(workspace.summaries, before)
    }
}
#endif
