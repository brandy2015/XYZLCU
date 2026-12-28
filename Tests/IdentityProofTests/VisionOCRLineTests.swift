import Foundation
import XCTest
@testable import IdentityProof

final class VisionOCRLineTests: XCTestCase {
    typealias P = VisionOCRPolicy

    func testFastLanguageListNeverDropsEmptyFieldsOrParsesAnUnboundedList() {
        XCTAssertTrue(P.validFastLanguageList("en-US, fr-FR"))
        let tags = Array(repeating: "en-US", count: 64).joined(separator: ",")
        XCTAssertTrue(P.validFastLanguageList(tags))
        XCTAssertTrue(P.validFastLanguageList("en-US" + String(repeating: " ", count: 2043)))
        for invalid in ["", "en-US,", ",en-US", "en-US,,fr-FR", "en-US,  ,fr-FR", tags + ",de-DE",
                        "en-US" + String(repeating: " ", count: 2044), "en-US\n", "en-US,-test"] {
            XCTAssertFalse(P.validFastLanguageList(invalid))
        }
    }

    func testFastLanguagesAreResolvedAgainstThisDevicesAdvertisedSet() {
        let set = ["fr-FR", "en-US", "zh-Hant"]
        XCTAssertEqual(P.fastLanguages(requested: ["en-us", "FR-fr", "en-US"], supported: set), ["en-US", "fr-FR"])
        XCTAssertEqual(P.fastLanguages(requested: ["zh-Hant"], supported: set), ["zh-Hant"])
        for input in [[], ["zh-Hans"], ["en-US", "en-GB"], ["en"], ["invalid-!"]] {
            XCTAssertNil(P.fastLanguages(requested: input, supported: set))
        }
        XCTAssertNil(P.fastLanguages(requested: ["en-US"], supported: []))
    }

    private func block(_ text: String, _ x: Double, _ y: Double = 10, w: Double = 28,
                       h: Double = 16, confidence: Double = 0.97) -> P.Block {
        .init(text: text, confidence: confidence, window: .init(x: x, y: y, w: w, h: h),
              global: .init(x: x - 810.5, y: y + 62.5, w: w, h: h))
    }

    private func text(_ blocks: [P.Block], minConfidence: Double = 0.6) throws -> [String] {
        try P.groupedLines(blocks, minConfidence: minConfidence).map(\.block.text)
    }

    func testUnorderedWordsPreserveSourceOffsetsConfidenceAndTwoCoordinateSystems() throws {
        let input = [block("As…", 54, 11, w: 24, h: 14, confidence: 0.82), block("Save", 18)]
        let lines = try P.groupedLines(input, minConfidence: 0.8)
        XCTAssertEqual(lines.count, 1)
        let line = try XCTUnwrap(lines.first)
        XCTAssertEqual(line.sourceIndices, [1, 0])
        XCTAssertEqual(line.block.text, "Save As…")
        XCTAssertEqual(line.block.confidence, 0.82)
        XCTAssertEqual(line.block.window, .init(x: 18, y: 10, w: 60, h: 16))
        XCTAssertEqual(line.block.global, .init(x: -792.5, y: 72.5, w: 60, h: 16))
        XCTAssertEqual(line.block.window.centerX, 48)
        XCTAssertEqual(line.block.global.centerY, 80.5)
    }

    func testCJKAndPunctuationVersusSpacedWords() throws {
        XCTAssertEqual(try text([block("保存", 1), block("为", 32), block("…", 62)]), ["保存为…"])
        XCTAssertEqual(try text([block("開く", 1), block("。", 32), block("次へ", 62)]), ["開く。次へ"])
        XCTAssertEqual(try text([block("Hello", 1), block(",", 32), block("world", 62)]), ["Hello, world"])
        XCTAssertEqual(try text([block("  Ouvrir ", 1), block(" le ", 32), block("fichier ", 62)]),
                       ["Ouvrir le fichier"])
        XCTAssertEqual(try text([block("Cafe\u{301}", 1), block("menu", 32)]), ["Cafe\u{301} menu"])
        XCTAssertEqual(try text([block("Новый", 1), block("файл", 32)]), ["Новый файл"])
    }

    func testOverlappingAndEquallyCloseBlocksAreNotEvidenceForAMerge() throws {
        XCTAssertEqual(try text([block("A", 1), block("B", 24), block("C", 57)]), ["A", "B", "C"])
        XCTAssertEqual(try text([block("A", 1), block("B", 32), block("C", 32)]), ["A", "B", "C"])
        XCTAssertEqual(try text([block("A", 1, h: 24), block("B", 32, h: 11), block("C", 32, 23, h: 11)]),
                       ["A", "B", "C"])
    }

    func testBelowThresholdBlockIsASeparatorEvenWhenNeighboursWouldOtherwiseJoin() throws {
        let input = [block("Save", 0), block("I", 30, w: 3, confidence: 0.1), block("file", 38)]
        XCTAssertEqual(try text(input), ["Save", "file"])
        XCTAssertEqual(try text(input, minConfidence: 0.1), ["Save I file"])
        XCTAssertEqual(try text([input[0], input[2]]), ["Save file"])
        XCTAssertEqual(try text(input, minConfidence: 1), [])
    }

