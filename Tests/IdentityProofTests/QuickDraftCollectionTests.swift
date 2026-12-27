#if os(macOS)
import XCTest
@testable import IdentityProof

final class QuickDraftCollectionTests: XCTestCase {
    typealias Draft = QuickCodexDraft
    typealias Workspace = Draft.Workspace

    private func source(_ text: String) throws -> Draft.History {
        var history = Draft.History()
        try history.open(QuickTextSource(text: text))
        return history
    }

    private func pair(_ first: String = "One", _ second: String = "Two") throws -> (Workspace, Draft.History) {
        var workspace = Workspace()
        _ = try workspace.switchTo(nil, keeping: source(first), request: "first-only")
        return (workspace, try source(second))
    }

    func testOnlyCheckedVersionsAndNoPrivateInstructionsOrStyle() throws {
        var workspace = Workspace()
        var first = try source("superseded")
        try first.append("Week 1\n", basedOn: 0)
        try first.setWritingStyle(Draft.WritingStyle("old-style"))
        _ = try workspace.switchTo(nil, keeping: first, request: "old-instruction")
        _ = try workspace.switchTo(nil, keeping: source("not-selected"), request: "")
        var current = try source("Week 2")
        try current.setWritingStyle(Draft.WritingStyle("current-style"))
        let rows = workspace.availableMaterials(keeping: current)
        XCTAssertEqual(rows.map(\.slot), [1, 2, 3])
        XCTAssertEqual(rows.map(\.versionNumber), [1, nil, nil])
        let review = try workspace.reviewCollection(rows.filter { $0.slot != 2 }, keeping: current)
        let result = try workspace.startCollection(review, keeping: current, request: "current-instruction")
        let selected = try XCTUnwrap(result.history.selected)
        XCTAssertEqual(selected.text, "Week 1\n\n\n---\n\nWeek 2")
        XCTAssertEqual(result.history.versions.count, 1)
        XCTAssertTrue(result.history.showingOriginal && result.history.hasUnsaved)
        XCTAssertTrue(result.request.isEmpty)
        XCTAssertNil(result.history.writingStyle)
        XCTAssertFalse(result.history.canReviewExcerpt)
        XCTAssertEqual(workspace.active, 4)
        let prompt = try Draft.sourcePrompt(goal: "plan", source: XCTUnwrap(selected.source),
                                             writingStyle: result.history.writingStyle)
        for secret in ["superseded", "not-selected", "old-style", "current-style", "old-instruction", "current-instruction"] {
            XCTAssertFalse(prompt.contains(secret))
        }
        let old = try workspace.switchTo(1, keeping: result.history, request: "")
        XCTAssertEqual(old.request, "old-instruction")
        XCTAssertEqual(old.history.writingStyle, first.writingStyle)
        XCTAssertEqual(old.history.versions, first.versions)
        let original = try workspace.switchTo(3, keeping: old.history, request: old.request)
        XCTAssertEqual(original.request, "current-instruction")
        XCTAssertEqual(original.history.writingStyle, current.writingStyle)
        XCTAssertEqual(original.history.revision, current.revision)
    }

    func testEmptyOrSinglePreviewCannotCreateAndInvalidRowsFailClosed() throws {
        let (initial, current) = try pair()
        var workspace = initial
        let rows = workspace.availableMaterials(keeping: current)
        let single = try workspace.reviewCollection(Array(rows.prefix(1)), keeping: current)
        XCTAssertEqual(single.source.text, "One")
        XCTAssertThrowsError(try workspace.startCollection(single, keeping: current, request: ""))
        let first = try XCTUnwrap(rows.first)
        let forged = Workspace.Material(slot: first.slot, revision: first.revision, index: first.index, hasOriginal: false)
        for bad in [[], [first, first], Array(rows.reversed()), [forged], Array(repeating: first, count: 6)] {
            XCTAssertThrowsError(try workspace.reviewCollection(bad, keeping: current))
        }
        XCTAssertEqual(workspace.active, 2)
        XCTAssertEqual(workspace.summaries.map(\.slot), [1])
        XCTAssertEqual(current.selected?.text, "Two")
    }

    func testExactUTF8AndLeadingMarkersOnly() throws {
        let first = "\u{feff}\t e\u{301} \r\n"
        let second = "\u{feff} \r\n👩🏽‍💻\t"
        let (workspace, current) = try pair(first, second)
        let review = try workspace.reviewCollection(workspace.availableMaterials(keeping: current), keeping: current)
        let expected = "\t e\u{301} \r\n\n\n---\n\n \r\n👩🏽‍💻\t"
        XCTAssertEqual(Data(review.source.text.utf8), Data(expected.utf8))
        XCTAssertEqual(Data(try XCTUnwrap(current.selected?.text).utf8), Data(second.utf8))
    }

