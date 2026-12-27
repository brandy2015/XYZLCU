import XCTest
@testable import IdentityProof

final class QuickResumePhraseTests: XCTestCase {
    private typealias Phrase = QuickCodexDraft.ResumePhrase
    private let suffix = "继续执行"

    func testIncompleteInputAndOriginalTriggerRemainUnsubmitted() {
        for text in ["", "   ", "保留日期", "短一点，继续", "短一点，开始执行", "resume now"] {
            XCTAssertEqual(Phrase.parse(text, suffix: suffix), .typing)
        }
    }

    func testOnlyOneSeparatedEndingWithActualGuidance() {
        for text in [suffix, "，" + suffix, "不要" + suffix, "——，" + suffix,
                     "好，" + suffix + "吗", "请，" + suffix + "，" + suffix] {
            XCTAssertEqual(Phrase.parse(text, suffix: suffix), .malformed)
        }
        XCTAssertEqual(Phrase.parse("Notes, RESUME NOW.", suffix: "resume now"), .ready("Notes"))
        XCTAssertEqual(Phrase.parse("Notesresume now", suffix: "resume now"), .malformed)
        XCTAssertEqual(Phrase.parse("تذكير، تابع الآن؟", suffix: "تابع الآن"), .ready("تذكير"))
    }

    func testTextStaysExactWhenRemovingTheEnding() {
        let note = "保留 Jose\u{301}、10:30 和 A🧩"
        for separator in ["，", "， ", ",", " ", "　", "。", "、", "، "] {
            guard case .ready(let value) = Phrase.parse(" " + note + separator + suffix + "。", suffix: suffix)
            else { return XCTFail("missing guidance") }
            XCTAssertTrue(value.utf8.elementsEqual(note.utf8))
        }
    }

    func testLengthsAndInvalidTextFailClosed() {
        let limit = String(repeating: "🧩", count: 512)
        XCTAssertEqual(Phrase.parse(limit + " " + suffix, suffix: suffix), .ready(limit))
        for body in [limit + "x", String(repeating: "x", count: 3000), "A\nB", "A\u{0}B", "\u{202E}", "\u{200B}"] {
            XCTAssertEqual(Phrase.parse(body + "，" + suffix, suffix: suffix), .malformed)
        }
        for marker in ["", " ", "xyz ", "x\u{2069}y", String(repeating: "a", count: 129)] {
            XCTAssertEqual(Phrase.parse("Note " + marker, suffix: marker), .malformed)
        }
    }


    func testNegativeInstructionsStayInTheEditor() {
        typealias Ending = QuickCodexDraft.SpokenEnding
        let cases = [
            ("先不要开始执行。", "开始执行"), ("写邀请，先别 开始执行！", "开始执行"),
            ("写邀请，等我说开始执行", "开始执行"), ("请勿开始执行", "开始执行"),
            ("千万别开始执行", "开始执行"), ("不要马上开始执行", "开始执行"),
            ("我還沒說開始執行", "開始執行"), ("暫時別開始執行", "開始執行"),
            ("保留原稿，先別開始執行。", "開始執行"), ("不要，開始執行", "開始執行"),
            ("draft a memo, don't run it now", "run it now"),
            ("Draft it. DON’T RUN IT NOW!", "run it now"),
            ("Do NOT run it now.", "run it now"), ("do not, run it now", "run it now"),
            ("NÃO execute agora", "execute agora"), ("nicht jetzt ausführen", "jetzt ausführen"),
            ("non esegui ora", "esegui ora"), ("no ejecuta ahora", "ejecuta ahora"),
            ("ne pas exécute maintenant", "exécute maintenant"),
            ("не выполни сейчас", "выполни сейчас"), ("لا نفذ الآن", "نفذ الآن"),
            ("まだ実行開始", "実行開始"), ("안 지금 실행", "지금 실행")
        ]
        for (raw, cue) in cases {
            XCTAssertEqual(Ending.inspect(raw, suffix: cue), .held, raw)
            XCTAssertNil(QuickCodexDraft.spokenGoal(raw, suffix: cue), raw)
        }
    }

    func testMalformedOrNonWordPrefixDoesNotArm() {
        for part in ["…", "#?", "。。。", "——", "\u{301}", "\u{FE0F}", "\u{200B}", "\u{202e}"] {
            XCTAssertNil(QuickCodexDraft.spokenGoal(part + "，开始执行", suffix: "开始执行"), part)
        }
        for cue in ["", " 开始执行", "开始执行 ", "\u{202E}X", "a\nb", String(repeating: "a", count: 129)] {
            XCTAssertNil(QuickCodexDraft.spokenGoal("记录 " + cue, suffix: cue))
        }
        XCTAssertNil(QuickCodexDraft.spokenGoal("ملخص لا تنفذ الآن", suffix: "نفذ الآن"))
        XCTAssertNil(QuickCodexDraft.spokenGoal("планвыполни сейчас", suffix: "выполни сейчас"))
    }

    func testNegativeEndingCannotResumeParkedWork() {
        for (raw, cue) in [("先不要，继续执行", "继续执行"), ("保留格式，暂不 继续执行", "继续执行"),
                           ("don’t resume now", "resume now"), ("do not RESUME NOW", "resume now")] {
            XCTAssertEqual(Phrase.parse(raw, suffix: cue), .malformed)
        }
    }

    func testOnlyCheckTheEndingAndPreserveInstructionBytes() {
        for (goal, cue) in [("不要改变类别", "开始执行"), ("先别写正文，列大纲", "开始执行"),
                            ("do not quote Jose\u{301}", "run it now"), ("A 🧩", "run it now"),
                            ("不要再改标题", "继续执行"), ("قرار", "نفذ الآن"), ("会議メモ", "実行開始")] {
            let submitted = QuickCodexDraft.spokenGoal(goal + "，" + cue + "。", suffix: cue)
            XCTAssertEqual(submitted.map { Array($0.utf8) }, Array(goal.utf8))
        }
    }

    func testOriginalSubmissionStillRecognizesUnseparatedChinese() {
        XCTAssertEqual(QuickCodexDraft.spokenGoal("写清单开始执行", suffix: "开始执行"), "写清单")
        XCTAssertEqual(QuickCodexDraft.spokenGoal("write, RUN IT NOW", suffix: "run it now"), "write")
        XCTAssertNil(QuickCodexDraft.spokenGoal("writerun it now", suffix: "run it now"))
        XCTAssertNil(QuickCodexDraft.spokenGoal("A\n开始执行", suffix: "开始执行"))
    }
}
