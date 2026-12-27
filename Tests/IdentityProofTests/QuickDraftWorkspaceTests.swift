#if os(macOS)
import XCTest
@testable import IdentityProof

final class QuickDraftWorkspaceTests: XCTestCase {
    private typealias History = QuickCodexDraft.History
    private typealias Workspace = QuickCodexDraft.Workspace

    private func source(_ text: String, saved: Bool = false) throws -> History {
        var result = History()
        try result.open(QuickTextSource(text: text), saved: saved)
        return result
    }

    func testNewDraftAndBackKeepsExactSourceSelectionSaveFlagsAndRequest() throws {
        var workspace = Workspace()
        var original = try source("\u{feff}é\r\ntest\t\n", saved: true)
        try original.append("e\u{301}\n", basedOn: 0)
        try original.append("third\n", basedOn: 1)
        XCTAssertTrue(original.markSaved(2))
        XCTAssertTrue(original.select(0))
        let pending = "  还没提交 🧩  "
        let blank = try workspace.switchTo(nil, keeping: original, request: pending)
        XCTAssertTrue(blank.isEmpty)
        XCTAssertEqual(workspace.active, 2)
        XCTAssertEqual(workspace.summaries, [.init(slot: 1, versions: 3, unsaved: true)])
        XCTAssertTrue(workspace.hasUnsaved)
        let restored = try workspace.switchTo(1, keeping: blank.history, request: blank.request)
        XCTAssertEqual(workspace.active, 1)
        XCTAssertTrue(workspace.isEmpty)
        XCTAssertEqual(restored.history.selection, 0)
        XCTAssertEqual(restored.history.versions.map(\.saved), [true, false, true])
        XCTAssertEqual(restored.history.versions.map { Array($0.text.utf8) },
                       original.versions.map { Array($0.text.utf8) })
        XCTAssertEqual(restored.history.selected?.source, original.selected?.source)
        XCTAssertEqual(Array(restored.request.utf8), Array(pending.utf8))
    }

    func testFullStoreNeverEvictsAndCanStillExchangeEveryDraft() throws {
        var workspace = Workspace()
        XCTAssertEqual(Workspace.limit, 5)
        var active = try source("1")
        for slot in 2...Workspace.limit {
            XCTAssertTrue(workspace.canStart)
            _ = try workspace.switchTo(nil, keeping: active, request: "")
            active = try source(String(slot))
        }
        let before = workspace.summaries
        XCTAssertFalse(workspace.canStart)
        XCTAssertThrowsError(try workspace.switchTo(nil, keeping: active, request: "")) {
            XCTAssertEqual($0 as? Workspace.Failure, .full)
        }
        XCTAssertEqual(before, workspace.summaries)
        XCTAssertEqual(workspace.active, 5)
        for slot in [3, 1, 5, 4, 2, 3] {
            active = try workspace.switchTo(slot, keeping: active, request: "").history
            XCTAssertEqual(active.selected?.text, String(slot))
            XCTAssertEqual(workspace.active, slot)
            XCTAssertEqual(workspace.summaries.count, 4)
            XCTAssertFalse(workspace.canStart)
        }
        // Close only the current draft, then recover a free slot.
        let reopened = try workspace.switchTo(5, keeping: History(), request: "")
        XCTAssertEqual(reopened.history.selected?.text, "5")
        XCTAssertTrue(workspace.canStart)
        XCTAssertFalse(workspace.summaries.contains { $0.slot == 3 })
        _ = try workspace.switchTo(nil, keeping: reopened.history, request: "")
        XCTAssertEqual(workspace.active, 3)
    }

