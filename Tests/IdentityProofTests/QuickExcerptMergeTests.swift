#if os(macOS)
import XCTest
@testable import IdentityProof

final class QuickExcerptMergeTests: XCTestCase {
    typealias Draft = QuickCodexDraft
    typealias Workspace = Draft.Workspace

    private func original(_ text: String) throws -> Draft.History {
        var history = Draft.History()
        try history.open(QuickTextSource(text: text))
        return history
    }

    private func sample(_ text: String, _ fragment: String, _ reply: String) throws -> (Workspace, Draft.History) {
        var history = try original(text)
        try history.setWritingStyle(Draft.WritingStyle("original-only"))
        var workspace = Workspace()
        let span = try XCTUnwrap(text.range(of: fragment, options: [.backwards, .literal]))
        var excerpt = try workspace.startExcerpt(NSRange(span, in: text), keeping: history, request: "parent-only").history
        try excerpt.append(reply + "\n", basedOn: 0)
        return (workspace, excerpt)
    }

    func testOnlyChosenOccurrenceAndNoFormatNewline() throws {
        let fragment = "青松 👩🏽‍💻"
        let text = "\u{feff}" + fragment + "\r\nCafe\u{301}\t" + fragment + "。"
        var (workspace, excerpt) = try sample(text, fragment, "更新")
        try excerpt.setWritingStyle(Draft.WritingStyle("excerpt-only"))
        let review = try workspace.reviewExcerpt(keeping: excerpt)
        XCTAssertEqual(review.parentSlot, 1)
        XCTAssertEqual(review.originalIndex, 0)
        XCTAssertEqual(review.nextIndex, 1)
        XCTAssertEqual(workspace.active, 2)
        XCTAssertTrue(review.before.utf8.elementsEqual(text.utf8))
        XCTAssertTrue(review.after.utf8.elementsEqual(("\u{feff}" + fragment + "\r\nCafe\u{301}\t更新。").utf8))
        XCTAssertEqual((review.before as NSString).substring(with: review.oldRange), fragment)
        XCTAssertEqual((review.after as NSString).substring(with: review.newRange), "更新")
        let merged = try workspace.mergeExcerpt(review, keeping: excerpt, request: "keep-this")
        XCTAssertEqual(workspace.active, 1)
        XCTAssertEqual(merged.history.versions.count, 2)
        XCTAssertEqual(merged.history.selection, 1)
        XCTAssertTrue(merged.history.versions[0].saved)
        XCTAssertTrue(merged.history.versions[0].text.utf8.elementsEqual(text.utf8))
        let newest = try XCTUnwrap(merged.history.selected)
        XCTAssertFalse(newest.saved)
        XCTAssertFalse(merged.history.showingOriginal)
        XCTAssertTrue(newest.text.utf8.elementsEqual(review.after.utf8))
        XCTAssertEqual(merged.request, "parent-only")
        XCTAssertEqual(merged.history.writingStyle?.text, "original-only")
        let restored = try workspace.switchTo(2, keeping: merged.history, request: merged.request)
        XCTAssertEqual(restored.request, "keep-this")
        XCTAssertEqual(restored.history.writingStyle?.text, "excerpt-only")
        XCTAssertEqual(restored.history.versions, excerpt.versions)
        XCTAssertThrowsError(try workspace.mergeExcerpt(review, keeping: restored.history, request: ""))
        XCTAssertEqual(workspace.active, 2)
    }

    func testSurroundingWhitespaceBOMAndLineEndingsRemainExact() throws {
        for eol in ["\r\n", "\n", "\r"] {
            let text = "\u{feff}\t  Title" + eol + " two " + eol + "\t"
            let (workspace, excerpt) = try sample(text, text, "One\nTwo")
            let review = try workspace.reviewExcerpt(keeping: excerpt)
            XCTAssertTrue(review.after.utf8.elementsEqual(("\u{feff}\t  One" + eol + "Two " + eol + "\t").utf8))
        }
    }

    func testReopenedSlotOrAnotherVersionRevokesOldReview() throws {
        for replacement in 0...2 {
            var (workspace, excerpt) = try sample("A-B-C", "B", "later")
            let review = try workspace.reviewExcerpt(keeping: excerpt)
            let originalDoc = try workspace.switchTo(1, keeping: excerpt, request: "")
            var history = originalDoc.history
            switch replacement {
            case 0: history = try original("A-B-C")
            case 1:
                try history.append("Another\n", basedOn: 0)
                XCTAssertTrue(history.select(0))
            default: history = Draft.History()
            }
            excerpt = try workspace.switchTo(2, keeping: history, request: "").history
            XCTAssertThrowsError(try workspace.mergeExcerpt(review, keeping: excerpt, request: "")) { error in
                XCTAssertEqual(error as? Workspace.ReviewFailure, .changed)
            }
            XCTAssertEqual(workspace.active, 2)
        }
    }

