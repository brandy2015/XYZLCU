import XCTest
@testable import IdentityProof

final class QuickActionPolicyTests: XCTestCase {
    typealias P = QuickActionPolicy

    func testCountdownBoundariesAndExpiry() {
        let start = ContinuousClock.now
        let deadline = start + .seconds(90)
        let samples: [(Duration, String, Int?)] = [
            (.zero, "1:30", 1), (.nanoseconds(1), "1:30", 1),
            (.seconds(30) - .nanoseconds(1), "1:01", 30),
            (.seconds(30), "1:00", 31), (.seconds(31), "0:59", 32),
            (.seconds(89), "0:01", 90), (.seconds(90) - .nanoseconds(1), "0:01", 90),
            (.seconds(90), "0:00", nil), (.seconds(95), "0:00", nil)
        ]
        for (elapsed, label, next) in samples {
            let now = start + elapsed
            let state = P.Countdown(until: deadline, now: now)
            XCTAssertEqual(state.label, label)
            XCTAssertEqual(state.next, next.map { start + .seconds($0) })
        }
    }

    func testCountdownDoesNotAccumulateLateRefreshes() throws {
        let start = ContinuousClock.now
        for (total, delay) in [(90, 34), (90, 12), (90, 0), (20, 60), (20, 999)] {
            let deadline = start + .seconds(total)
            var now = start
            for index in 0..<total {
                let state = P.Countdown(until: deadline, now: now)
                XCTAssertEqual(state.seconds, Int64(total - index))
                let next = try XCTUnwrap(state.next)
                XCTAssertEqual(next, start + .seconds(index + 1))
                XCTAssertGreaterThan(next, now)
                XCTAssertLessThanOrEqual(next, deadline)
                now = next + .milliseconds(delay)
            }
            XCTAssertNil(P.Countdown(until: deadline, now: now).next)
        }
    }

    func testCountdownSkipsPastTicksAfterLongSuspension() {
        let start = ContinuousClock.now
        let deadline = start + .milliseconds(20_750)
        let initial = P.Countdown(until: deadline, now: start)
        XCTAssertEqual(initial.label, "0:21")
        XCTAssertEqual(initial.next, start + .milliseconds(750))
        let resumed = P.Countdown(until: deadline, now: start + .milliseconds(17_950))
        XCTAssertEqual(resumed.label, "0:03")
        XCTAssertEqual(resumed.next, start + .milliseconds(18_750))
        XCTAssertNil(P.Countdown(until: deadline, now: start + .seconds(50)).next)
    }

    func testLongerPreviewAddsOneSecondWithoutChangingStandardDurations() {
        for (practice, base) in [(true, 650), (false, 550)] {
            let normal = P.ButtonPreview.standard.delay(practice: practice)
            XCTAssertEqual(normal, .milliseconds(base))
            XCTAssertEqual(P.ButtonPreview.extended.delay(practice: practice), normal + .seconds(1))
        }
    }

    func testLongerPreviewDoesNotRefreshTheApprovalClock() {
        let start = 100.0
        let stamp = String(start)
        let before = start + P.reviewSeconds - 1.0
        let delay = P.ButtonPreview.extended.delay(practice: false).components
        let after = before + Double(delay.seconds) + Double(delay.attoseconds) / 1.0e18
        XCTAssertTrue(P.permitsReviewStamp(stamp, now: before))
        XCTAssertFalse(P.permitsReviewStamp(stamp, now: after))
        XCTAssertEqual(P.reviewSeconds, 20)
    }

    func testSpokenAndTypedRequests() throws {
        for input in ["请帮我找到「导出」", "导出在哪里？", "给我指一下导出", "导出", "定位 导出。"] {
            let result = try P.parse(input)
            XCTAssertEqual(result.map(\.label), ["导出"])
            XCTAssertFalse(result[0].wantsPress)
        }
        for input in ["点击一下「保存」", "请帮我点击保存。", "点一下 保存", "Click 保存", "Please press 保存"] {
            let result = try P.parse(input)
            XCTAssertEqual(result.map(\.label), ["保存"])
            XCTAssertTrue(result[0].wantsPress)
        }
    }