    func testMissingCurrentOrInvalidSlotAndEmptyNewAreAtomic() throws {
        var workspace = Workspace()
        XCTAssertThrowsError(try workspace.switchTo(nil, keeping: History(), request: "")) {
            XCTAssertEqual($0 as? Workspace.Failure, .empty)
        }
        _ = try workspace.switchTo(nil, keeping: source("file", saved: true), request: "")
        XCTAssertFalse(workspace.hasUnsaved)
        for slot in [Int.min, 0, 2, 3, 4, 5, Int.max] {
            XCTAssertThrowsError(try workspace.switchTo(slot, keeping: source("different"), request: "kept")) {
                XCTAssertEqual($0 as? Workspace.Failure, .missing)
            }
            XCTAssertEqual(workspace.active, 2)
            XCTAssertEqual(workspace.summaries, [.init(slot: 1, versions: 1, unsaved: false)])
        }
        let restored = try workspace.switchTo(1, keeping: History(), request: "pending")
        XCTAssertEqual(restored.history.selected?.text, "file")
        XCTAssertTrue(workspace.hasUnsaved)
        XCTAssertEqual(workspace.summaries, [.init(slot: 2, versions: 0, unsaved: true)])
    }

    func testUTF8BudgetAppliesBeforeAnyMoveIncludingTextOnlyInput() throws {
        var workspace = Workspace()
        let exact = String(repeating: "🧩", count: Workspace.requestLimit / 4)
        XCTAssertEqual(exact.utf8.count, 2048)
        _ = try workspace.switchTo(nil, keeping: History(), request: exact)
        for target in [nil, 1] as [Int?] {
            XCTAssertThrowsError(try workspace.switchTo(target, keeping: History(), request: exact + "a")) {
                XCTAssertEqual($0 as? Workspace.Failure, .longRequest)
            }
            XCTAssertEqual(workspace.active, 2)
            XCTAssertEqual(workspace.summaries, [.init(slot: 1, versions: 0, unsaved: true)])
        }
        let previous = try workspace.switchTo(1, keeping: History(), request: "")
        XCTAssertEqual(previous.request, exact)
        XCTAssertTrue(previous.hasUnsaved)
        XCTAssertTrue(previous.history.versions.isEmpty)
    }

    func testPartialWorkAndSameTitleDraftRemainIndependent() throws {
        var workspace = Workspace()
        var run = try QuickCodexDraft.WritingRun(goal: "备忘", source: nil)
        XCTAssertTrue(try run.acceptPlan(Data(#"{"supported":true,"title":"备忘","sections":["已做","待做"]}"#.utf8)))
        XCTAssertTrue(try run.acceptItem(Data(#"{"supported":true,"document":"第一份"}"#.utf8), at: 0))
        let copy = try History().staging(run, basedOn: nil)
        _ = try workspace.switchTo(nil, keeping: copy, request: "")
        let second = try source("备忘\n\n第二份")
        var first = try workspace.switchTo(1, keeping: second, request: "").history
        XCTAssertEqual(first.selected?.partialProgress, "1/2")
        XCTAssertEqual(first.selected?.text, copy.selected?.text)
        XCTAssertTrue(first.markSaved(0))
        let other = try workspace.switchTo(2, keeping: first, request: "")
        XCTAssertEqual(other.history.versions, second.versions)
        XCTAssertTrue(other.hasUnsaved)
        XCTAssertFalse(workspace.hasUnsaved)
        XCTAssertTrue(copy.hasUnsaved)
    }

    func testTwentyVersionsPerDraftSurviveRepeatedSwitches() throws {
        var workspace = Workspace()
        func fullHistory(_ n: Int) throws -> History {
            var history = History()
            for version in 0..<History.limit { try history.append("\(n)-\(version)\n", basedOn: history.selection) }
            XCTAssertFalse(history.hasRoom)
            XCTAssertTrue(history.select(n))
            return history
        }
        for slot in 1..<Workspace.limit {
            _ = try workspace.switchTo(nil, keeping: fullHistory(slot), request: "")
        }
        var current = try fullHistory(Workspace.limit)
        for index in 0..<100 {
            let slot = 1 + index % Workspace.limit
            current = try workspace.switchTo(slot, keeping: current, request: "").history
            XCTAssertFalse(current.hasRoom)
            XCTAssertEqual(current.selection, slot)
            XCTAssertEqual(current.selected?.text, "\(slot)-\(slot)\n")
        }
    }
}
#endif