    func testNoPartialCommitForChangedExcerptOrOverlongUnsentRequest() throws {
        var (workspace, excerpt) = try sample("A-B-C", "B", "later")
        let review = try workspace.reviewExcerpt(keeping: excerpt)
        let before = workspace.summaries
        XCTAssertThrowsError(try workspace.mergeExcerpt(review, keeping: excerpt,
                                                       request: String(repeating: "a", count: Workspace.requestLimit + 1)))
        XCTAssertTrue(excerpt.select(0))
        XCTAssertFalse(excerpt.canReviewExcerpt)
        XCTAssertThrowsError(try workspace.mergeExcerpt(review, keeping: excerpt, request: ""))
        XCTAssertTrue(excerpt.select(1))
        try excerpt.append("later\n", basedOn: 1)
        XCTAssertThrowsError(try workspace.mergeExcerpt(review, keeping: excerpt, request: ""))
        XCTAssertEqual(workspace.active, 2)
        XCTAssertEqual(before, workspace.summaries)
        let fresh = try workspace.reviewExcerpt(keeping: excerpt)
        let updated = try workspace.mergeExcerpt(fresh, keeping: excerpt, request: "")
        XCTAssertEqual(updated.history.selected?.text, "A-later-C")
    }

    func testParentAtLimitDoesNotLoseAStoredVersion() throws {
        var history = try original("material")
        for i in 1..<Draft.History.limit { try history.append("version \(i)\n", basedOn: i - 1) }
        var workspace = Workspace()
        var excerpt = try workspace.startExcerpt(NSRange(location: 0, length: 7), keeping: history, request: "").history
        try excerpt.append("part\n", basedOn: 0)
        XCTAssertThrowsError(try workspace.reviewExcerpt(keeping: excerpt)) { error in
            XCTAssertEqual(error as? Workspace.ReviewFailure, .limit)
        }
        let parent = try workspace.switchTo(1, keeping: excerpt, request: "")
        XCTAssertEqual(parent.history.versions, history.versions)
    }

    func testOversizeAndGraphemeJoiningRefusedWithoutTruncation() throws {
        let source = "A" + String(repeating: "b", count: QuickTextSource.maximumBytes - 1)
        for (text, replacement, expected) in [(source, "12", Workspace.ReviewFailure.tooLarge),
                                               ("xA!", "\u{301}z", .invalid),
                                               ("A!", "A", .unchanged)] {
            let (workspace, excerpt) = try sample(text, "A", replacement)
            XCTAssertThrowsError(try workspace.reviewExcerpt(keeping: excerpt)) { error in
                XCTAssertEqual(error as? Workspace.ReviewFailure, expected)
            }
            XCTAssertEqual(workspace.active, 2)
        }
    }

    func testGeneratedParentMayExceedImportLimitButMustRemainRevisable() throws {
        var parent = Draft.History()
        let original = String(repeating: "a", count: QuickTextSource.maximumBytes + 1) + "Title\n"
        try parent.append(original, basedOn: nil)
        var workspace = Workspace()
        var excerpt = try workspace.startExcerpt(NSRange(location: original.utf16.count - 6, length: 5),
                                                keeping: parent, request: "").history
        try excerpt.append("New\n", basedOn: 0)
        let review = try workspace.reviewExcerpt(keeping: excerpt)
        let next = try workspace.mergeExcerpt(review, keeping: excerpt, request: "")
        let selected = try XCTUnwrap(next.history.selected)
        XCTAssertNil(selected.source)
        XCTAssertTrue(selected.text.hasSuffix("aNew\n"))
        XCTAssertNoThrow(try Draft.revisionPrompt(goal: "shorten", document: selected.text))
    }

    func testPartialResultsCannotCompleteAnotherDocument() throws {
        let text = "first\nsecond"
        let history = try original(text)
        var workspace = Workspace()
        let excerpt = try workspace.startExcerpt(NSRange(location: 0, length: 5), keeping: history, request: "").history
        var run = try Draft.WritingRun(goal: "two", source: "first")
        XCTAssertTrue(try run.acceptPlan(Data(#"{"supported":true,"title":"备忘","sections":["已做","待做"]}"#.utf8)))
        XCTAssertTrue(try run.acceptItem(Data(#"{"supported":true,"document":"第一份"}"#.utf8), at: 0))
        let partial = try excerpt.staging(run, basedOn: 0)
        XCTAssertFalse(partial.canReviewExcerpt)
        XCTAssertThrowsError(try workspace.reviewExcerpt(keeping: partial))
        var nested = try workspace.startExcerpt(NSRange(location: 0, length: 2), keeping: partial, request: "").history
        try nested.append("done\n", basedOn: 0)
        XCTAssertThrowsError(try workspace.reviewExcerpt(keeping: nested))
        XCTAssertEqual(workspace.active, 3)
    }

    func testCompactOriginAndExplicitBranchKeepUnselectedVersionsIntact() throws {
        var history = try original("start")
        try history.append("original draft\n", basedOn: 0)
        try history.append("another version\n", basedOn: 1)
        XCTAssertTrue(history.select(1))
        var workspace = Workspace()
        let range = NSRange(location: 0, length: 8)
        var excerpt = try workspace.startExcerpt(range, keeping: history, request: "use later").history
        XCTAssertTrue(excerpt.showingOriginal)
        XCTAssertFalse(excerpt.canReviewExcerpt)
        try excerpt.append("new\n", basedOn: 0)
        let review = try workspace.reviewExcerpt(keeping: excerpt)
        XCTAssertEqual(review.originalIndex, 1)
        XCTAssertEqual(review.nextIndex, 3)
        let merged = try workspace.mergeExcerpt(review, keeping: excerpt, request: "")
        XCTAssertEqual(merged.history.versions.map(\.text), ["start", "original draft\n", "another version\n", "new draft\n"])
        XCTAssertEqual(merged.history.selection, 3)
        XCTAssertFalse(merged.history.showingOriginal)
        XCTAssertEqual(merged.request, "use later")
    }
}
#endif