    func testMultipleStepsStaySeparateAndQuotedLabelsAreLiteral() throws {
        let steps = try P.parse("点击「添加」，然后找到“发送”，再按下「归零」")
        XCTAssertEqual(steps.map(\.label), ["添加", "发送", "归零"])
        XCTAssertEqual(steps.map(\.wantsPress), [true, false, true])
        XCTAssertEqual(try P.parse("Show me \"If then else\", then click Reset").map(\.label), ["If then else", "Reset"])
        XCTAssertEqual(try P.parse("「查找；然后复制？」")[0].label, "查找；然后复制？")
        let traditional = try P.parse("請幫我點擊「加一」，然後點擊「歸零」。")
        XCTAssertEqual(traditional.map(\.label), ["加一", "歸零"])
        XCTAssertTrue(traditional.allSatisfy(\.wantsPress))
    }

    func testDictationSeparatorsAndSentencePunctuation() throws {
        let samples = [
            ("请帮我点击加一，然后点击归零。", ["加一", "归零"]),
            ("点击 加一， 然后 点击 归零", ["加一", "归零"]),
            ("点「加一」，再点「归零」", ["加一", "归零"]),
            ("請幫我 點 「加一」 ,　再 點「歸零」！", ["加一", "歸零"]),
            ("點擊 加一，  然後 點擊 歸零。", ["加一", "歸零"]),
            ("Click Add one, then click Reset.", ["Add one", "Reset"]),
            ("Please click Add one ,  THEN  press Reset!", ["Add one", "Reset"]),
            ("Click “Add one” then click “Reset”", ["Add one", "Reset"]),
            ("帮我点一下「保存」按钮", ["保存"]),
            ("幫我點一下 『儲存』 按鈕。", ["儲存"])
        ]
        for (input, labels) in samples {
            XCTAssertEqual(try P.parse(input), labels.map { P.Step(label: $0, wantsPress: true) }, input)
        }
    }

    func testOnlyAnExplicitVerbRequestsAnExactPress() throws {
        for label in ["保存", "保存按钮", "點心", "点赞", "Clickable", "Pressure"] {
            XCTAssertEqual(try P.parse(label), [.init(label: label, wantsPress: false)])
        }
        let window = try XCTUnwrap(P.Window(pid: 2, id: 7))
        for label in ["点击保存", "列出按钮", "不要点击， 然后 点击！", "Don't  click, then click Save.", "保存按钮", "Open..."] {
            let literal = "「\(label)」"
            XCTAssertFalse(P.asksForButtons(literal))
            XCTAssertEqual(try P.parse(literal), [.init(label: label, wantsPress: false)])
            let result = try P.parse("点\(literal)按钮。")
            XCTAssertEqual(result, [.init(label: label, wantsPress: true)])
            let step = try XCTUnwrap(result.first)
            XCTAssertEqual(P.lookup(step, in: window, allowOCR: false),
                           ["locate", "--background", "--pid", "2", "--window-id", "7",
                            "--text", label, "--exact", "--ax-only"])
        }
    }

    func testListShortcutIsAWholeReadOnlyRequest() throws {
        for input in ["有哪些 按钮 ？", " 请 帮我 列出 按钮。 ", "可以 点 什么？", "請幫我 列出 按鈕 ！",
                      "哪些 能 點?", "Please  show buttons.", "LIST　BUTTONS !", "What  can I click?"] {
            XCTAssertTrue(P.asksForButtons(input), input)
        }
        for input in ["", "「列出按钮」", "请别列出按钮", "ShowButtons", "show buttons then click Save",
                      "点击列出按钮", "list\nbuttons", "列出\u{2028}按钮", String(repeating: " ", count: 2048) + "列出按钮"] {
            XCTAssertFalse(P.asksForButtons(input), input)
        }
        let window = try XCTUnwrap(P.Window(pid: 2, id: 7))
        XCTAssertEqual(P.maxButtons, 8)
        XCTAssertTrue(P.listButtons.listsButtons)
        XCTAssertFalse(P.listButtons.wantsPress)
        XCTAssertEqual(P.lookup(P.listButtons, in: window, allowOCR: true),
                       ["locate", "--background", "--pid", "2", "--window-id", "7", "--buttons", "--ax-only"])
    }