    func testCanonicalEquivalenceDoesNotAuthorizeDifferentPreviewBytes() throws {
        let (initial, current) = try pair("é", "同文")
        var workspace = initial
        let review = try workspace.reviewCollection(workspace.availableMaterials(keeping: current), keeping: current)
        let modified = try QuickTextSource(text: review.source.text.decomposedStringWithCanonicalMapping)
        XCTAssertEqual(modified.text, review.source.text)
        XCTAssertNotEqual(Data(modified.text.utf8), Data(review.source.text.utf8))
        let other = Workspace.CollectionReview(materials: review.materials, source: modified)
        XCTAssertThrowsError(try workspace.startCollection(other, keeping: current, request: ""))
        XCTAssertEqual(workspace.active, 2)
        XCTAssertEqual(current.selected?.text, "同文")
    }

    func testChangingSelectionRevisionOrReusingAClosedSlotInvalidatesReview() throws {
        var (workspace, current) = try pair()
        try current.append("Two\n", basedOn: 0)
        let review = try workspace.reviewCollection(workspace.availableMaterials(keeping: current), keeping: current)
        XCTAssertTrue(current.select(0))
        XCTAssertThrowsError(try workspace.startCollection(review, keeping: current, request: ""))
        XCTAssertTrue(current.select(1))
        try current.append("New\n", basedOn: 1)
        XCTAssertTrue(current.select(1))
        XCTAssertThrowsError(try workspace.startCollection(review, keeping: current, request: ""))
        let updated = try workspace.reviewCollection(workspace.availableMaterials(keeping: current), keeping: current)
        _ = try workspace.switchTo(1, keeping: current, request: "")
        let again = try workspace.switchTo(2, keeping: source("One"), request: "")
        XCTAssertThrowsError(try workspace.startCollection(updated, keeping: again.history, request: ""))
        XCTAssertEqual(workspace.active, 2)
    }

    func testByteLimitIncludesDividerAndNeverTruncates() throws {
        let prefix = String(repeating: "a", count: QuickTextSource.maximumBytes - 7 - "周".utf8.count)
        let (workspace, current) = try pair(prefix, "周")
        let review = try workspace.reviewCollection(workspace.availableMaterials(keeping: current), keeping: current)
        XCTAssertEqual(review.source.text.utf8.count, QuickTextSource.maximumBytes)
        let longer = try source("周a")
        XCTAssertThrowsError(try workspace.reviewCollection(workspace.availableMaterials(keeping: longer), keeping: longer)) {
            XCTAssertEqual($0 as? QuickTextSource.Failure, .tooLarge)
        }
    }

    func testFullWorkspaceAndLongPendingInputAreAtomic() throws {
        var (workspace, current) = try pair()
        let initial = try workspace.reviewCollection(workspace.availableMaterials(keeping: current), keeping: current)
        XCTAssertThrowsError(try workspace.startCollection(initial, keeping: current, request: String(repeating: "a", count: 2049))) {
            XCTAssertEqual($0 as? Workspace.Failure, .longRequest)
        }
        XCTAssertEqual(workspace.active, 2)
        for index in 3...5 {
            _ = try workspace.switchTo(nil, keeping: current, request: "")
            current = try source("doc \(index)")
        }
        let before = workspace.summaries
        let review = try workspace.reviewCollection(workspace.availableMaterials(keeping: current), keeping: current)
        XCTAssertThrowsError(try workspace.startCollection(review, keeping: current, request: "keep")) {
            XCTAssertEqual($0 as? Workspace.Failure, .full)
        }
        XCTAssertEqual(workspace.summaries, before)
        XCTAssertEqual(workspace.active, 5)
        let empty = Draft.History()
        let subset = try workspace.reviewCollection(workspace.availableMaterials(keeping: empty), keeping: empty)
        let fresh = try workspace.startCollection(subset, keeping: empty, request: "")
        XCTAssertEqual(workspace.active, 5)
        XCTAssertEqual(workspace.summaries, before)
        XCTAssertTrue(fresh.history.hasUnsaved)
    }

    func testRequestOnlySlotAndPartialResultStayPrivate() throws {
        var (workspace, current) = try pair()
        _ = try workspace.switchTo(nil, keeping: current, request: "")
        _ = try workspace.switchTo(nil, keeping: .init(), request: "unsent")
        var run = try Draft.WritingRun(goal: "two", source: nil)
        XCTAssertTrue(try run.acceptPlan(Data(#"{"supported":true,"title":"备忘","sections":["已做","待做"]}"#.utf8)))
        XCTAssertTrue(try run.acceptItem(Data(#"{"supported":true,"document":"partial"}"#.utf8), at: 0))
        current = try Draft.History().staging(run, basedOn: nil)
        let available = workspace.availableMaterials(keeping: current)
        XCTAssertEqual(available.map(\.slot), [1, 2])
        let review = try workspace.reviewCollection(available, keeping: current)
        let result = try workspace.startCollection(review, keeping: current, request: "keep")
        XCTAssertEqual(result.history.selected?.text, "One\n\n---\n\nTwo")
        let old = try workspace.switchTo(3, keeping: result.history, request: "")
        XCTAssertEqual(old.request, "unsent")
        let kept = try workspace.switchTo(4, keeping: old.history, request: old.request)
        XCTAssertEqual(kept.history.selected?.partialProgress, "1/2")
        XCTAssertEqual(kept.request, "keep")
    }
}
#endif
