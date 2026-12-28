import XCTest
@testable import IdentityProof

final class ObservationDeltaTests: XCTestCase {
    func testEverySmallEditScriptWithRepeatedRowsReconstructsExactly() throws {
        let samples = (0...5).flatMap { length in
            (0..<(1 << length)).map { mask in (0..<length).map { (mask >> $0) & 1 } }
        }
        for old in samples {
            for current in samples {
                let changes = try XCTUnwrap(ObservationDelta.hunks(from: old, to: current))
                var output = old
                for edit in changes.reversed() {
                    XCTAssertFalse(edit.inserted.isEmpty && edit.removed.isEmpty)
                    output.replaceSubrange(edit.removed, with: current[edit.inserted])
                }
                XCTAssertEqual(current, output)
                XCTAssertEqual(changes.isEmpty, current == old)
            }
        }
    }

    func testDisjointChangesOmitRemovedRowsAndUntouchedMiddle() throws {
        let after = ["α", "same", "new", "middle", "β", "tail"]
        let hunks = try XCTUnwrap(ObservationDelta.hunks(from: ["private", "same", "middle", "other", "tail"], to: after))
        XCTAssertEqual(hunks.map(\.removed), [0..<1, 2..<2, 3..<4])
        XCTAssertEqual(hunks.map(\.inserted), [0..<1, 2..<3, 4..<5])
        let data = try JSONSerialization.data(withJSONObject: hunks.map { try XCTUnwrap($0.object(in: after)) })
        let payload = String(decoding: data, as: UTF8.self)
        for value in ["private", "middle", "other", "tail"] { XCTAssertFalse(payload.contains(value)) }
    }

    func testReplacementRangeMustBelongToSuppliedRows() throws {
        let edit = try XCTUnwrap(ObservationDelta.hunks(from: ["a"], to: ["a", "b"])?.first)
        XCTAssertNil(edit.object(in: ["a"]))
        XCTAssertEqual(edit.object(in: ["a", "b"])?["insert"] as? [String], ["b"])
    }

    func testUTF8ByteChangesDoNotCollapseEquivalentVisibleStrings() throws {
        let old = [Data("e\u{301}".utf8)], new = [Data("é".utf8)]
        XCTAssertEqual(try XCTUnwrap(ObservationDelta.hunks(from: old, to: new)).count, 1)
    }

    func testRefuseOversizeInputsAndFragmentedPatches() throws {
        let old = Array(0..<300)
        XCTAssertNil(ObservationDelta.hunks(from: old + [301], to: old))
        XCTAssertNil(ObservationDelta.hunks(from: old, to: old + [301]))
        let changed = old.map { $0.isMultiple(of: 2) ? -$0 - 1 : $0 }
        XCTAssertNil(ObservationDelta.hunks(from: old, to: changed))
        let all = try XCTUnwrap(ObservationDelta.hunks(from: old, to: Array(300..<600)))
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all.first?.removed, 0..<300)
        XCTAssertEqual(all.first?.inserted, 0..<300)
    }

    func testWireBudgetCountsBothArraysAndRejectsNonSavings() {
        let cap = ObservationDelta.maximumBytes
        XCTAssertTrue(ObservationDelta.fits(lineHunks: 7, elementHunks: 5, bytes: cap, fullBytes: cap + 1))
        XCTAssertFalse(ObservationDelta.fits(lineHunks: 7, elementHunks: 6, bytes: cap, fullBytes: cap + 1))
        XCTAssertFalse(ObservationDelta.fits(lineHunks: 1, elementHunks: 1, bytes: cap + 1, fullBytes: cap + 2))
        XCTAssertFalse(ObservationDelta.fits(lineHunks: 0, elementHunks: 0, bytes: 100, fullBytes: 100))
        XCTAssertFalse(ObservationDelta.fits(lineHunks: Int.max, elementHunks: Int.max, bytes: -1, fullBytes: 1))
    }
}