    func testNegationAndAmbiguousCommandsCannotQueueAPress() throws {
        for input in ["请不要点击保存", "請勿點擊儲存", "Don't click Save", "Never press Reset"] {
            XCTAssertFalse(try P.parse(input).contains(where: \.wantsPress), input)
        }
        for input in ["不要点击加一，然后点击归零。", "請勿點擊加一，然後點擊歸零", "别再点击保存，然后点击删除",
                      "請別再點擊加一，然後點擊歸零", "Click Add one, then don’t click Reset.",
                      "Do not click Add one, then click Reset.", "点击「保存」「删除」", "点「保存」或「删除」",
                      "点「保存」按钮按钮", "点击保存，点击删除", "Click Save, Reset", "点击 加一， 然后 ", "Click Save, then"] {
            XCTAssertThrowsError(try P.parse(input), input)
        }
    }

    func testBoundedMultiStepInputAndSpacing() throws {
        let gap = String(repeating: " ", count: 1700)
        XCTAssertEqual(try P.parse("Click Add  one,\(gap)then click Reset.").map(\.label), ["Add  one", "Reset"])
        let six = Array(repeating: "点「保存」", count: P.maxSteps).joined(separator: "， 然后 ")
        XCTAssertEqual(try P.parse(six).count, P.maxSteps)
        XCTAssertThrowsError(try P.parse(six + "， 再点「保存」")) { XCTAssertEqual($0 as? P.Failure, .tooMany) }
        XCTAssertThrowsError(try P.parse(gap + gap + "Click Reset.")) { XCTAssertEqual($0 as? P.Failure, .invalid) }
    }

    func testRejectInvalidTextAndCommandLikeInput() {
        for input in [" ", "--no-lock", "点一下--allow-global", "点击", "点击「", "“”", "a；；b",
                      "a\nb", "a\u{0}b", "a\u{202e}b", "a;b;c;d;e;f;g", String(repeating: "a", count: 513)] {
            XCTAssertThrowsError(try P.parse(input), input)
        }
    }

    func testNoPressBeforeReviewAndNoImplicitOCR() throws {
        let window = try XCTUnwrap(P.Window(pid: 2, id: 7))
        let step = try XCTUnwrap(P.parse("点击「保存」").first)
        XCTAssertEqual(P.lookup(step, in: window, allowOCR: false),
                       ["locate", "--background", "--pid", "2", "--window-id", "7", "--text", "保存", "--exact", "--ax-only"])
        XCTAssertFalse(P.lookup(step, in: window, allowOCR: true).contains("--ax-only"))
        XCTAssertNil(P.Window(pid: 0, id: 7))
        XCTAssertNil(P.Window(pid: 1, id: 0))
    }

    func testCrossProcessApprovalExpiryHasStrictBoundary() throws {
        XCTAssertTrue(P.permitsReviewStamp("100.0", now: 100))
        XCTAssertTrue(P.permitsReviewStamp("100.0", now: 119.999))
        for now: Double in [99, 120, 130, .infinity, -.infinity, .nan] {
            XCTAssertFalse(P.permitsReviewStamp("100.0", now: now))
        }
        for raw in [nil, "", "0.0", "-1.0", " 100.0", "100.00", "1e2", "+100.0", "nan", "inf",
                    "0x64", "100.0\u{0}", String(repeating: "1", count: 33)] {
            XCTAssertFalse(P.permitsReviewStamp(raw, now: 101), raw ?? "missing")
        }
        #if os(macOS)
        let first = P.continuousSeconds
        XCTAssertGreaterThan(first, 0)
        XCTAssertTrue(P.permitsReviewStamp(String(first), now: P.continuousSeconds))
        #endif
    }

    func testApprovalCannotOutliveTheFirstMatch() throws {
        let window = try XCTUnwrap(P.Window(pid: 2, id: 9))
        let match = String(repeating: "a", count: 64)
        let last = try XCTUnwrap(P.Review(window: window, label: "Save", match: match, started: 114))
        let limited = try last.limited(to: 100)
        XCTAssertEqual(limited.label, last.label)
        XCTAssertEqual(limited.match, last.match)
        XCTAssertEqual(limited.window, window)
        XCTAssertNoThrow(try limited.check(window: window, now: 119.99))
        XCTAssertNoThrow(try last.check(window: window, now: 120))
        XCTAssertThrowsError(try limited.check(window: window, now: 120))
        for t: Double in [-1, 115, .nan, .infinity] {
            XCTAssertThrowsError(try last.limited(to: t))
        }
    }