    func testAdjacentColumnsRowsScaleAndVerticalDriftStaySeparate() throws {
        XCTAssertEqual(try text([block("left", 6), block("right", 72)]), ["left", "right"])
        XCTAssertEqual(try text([block("A", 1), block("B", 36, 37)]), ["A", "B"])
        XCTAssertEqual(try text([block("A", 1), block("B", 36, 9, h: 35)]), ["B", "A"])
        XCTAssertEqual(try text([block("A", 1, 10), block("B", 34, 14), block("C", 67, 18)]),
                       ["A B", "C"])
        let rows = [block("2", 36, 46), block("Test", 0), block("Test", 0, 46), block("1", 36)]
        XCTAssertEqual(try text(rows), ["Test 1", "Test 2"])
    }

    func testUnsupportedDirectionsAndMultilineBlocksRemainIntact() throws {
        for value in ["ملف", "הקובץ", "\u{202E}file", "Save\nAs", "🧪"] {
            XCTAssertEqual(try text([block("A", 1), block(value, 32), block("B", 62)]), ["A", value, "B"])
        }
    }

    func testExactBlockAndByteLimitsAreAcceptedAndOverflowRefusesTheWholeSample() throws {
        let input = (0..<P.maxBlocks).map { block("x", Double($0) * 50) }
        XCTAssertEqual(try text(input).count, P.maxBlocks)
        XCTAssertThrowsError(try text(input + [block("extra", 1)]))
        let limit = String(repeating: "é", count: P.maximumLineBytes / 2)
        XCTAssertEqual(try text([block(limit, 1)]), [limit])
        XCTAssertThrowsError(try text([block(limit, 1), block("!", 50, confidence: 0)]))
        XCTAssertTrue(try text([]).isEmpty)
    }

    func testUnknownGeometryOrMalformedBlocksRefuseInsteadOfSkippingThroughAGap() throws {
        var moved = block("b", 30)
        moved.global.x += 1
        var resized = block("b", 30)
        resized.global.h += 1
        for invalid in [moved, resized, block("", 30), block("\0", 30), block("x", .nan),
                        block("x", 30, h: 0), block("x", 30, w: -1), block("x", .greatestFiniteMagnitude),
                        block("b", 30, confidence: -1), block("b", 30, confidence: .infinity)] {
            XCTAssertThrowsError(try text([block("a", 0), invalid, block("c", 38)])) { error in
                XCTAssertEqual(error as? P.LineFailure, .incomplete)
            }
        }
        XCTAssertThrowsError(try text([], minConfidence: .nan))
        XCTAssertThrowsError(try text([], minConfidence: 1.1))
    }

    func testQueryOnlyReturnsMatchingLinesAndPreservesDuplicateHits() throws {
        let input = [block("Save", 0), block("As", 32), block("Other", 120),
                     block("Save", 0, 40), block("As", 32, 40)]
        func receipt(_ query: String?, _ contains: Bool) throws -> [String: Any] {
            try P.lineReceipt(blocks: input, languages: ["en-US"], privateMode: true, region: nil,
                              minConfidence: 0.5, query: query, contains: contains)
        }
        let result = try receipt("save as", false)
        XCTAssertTrue(JSONSerialization.isValidJSONObject(result))
        XCTAssertEqual(result["count"] as? Int, 2)
        XCTAssertEqual(result["sourceCount"] as? Int, 5)
        XCTAssertEqual(result["schema"] as? String, "xyzlcu-vision-lines-v1")
        XCTAssertEqual(result["readOnly"] as? Bool, true)
        XCTAssertEqual(result["screenshotSentToLLM"] as? Bool, false)
        XCTAssertFalse(String(describing: result).contains("Other"))
        XCTAssertEqual(try receipt("Sav", true)["count"] as? Int, 2)
        XCTAssertEqual(try receipt(nil, false)["count"] as? Int, 3)
        XCTAssertThrowsError(try receipt("Sav", false)) { error in
            XCTAssertEqual(error as? P.Failure, .noMatch)
        }
        XCTAssertThrowsError(try receipt(nil, true))
        for invalid in ["", "  ", "line\nbreak", "a\0", String(repeating: "é", count: 2049)] {
            XCTAssertThrowsError(try receipt(invalid, false)) { error in
                XCTAssertEqual(error as? P.LineFailure, .invalidQuery)
            }
        }
        XCTAssertTrue(P.validLineQuery(String(repeating: "é", count: 2048)))
    }

    func testGroupingDoesNotChangeNormalOCRorAuthorizeAClick() throws {
        let input = [block("Save", 0), block("As", 32)]
        XCTAssertEqual(try text(input), ["Save As"])
        XCTAssertEqual(P.lookup(input, query: "Save As", contains: false, minConfidence: 0.3), .failure(.noMatch))
        XCTAssertEqual(P.uniqueHit(input, query: "Save As", contains: false, minConfidence: 0.3), .failure(.noMatch))
        let ordinary = P.receipt(blocks: input, languages: ["en-US"], privateMode: false, region: nil)
        XCTAssertEqual(ordinary["schema"] as? String, "xyzlcu-vision-ocr-v1")
        XCTAssertEqual(ordinary["count"] as? Int, 2)
        XCTAssertNil(ordinary["joinLines"])
        XCTAssertFalse(String(describing: ordinary).contains("sourceIndices"))
    }
}
