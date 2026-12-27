import XCTest
@testable import IdentityProof

final class QuickStepPhraseTests: XCTestCase {
    private typealias Phrase = QuickCodexDraft.StepPhrase

    func testReservedMarkerOnlyAtTheStartOfAnInstruction() {
        for goal in ["写邀请和清单", "请说明分步完成的意义", "「分步完成」写进说明", "不要分步完成，写摘要",
                     "分 步完成，写摘要", "分步 完成，写摘要", "Write in steps, summarize"] {
            XCTAssertEqual(Phrase.parse(goal, marker: "分步完成"), .ordinary)
        }
    }

    func testSeparatorsAndCapitalizationForDictatedRequests() {
        for separator in ["，", ", ", "、", " ", "  ", "：", ": ", "، ", "\u{3000}"] {
            XCTAssertEqual(Phrase.parse(" 分步完成\(separator)邀请和清单 ", marker: "分步完成"), .steps("邀请和清单"))
        }
        XCTAssertEqual(Phrase.parse("WRITE IN STEPS: An agenda, a list", marker: "Write in steps"),
                       .steps("An agenda, a list"))
        XCTAssertEqual(Phrase.parse("على مراحل، اكتب رسالة", marker: "على مراحل"), .steps("اكتب رسالة"))
    }

    func testExactTextStaysIntactAfterTheLocalMarker() {
        let value = "为 Jose\u{301} 写邀请，包含「第一步」与 18:30："
        guard case .steps(let body) = Phrase.parse("分步完成， " + value, marker: "分步完成") else {
            return XCTFail("missing instruction")
        }
        XCTAssertTrue(body.utf8.elementsEqual(value.utf8))
    }

    func testIncompleteOrRepeatedMarkersNeverOptIn() {
        for goal in ["分步完成", "分步完成，", "分步完成  ，：", "分步完成，分步完成，写摘要", "分步完成，？",
                     "分步完成，\u{200b}", "分步完成是什么意思", "分步完成写摘要"] {
            XCTAssertEqual(Phrase.parse(goal, marker: "分步完成"), .malformed)
        }
        XCTAssertEqual(Phrase.parse("write in steps, WRITE IN STEPS, draft", marker: "Write in steps"), .malformed)
        XCTAssertEqual(Phrase.parse("Write in stepsister", marker: "Write in steps"), .malformed)
    }

    func testLengthLimitAppliesBeforeStrippingTheModeWord() {
        let start = "分步完成，"
        let body = String(repeating: "x", count: QuickCodexDraft.Workspace.requestLimit - start.utf8.count)
        XCTAssertEqual(Phrase.parse(start + body, marker: "分步完成"), .steps(body))
        XCTAssertEqual(Phrase.parse(start + body + "!", marker: "分步完成"), .malformed)
        XCTAssertEqual(Phrase.parse("", marker: "分步完成"), .malformed)
        XCTAssertEqual(Phrase.parse(body, marker: ""), .malformed)
        XCTAssertEqual(Phrase.parse(body, marker: "分步完成 "), .malformed)
    }

    func testControlsAndLineBreaksCannotBecomeSeparators() {
        for bad in ["\t", "\r", "\n", "\u{2028}", "\u{202e}", "\u{2066}", "\u{0000}"] {
            XCTAssertEqual(Phrase.parse("分步完成" + bad + "写摘要", marker: "分步完成"), .malformed)
            XCTAssertEqual(Phrase.parse("分步完成，写摘要" + bad, marker: "分步完成"), .malformed)
        }
    }

    func testOnlyTheInstructionReachesTheExistingWritingRun() throws {
        let marker = "分步完成"
        guard case .steps(let goal) = Phrase.parse("分步完成，写邀请和清单", marker: marker) else {
            return XCTFail("missing step request")
        }
        let run = try QuickCodexDraft.WritingRun(goal: goal, source: nil)
        let prompt = try run.planPrompt()
        XCTAssertTrue(prompt.contains("写邀请和清单"))
        XCTAssertFalse(prompt.contains(marker))
        XCTAssertNil(run.source)
        XCTAssertEqual(run.completed, 0)
    }
}