    func testReviewBoundToWindowAndTime() throws {
        let window = try XCTUnwrap(P.Window(pid: 2, id: 7))
        let digest = String(repeating: "ab", count: 32)
        let review = try XCTUnwrap(P.Review(window: window, label: "Save", match: digest, started: 10))
        XCTAssertEqual(try P.press(review, in: window, now: 10),
                       ["locate-click", "--background", "--pid", "2", "--window-id", "7", "--text", "Save",
                        "--exact", "--ax-only", "--expect-match", digest])
        for now in [9, 30, .infinity, .nan] { XCTAssertThrowsError(try P.press(review, in: window, now: now)) }
        XCTAssertThrowsError(try P.press(review, in: XCTUnwrap(P.Window(pid: 2, id: 9)), now: 12))
        XCTAssertThrowsError(try P.press(review, in: XCTUnwrap(P.Window(pid: 3, id: 7)), now: 12))
        for text in ["--background", "a\nb", "Save ", ""] {
            XCTAssertNil(P.Review(window: window, label: text, match: digest, started: 10))
        }
        for value in ["", "x", String(repeating: "x", count: 64), digest + "a"] {
            XCTAssertNil(P.Review(window: window, label: "Save", match: value, started: 10))
        }
    }
}

extension QuickActionPolicyTests {
    func testStepProgressDistinguishesCurrentFromRetained() throws {
        let planning = try XCTUnwrap(P.StepProgress(current: 1, total: 2))
        XCTAssertEqual(planning.markers, [.current, .remaining])
        let running = try XCTUnwrap(P.StepProgress(current: 2, total: 2))
        XCTAssertEqual(running.markers, [.past, .current])
        let paused = try XCTUnwrap(P.StepProgress(retained: 1, total: 2))
        XCTAssertEqual(paused.markers, [.past, .remaining])
        XCTAssertNil(paused.current)
        XCTAssertEqual(paused.past, running.past)
        let stopped = try XCTUnwrap(P.StepProgress(retained: 2, total: 4))
        XCTAssertEqual(stopped.markers, [.past, .past, .remaining, .remaining])
        let complete = try XCTUnwrap(P.StepProgress(retained: 2, total: 2))
        XCTAssertEqual(complete.markers, [.past, .past])
    }

    func testStepProgressCoversAllBoundedPlanLengths() throws {
        for total in 1...P.maxSteps {
            for index in 1...total {
                let row = try XCTUnwrap(P.StepProgress(current: index, total: total))
                XCTAssertEqual(row.markers.count, total)
                XCTAssertEqual(row.markers.filter { $0 == .current }.count, 1)
                XCTAssertEqual(row.markers[index - 1], .current)
                XCTAssertEqual(row.markers.filter { $0 == .remaining }.count, total - index)
                XCTAssertEqual(row.markers.filter { $0 == .past }.count, index - 1)
            }
            for done in 0...total {
                let row = try XCTUnwrap(P.StepProgress(retained: done, total: total))
                XCTAssertEqual(row.markers.count, total)
                XCTAssertFalse(row.markers.contains(.current))
                XCTAssertEqual(row.markers.filter { $0 == .past }.count, done)
                XCTAssertEqual(row.markers.filter { $0 == .remaining }.count, total - done)
            }
        }
    }

    func testStepProgressRefusesUnknownOrImpossibleNumbers() {
        for total in [Int.min, -1, 0, P.maxSteps + 1, Int.max] {
            XCTAssertNil(P.StepProgress(current: 1, total: total))
            XCTAssertNil(P.StepProgress(retained: 0, total: total))
        }
        for index in [Int.min, -1, 4, Int.max] {
            XCTAssertNil(P.StepProgress(current: index, total: 3))
            XCTAssertNil(P.StepProgress(retained: index, total: 3))
        }
        XCTAssertNil(P.StepProgress(current: 0, total: 3))
        XCTAssertNotNil(P.StepProgress(retained: 0, total: 3))
    }
}
