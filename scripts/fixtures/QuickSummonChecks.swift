import AppKit

/// Synthetic input stays in our own panel. No global shortcut, microphone,
/// real model call, OS permission, third-party target or shared pasteboard.
extension QuickActionFlowFixture {
    private static func openedForSummon(_ choice: Int) async throws -> Controller {
        let panel = try make(choice)
        guard let window = panel.view.window else { throw Failure(reason: "summon window") }
        window.center()
        window.makeKeyAndOrderFront(nil)
        try await wait("initial panel") { window.isKeyWindow }
        panel.collapse()
        panel.summon()
        try await wait("summon key window") { window.isKeyWindow }
        return panel
    }

    private static func enterRequest(_ view: QuickActionView, _ value: String) throws {
        guard let window = view.window, window.isKeyWindow, window.makeFirstResponder(view.input),
              let editor = view.input.currentEditor() as? NSTextView else { throw Failure(reason: "request editor") }
        editor.insertText(value, replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
        try check(editor.string == value, "request not entered")
    }

    private static func keyReturn(_ view: QuickActionView) throws {
        guard let window = view.window, window.makeFirstResponder(view.input),
              let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)
        else { throw Failure(reason: "Return") }
        window.sendEvent(event)
    }

    static func runSummonExpiry(once: Bool = false) async throws {
        let panel = try await once ? onePhraseSample(0) : openedForSummon(0)
        defer { panel.hide() }
        let view = panel.view
        let start = ContinuousClock.now
        try check(view.progress.stringValue == "1:30", "90 second count")
        var labels: [String] = []
        while !view.progress.stringValue.isEmpty {
            let value = view.progress.stringValue
            if labels.last != value { labels.append(value) }
            try check(start.duration(to: .now) < .seconds(96), "phrase never expired")
            try await settle(70)
        }
        let elapsed = start.duration(to: .now)
        let draftHint = view.status.stringValue == L10n.t("codex.draftHint")
        print("CLOCK arm once=\(once) elapsed=\(elapsed) key=\(view.window?.isKeyWindow == true) " +
              "minute=\(labels.contains("1:00")) rolled=\(labels.contains("0:59")) " +
              "final=\(labels.contains("0:01")) samples=\(labels.count) work=\(panel.holdsWork) draftHint=\(draftHint)")
        try check(elapsed >= .seconds(89) && labels.contains("1:00") && labels.contains("0:59") &&
                  labels.contains("0:01") && !panel.holdsWork && view.status.stringValue == L10n.t("codex.draftHint"),
                  "invalid minute, early expiry or active field")
        view.layoutSubtreeIfNeeded()
        if once {
            try check(!view.showsAutomaticProgressHint && !panel.automaticProgressEnabled &&
                      panel.onePhraseOffer != nil, "expired one-shot cue or setting remained")
        }
        try enterRequest(view, "本机超时验证，" + L10n.t("codex.phrase"))
        try await settle(960)
        try check(!panel.hasTask && Planner.requests == 0 && Planner.pending.isEmpty, "late phrase")
        let kind = once ? "one-shot" : "phrase"
        print("PASS \(kind) countdown 1:30, 1:00, 0:59, 0:01, expired after \(elapsed), late text sent no request")
    }

    static func runSummon() async throws {
        let suffix = L10n.t("codex.phrase")
        let armed = L10n.f("codex.armed", suffix)
        let pending = L10n.t("codex.phrasePending")
        let goal = "只写标题"
        let sentence = goal + "，" + suffix + "。"
        do {
            let panel = try await openedForSummon(0)
            defer { panel.hide() }
            let view = panel.view
            try check(view.status.stringValue == armed && view.progress.stringValue == "1:30" &&
                      panel.holdsWork && !panel.hasTask, "empty draft not armed")
            try await wait("clock tick") { view.progress.stringValue == "1:29" }
            panel.summon()
            try check(view.progress.stringValue == "1:29", "repeat reset the countdown")
            for value in ["", suffix, goal + "，" + suffix + "，" + suffix] {
                if !value.isEmpty { try enterRequest(view, value) }
                try keyReturn(view)
                try check(!panel.hasTask && view.status.stringValue == L10n.f("codex.phraseNeeded", suffix) &&
                          view.input.stringValue == value, "empty, isolated or repeated phrase submitted")
            }
            try await settle(950)
            try check(Planner.requests == 0, "invalid request reached planner")
            passed("empty draft counts down once, Return refuses blank, suffix-only and repeated suffix")
            try enterRequest(view, sentence)
            try check(view.status.stringValue == pending, "no pending cue")
            try keyReturn(view)
            let call = try await next()
            try check(view.input.stringValue == goal && !call.prompt.contains(suffix), "Return sent suffix")
            panel.collapse()
            panel.summon()
            try check(panel.hasTask && view.status.stringValue != armed, "active request changed")
            panel.stop()
            call.answer(outline)
            try await settle(980)
            try check(Planner.requests == 1 && !panel.hasTask && view.status.stringValue == L10n.t("quick.stopped"),
                      "late Return timer or reply")
            passed("Return wins once, strips the suffix, preserves an active task, refuses late timer and reply")
        }
        do {
            let panel = try await openedForSummon(0)
            defer { panel.hide() }
            let view = panel.view
            try enterRequest(view, goal)
            try await settle(950)
            try check(!panel.hasTask && view.status.stringValue == armed, "silence submitted")
            try keyReturn(view)
            let call = try await next()
            try check(view.input.stringValue == goal, "plain Return")
            call.answer(outline)
            let body = try await next()
            body.answer(#"{"1":"本周进展","2":"保持沟通"}"#)
            try await wait("draft completion") { !panel.hasTask }
            try check(view.status.stringValue == L10n.t("codex.ready") && !view.versions.isHidden, "draft reply")
            panel.collapse()
            panel.summon()
            try check(view.status.stringValue == L10n.t("codex.ready") && view.progress.stringValue.isEmpty &&
                      view.input.stringValue.isEmpty, "draft rearmed")
            passed("silence waits, manual Return still works, reopening a completed draft never arms")
        }
        do {
            let panel = try await openedForSummon(1)
            defer { panel.hide() }
            let view = panel.view
            try check(view.status.stringValue == armed, "practice not armed")
            try enterRequest(view, "先点加一，再" + suffix)
            try check(view.status.stringValue == pending, "practice pending cue")
            try enterRequest(view, "只加一次")
            try await settle(950)
            try check(!panel.hasTask && view.status.stringValue == armed, "correction did not cancel")
            try enterRequest(view, "只加一次，" + suffix)
            let call = try await next()
            try check(view.input.stringValue == "只加一次" && !call.prompt.contains(suffix), "practice suffix")
            panel.collapse()
            call.answer(increment)
            try await wait("hidden automatic step") { !panel.hasTask }
            try check(view.count.stringValue == "1" && panel.holdsWork, "missing hidden result")
            panel.summon()
            try check(view.status.stringValue == L10n.f("codex.finished", 1) && view.count.stringValue == "1",
                      "receipt lost on summon")
            passed("Practice cancels a corrected phrase and completes one step in the background with a receipt")
        }
        do {
            let panel = try await openedForSummon(0)
            defer { panel.hide() }
            let view = panel.view
            try enterRequest(view, sentence)
            view.window?.cancelOperation(nil)
            try check(view.status.stringValue == L10n.t("codex.draftHint") && panel.holdsWork, "Esc erased the edit")
            panel.collapse()
            panel.summon()
            try await settle(970)
            try check(view.status.stringValue != armed && panel.holdsWork && view.input.currentEditor()?.string == sentence &&
                      !panel.hasTask, "old request rearmed")
            passed("Esc cancels a pending phrase, typed input survives and never arms on reopen")
        }
        do {
            for path in ["toggle", "resign", "collapse", "sleep"] {
                let panel = try await openedForSummon(0)
                defer { panel.hide() }
                let view = panel.view
                try enterRequest(view, sentence)
                try check(view.status.stringValue == pending, "missing cue before " + path)
                switch path {
                case "toggle": panel.cancelSummonedPhrase()
                case "resign": panel.windowDidResignKey(.init(name: NSWindow.didResignKeyNotification, object: view.window))
                case "collapse": panel.collapse(); panel.show()
                default:
                    NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.screensDidSleepNotification, object: nil)
                }
                try await settle(970)
                try check(!panel.hasTask && view.status.stringValue != pending && view.status.stringValue != armed &&
                          view.progress.stringValue.isEmpty && Planner.requests == 4, "sent after " + path)
            }
            passed("opt-out, synthetic focus loss, collapse and display sleep each cancel a pending phrase")
        }
        do {
            let panel = try await openedForSummon(0)
            defer { panel.hide() }
            let view = panel.view
            panel.cancelSummonedPhrase()
            view.spoken.performClick(nil)
            panel.cancelSummonedPhrase()
            try check(view.status.stringValue == armed, "opt-out cancelled manual arming")
            view.spoken.performClick(nil)
            view.itemize.performClick(nil)
            panel.collapse()
            panel.summon()
            try check(view.status.stringValue == L10n.t("codex.itemizeHint") && view.itemize.state == .on,
                      "hidden itemization auto-armed")
            view.itemize.performClick(nil)
            guard let editor = view.input.currentEditor() as? NSTextView else { throw Failure(reason: "input method") }
            editor.setMarkedText("ni", selectedRange: .init(location: 2, length: 0),
                                 replacementRange: NSRange(location: 0, length: 0))
            panel.summon()
            try check(editor.hasMarkedText() && view.status.stringValue != armed, "marked text interrupted")
            editor.unmarkText()
            panel.setCodexMode(false)
            panel.summon()
            try check(view.spoken.isHidden && view.mode.selectedSegment == 0 && !panel.hasTask, "local mode changed")
            passed("manual arm survives opt-out, itemized writing, marked text and local mode remain untouched")
        }
        do {
            let panel = try await openedForSummon(1)
            defer { panel.hide() }
            let view = panel.view
            try enterRequest(view, "标出加一按钮，" + suffix)
            let call = try await next()
            call.answer(#"{"outcome":"plan","steps":[{"kind":"show","target":"A"}]}"#)
            try await wait("visible highlight") { !panel.hasTask }
            panel.collapse()
            panel.summon()
            try check(view.status.stringValue == L10n.f("codex.followHint", L10n.t("codex.followCommand")) &&
                      view.input.stringValue.isEmpty && view.count.stringValue == "0", "highlight rearmed")
            passed("a recent highlight with a blank input preserves the follow-up without arming")
        }
        try check(Planner.pending.isEmpty && Planner.requests == 5, "unexpected planner work")
        print("RESULT \(passed) summon scenarios, \(Planner.requests) synthetic requests, no global shortcut or CLI")
    }
}

/// The same AppKit input path drives manual Return and automatic one-shot
/// submission. Only simulated model replies and this process's text are used.
extension QuickActionFlowFixture {
    static func runSpokenSteps() async throws {
        let marker = L10n.t("codex.itemize")
        let suffix = L10n.t("codex.phrase")
        let pending = L10n.t("codex.stepPending")
        let goal = "写一份邀请和一份清单"
        let phrase = marker + "，" + goal + "，" + suffix + "。"
        let request = QuickCodexDraft.WritingRun.planSchema()
        let one = #"{"supported":true,"document":"周三来开会。"}"#
        let two = #"{"supported":true,"document":"带上记录。"}"#
        let prefix = "周会\n\n总结\n周三来开会。\n"

        do {
            let panel = try await openedForSummon(0)
            defer { panel.hide() }
            let view = panel.view
            try check(view.displayedPlaceholder == QuickActionView.spokenStepExample &&
                      view.spoken.toolTip?.contains(L10n.t("codex.itemizeHint")) == true, "missing armed example")
            var events = [QuickTaskActivity?]()
            panel.onTaskChanged = { events.append($0) }
            let start = ContinuousClock.now
            try enterRequest(view, phrase)
            try check(view.status.stringValue == pending && view.itemize.state == .off &&
                      !panel.hasTask && view.progress.stringValue == "0:02", "no cost reminder")
            try await wait("last second") { view.progress.stringValue == "0:01" || panel.hasTask }
            try check(!panel.hasTask && Planner.requests == 0 && start.duration(to: .now) >= .milliseconds(990),
                      "ordinary phrase timer ran")
            let plan = try await next()
            let run = try QuickCodexDraft.WritingRun(goal: goal, source: nil)
            let exact = try run.planPrompt()
            try check(start.duration(to: .now) >= .milliseconds(1980) && plan.prompt == exact &&
                      plan.schema == request && view.itemize.state == .off && view.itemize.isHidden &&
                      view.input.stringValue == goal && view.submitted.text.string == goal, "step phrase not consumed once")
            passed("blank voice example, cost notice and two-second delay, only the exact task reached the step planner")
            panel.collapse()
            plan.answer(outline)
            let first = try await next()
            try check(!panel.isVisible && events.last == .some(.running(1, 2)), "missing hidden first item")
            first.answer(one)
            let second = try await next()
            let document = view.taskCard.subviews.compactMap { ($0 as? NSScrollView)?.documentView as? NSTextView }.first
            let firstVisible = events.last == .some(.running(2, 2)) && !panel.isVisible &&
                document?.enclosingScrollView?.isHidden == false && document?.string == prefix
            panel.stop()
            second.answer(two)
            try check(firstVisible, "missing first result")
            try await settle(150)
            try check(!panel.hasTask && view.versions.numberOfItems == 1 && !view.save.isHidden &&
                      view.taskCard.showsDocument(prefix) && Planner.requests == 3 &&
                      events.last == .some(.partial(1, 2, stopped: true)), "late item changed stopped result")
            passed("hidden progress moved from 1/2 to 2/2, stop kept the first item and rejected the late second item")
        }
        do {
            let panel = try await openedForSummon(0)
            defer { panel.hide() }
            let view = panel.view
            try enterRequest(view, phrase)
            try keyReturn(view)
            let call = try await next()
            try check(call.schema == request && view.input.stringValue == goal && !call.prompt.contains(marker) &&
                      !call.prompt.contains(suffix), "early Return used a different request")
            panel.stop()
            call.answer(outline)
            try await settle(2130)
            try check(Planner.requests == 4 && !panel.hasTask && view.versions.isHidden &&
                      view.itemize.state == .off && view.progress.stringValue.isEmpty, "Return left pending work")
            passed("Return won the timer race once, stopped plan and original timer could not start work")
        }
        do {
            let panel = try await openedForSummon(0)
            defer { panel.hide() }
            let view = panel.view
            try enterRequest(view, phrase)
            view.window?.cancelOperation(nil)
            try await settle(2120)
            try check(Planner.requests == 4 && !panel.hasTask && view.itemize.state == .off &&
                      view.displayedPlaceholder == L10n.t("codex.draftExample") &&
                      view.input.currentEditor()?.string == phrase, "Escape discarded input or remained armed")
            passed("Escape during the cost reminder preserved the full input, cleared the timer and restored the example")
        }
        do {
            let panel = try await openedForSummon(0)
            defer { panel.hide() }
            let view = panel.view
            try enterRequest(view, phrase)
            try await settle(100)
            let edited = "请解释分步完成是什么意思"
            try enterRequest(view, edited + "，" + suffix)
            try check(view.status.stringValue == L10n.t("codex.phrasePending") &&
                      view.progress.stringValue.hasPrefix("1:"), "ordinary correction became a trigger")
            let normal = try await next()
            let regular = try QuickCodexDraft.outlineSchema()
            try check(normal.schema == regular && normal.prompt.contains(edited), "correction changed ordinary task")
            panel.stop()
            normal.answer(outline)
            try await settle(1400)
            try check(!panel.hasTask && Planner.requests == 5 && view.itemize.state == .off, "stale mode timer")
            passed("a correction containing the marker mid-sentence returned to one normal outline request")
        }
        do {
            let panel = try await openedForSummon(0)
            defer { panel.hide() }
            let view = panel.view
            for text in [marker, marker + "，" + marker + "，" + goal, marker + goal, marker + "，？！"] {
                try enterRequest(view, text + "，" + suffix)
                try keyReturn(view)
                try check(!panel.hasTask && view.status.stringValue == L10n.t("codex.stepSyntax") &&
                          view.itemize.state == .off && Planner.requests == 5, "invalid prefix authorized a request")
            }
            try enterRequest(view, marker + "，" + goal)
            try keyReturn(view)
            try check(view.status.stringValue == L10n.f("codex.phraseNeeded", suffix) && !panel.hasTask,
                      "incomplete marker silently submitted")
            passed("bare, repeated, joined, punctuation-only and missing-suffix requests required correction")
        }
        do {
            let panel = try await openedForSummon(1)
            defer { panel.hide() }
            let view = panel.view
            try enterRequest(view, phrase)
            try keyReturn(view)
            try await settle(2130)
            try check(!panel.hasTask && view.status.stringValue == L10n.t("codex.stepScope") &&
                      view.count.stringValue == "0" && view.itemize.isHidden && Planner.requests == 5, "practice submitted")
            passed("a draft command in Practice neither ran a button nor sent a request")
        }
        do {
            let panel = try await openedForSummon(0)
            defer { panel.hide() }
            let view = panel.view
            panel.cancelSummonedPhrase()
            let original = "自有例句：只保留邀请和清单。"
            let source = try QuickTextSource(text: original)
            try check(view.textIntake.receive?(.success(source)) == true, "missing local source")
            view.spoken.performClick(nil)
            try enterRequest(view, phrase)
            try keyReturn(view)
            try check(!panel.hasTask && view.status.stringValue == L10n.t("codex.stepScope") &&
                      view.taskCard.showsDocument(original) && Planner.requests == 5, "unapproved document shared")
            view.window?.cancelOperation(nil)
            view.itemize.performClick(nil)
            view.spoken.performClick(nil)
            try enterRequest(view, phrase)
            try keyReturn(view)
            let call = try await next()
            let expected = try QuickCodexDraft.WritingRun(goal: goal, source: original).planPrompt()
            try check(call.schema == request && call.prompt == expected, "explicit checkbox used wrong document")
            panel.stop()
            call.answer(outline)
            try await settle()
            try check(!panel.hasTask && view.itemize.state == .off && view.taskCard.showsDocument(original),
                      "lost document or permission retained")
            passed("a local source required the existing checkbox, one explicit request left the original intact")
        }
        do {
            let panel = try await openedForSummon(0)
            defer { panel.hide() }
            let view = panel.view
            panel.cancelSummonedPhrase()
            try enterRequest(view, "先前没有提交的要求")
            view.spoken.performClick(nil)
            try enterRequest(view, phrase)
            try keyReturn(view)
            try check(view.status.stringValue == L10n.t("codex.stepScope") && !panel.hasTask &&
                      Planner.requests == 6, "preexisting input received blank-draft opt-in")
            view.window?.cancelOperation(nil)
            try enterRequest(view, "")
            view.spoken.performClick(nil)
            try enterRequest(view, phrase)
            guard let editor = view.input.currentEditor() as? NSTextView else { throw Failure(reason: "marked input") }
            editor.setMarkedText("ni", selectedRange: .init(location: 2, length: 0),
                                 replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
            try await settle(2140)
            try check(editor.hasMarkedText() && !panel.hasTask && Planner.requests == 6, "IME submitted")
            editor.unmarkText()
            passed("manual arming over an old request and marked input could not authorize extra work")
        }
        do {
            for path in ["focus", "sleep", "hide", "selection", "optOut"] {
                let panel = try await openedForSummon(0)
                defer { panel.hide() }
                let view = panel.view
                try enterRequest(view, phrase)
                try check(view.status.stringValue == pending, "missing step cue before " + path)
                switch path {
                case "focus": panel.windowDidResignKey(.init(name: NSWindow.didResignKeyNotification, object: view.window))
                case "sleep": NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.screensDidSleepNotification,
                                                                        object: nil)
                case "hide": panel.collapse(); panel.show()
                case "selection": view.windows.selectItem(at: 1)
                default: panel.cancelSummonedPhrase()
                }
                try await settle(2130)
                try check(!panel.hasTask && view.progress.stringValue.isEmpty && view.itemize.state == .off &&
                          Planner.requests == 6 && Planner.pending.isEmpty, "late submission after " + path)
            }
            passed("focus loss, sleep, hide, changed target and opt-out each revoked a pending step request")
        }
        print("RESULT \(passed) spoken step scenarios, \(Planner.requests) synthetic requests, no CLI or AX target")
    }
}

extension QuickActionFlowFixture {
    private static func onePhraseSample(_ index: Int) async throws -> Controller {
        let panel = try make(index)
        let view = panel.view
        guard let window = view.window else { throw Failure(reason: "one phrase panel") }
        window.center()
        window.makeKeyAndOrderFront(nil)
        try await wait("one phrase key window") { window.isKeyWindow }
        panel.collapse()
        guard let offer = panel.onePhraseOffer, panel.summonOnce(offer) else {
            throw Failure(reason: "empty task refused a fresh single invocation")
        }
        view.layoutSubtreeIfNeeded()
        try check(!panel.automaticProgressEnabled && !panel.hasTask && window.isKeyWindow && panel.isVisible &&
                  panel.onePhraseOffer == nil && !panel.summonOnce(offer) && view.showsAutomaticProgressHint &&
                  view.status.stringValue == L10n.f("codex.armed", L10n.t("codex.phrase")) &&
                  view.progress.stringValue == "1:30" && !view.showsExampleAction,
                  "one phrase did not arm or changed defaults")
        return panel
    }
}


extension QuickActionFlowFixture {
    static func runPhraseSafety() async throws {
        let held = L10n.t("codex.cueHeld")
        let suffix = L10n.t("codex.phrase")
        do {
            let panel = try await onePhraseSample(1)
            defer { panel.hide() }
            let phrase = "请点击一次添加星星，" + suffix + "。"
            try enterRequest(panel.view, phrase)
            try check(panel.view.status.stringValue == L10n.t("codex.phrasePending"), "missing pending cue")
            panel.refuseWindowAccess()
            try await settle(1200)
            try check(Planner.requests == 0 && !panel.hasTask && panel.compactPanel == nil &&
                      panel.view.input.currentEditor()?.string == phrase && panel.view.progress.stringValue.isEmpty &&
                      panel.view.status.stringValue == L10n.t("quick.permission"), "access refusal consumed or sent phrase")
            passed("access refusal cancelled pending cue and preserved the full text")
        }
        let negative = "写一份周会安排，先不要" + suffix + "。"
        for manual in [false, true] {
            let panel = try await onePhraseSample(0)
            defer { panel.hide() }
            let view = panel.view
            try enterRequest(view, negative)
            if manual { try keyReturn(view) }
            try await settle(1280)
            print("OBSERVE negated manual=\(manual) requests=\(Planner.requests) active=\(panel.hasTask) floating=\(panel.compactPanel != nil)")
            try check(Planner.requests == 0 && !panel.hasTask && panel.isVisible && panel.compactPanel == nil &&
                      view.input.currentEditor()?.string == negative && view.status.stringValue == held &&
                      !view.progress.stringValue.isEmpty, "negation started an armed task")
            passed(manual ? "Return kept negated text local" : "timer kept negated text local")
        }
        for steps in [false, true] {
            let panel = try await onePhraseSample(steps ? 0 : 1)
            defer { panel.hide() }
            let view = panel.view
            let prefix = steps ? L10n.t("codex.itemize") + "，" : ""
            try enterRequest(view, prefix + "试试，" + suffix)
            try check(view.status.stringValue == L10n.t(steps ? "codex.stepPending" : "codex.phrasePending"),
                      "first request did not arm the submission delay")
            let corrected = prefix + "试试，先别" + suffix
            try enterRequest(view, corrected)
            try await settle(2220)
            try check(view.input.currentEditor()?.string == corrected && view.status.stringValue == held &&
                      panel.isVisible && !panel.hasTask && panel.compactPanel == nil && Planner.requests == 0,
                      "corrected timer sent a proposal")
            passed(steps ? "negative edit cancelled the step countdown" : "negative edit cancelled the practice delay")
        }
        do {
            let panel = try await onePhraseSample(0)
            defer { panel.hide() }
            let view = panel.view
            let text = "…，" + suffix
            try enterRequest(view, text)
            try keyReturn(view)
            try await settle(1050)
            try check(Planner.requests == 0 && view.status.stringValue == held &&
                      view.input.currentEditor()?.string == text && !panel.hasTask, "punctuation sent a request")
            passed("punctuation alone stayed local through Return")
            let valid = "不要改变类别"
            try enterRequest(view, valid + suffix)
            let call = try await next()
            let exact = call.prompt.contains(valid) && !call.prompt.contains(suffix) && panel.compactPanel != nil
            panel.stop()
            call.answer(outline)
            try await settle()
            try check(exact && !panel.hasTask && Planner.pending.isEmpty && view.versions.isHidden &&
                      Planner.requests == 1, "corrected positive cue was lost, duplicated or leaked a late result")
            passed("corrected positive request retained its wording once and Stop rejected the late outline")
        }
        print("RESULT \(passed) phrase safety scenarios, \(Planner.requests) synthetic request, no CLI or AX target")
    }

    static func runOnePhrase() async throws {
        let suffix = L10n.t("codex.phrase")
        let armed = L10n.f("codex.armed", suffix)
        let practice = "请给计数加一次，" + suffix
        let draft = "写一份邀请，" + suffix
        do {
            // Running the fixture executable directly can still have AppKit
            // launch events queued. Establish a stable, external foreground
            // before making the first nonactivating panel of this process.
            try await settle(350)
            guard let front = NSWorkspace.shared.frontmostApplication?.processIdentifier, front != getpid() else {
                throw Failure(reason: "no independent foreground at startup")
            }
            let panel = try await onePhraseSample(1)
            defer { panel.hide() }
            let view = panel.view
            try await settle()
            try check(NSWorkspace.shared.frontmostApplication?.processIdentifier == front,
                      "foreground changed while opening the palette")
            try enterRequest(view, practice)
            let plan = try await next()
            guard let mini = panel.compactPanel, mini.isVisible, mini.strip.stop.isEnabled,
                  !panel.isVisible, panel.onePhraseOffer == nil, !plan.prompt.contains(suffix) else {
                throw Failure(reason: "no floating single invocation")
            }
            try check(!mini.canBecomeKey && !mini.isKeyWindow &&
                      NSWorkspace.shared.frontmostApplication?.processIdentifier == front, "progress took focus")
            plan.answer(increment)
            try await wait("hidden practice") { !panel.hasTask }
            try check(mini.isVisible && mini.strip.stop.isHidden && !panel.isVisible, "lost receipt")
            try check(NSWorkspace.shared.frontmostApplication?.processIdentifier == front,
                      "foreground changed while running the phrase")
            try check(panel.onePhraseOffer == nil, "old result became eligible")
            try check(view.count.stringValue == "1", "practice failed " + view.status.stringValue + " / " + view.count.stringValue)
            panel.show()
            try enterRequest(view, "")
            view.spoken.performClick(nil)
            view.layoutSubtreeIfNeeded()
            try check(!view.showsAutomaticProgressHint && !panel.automaticProgressEnabled, "single invocation leaked")
            try enterRequest(view, practice)
            let manual = try await next()
            let visible = panel.isVisible && panel.compactPanel == nil
            panel.stop()
            manual.answer(increment)
            try await settle()
            try check(visible && !panel.hasTask && view.count.stringValue == "1", "next manual arm floated or ran late")
            passed("one Practice phrase floated, unread result denied rearming, later manual arm stayed full size")
        }
        do {
            let panel = try await onePhraseSample(0)
            defer { panel.hide() }
            let view = panel.view
            try enterRequest(view, L10n.t("codex.itemize") + "，" + draft)
            try check(view.progress.stringValue == "0:02" && panel.isVisible && !panel.hasTask, "one phrase cost cue")
            let plan = try await next()
            guard let mini = panel.compactPanel else { throw Failure(reason: "no writing mini") }
            let schema = plan.schema == QuickCodexDraft.WritingRun.planSchema()
            plan.answer(outline)
            let first = try await next()
            mini.strip.layoutSubtreeIfNeeded()
            let valid = schema && mini.strip.pause != nil && mini.strip.detail.stringValue.contains("1/2") &&
                mini.strip.stop.isEnabled && !panel.isVisible
            mini.strip.stop.performClick(nil)
            first.answer(#"{"supported":true,"document":"不应保留。"}"#)
            try await settle()
            try check(valid && !panel.hasTask && view.versions.isHidden && mini.onStop == nil &&
                      mini.strip.pause == nil && !panel.automaticProgressEnabled, "late step or pause survived")
            passed("one step phrase kept its two-second notice, pause and Stop, and rejected the late first item")
        }
        do {
            let panel = try await onePhraseSample(0)
            defer { panel.hide() }
            let view = panel.view
            try enterRequest(view, draft)
            try keyReturn(view)
            let call = try await next()
            try await settle(920)
            let exact = panel.isVisible && panel.compactPanel == nil && panel.hasTask &&
                view.input.stringValue == "写一份邀请" && Planner.pending.isEmpty
            panel.stop()
            call.answer(outline)
            try await settle()
            try check(exact && !panel.automaticProgressEnabled && !panel.hasTask, "manual submission floated or doubled")
            passed("manual Return consumed the suffix once and remained in the full panel")
        }
        do {
            let panel = try make(0)
            let other = try make(0)
            defer { other.hide(); panel.hide() }
            guard let offer = panel.onePhraseOffer else { throw Failure(reason: "no initial offer") }
            try check(!other.summonOnce(offer) && !other.isVisible, "offer moved to a second controller")
            let view = panel.view
            for index in [1, 0] {
                view.windows.selectItem(at: index)
                try check(view.windows.sendAction(view.windows.action, to: view.windows.target) &&
                          !panel.summonOnce(offer) && !panel.isVisible, "offer survived a switch")
            }
            if let fresh = panel.onePhraseOffer {
                view.input.stringValue = "已有要求"
                try check(!panel.summonOnce(fresh) && !panel.isVisible && view.input.stringValue == "已有要求" &&
                          panel.onePhraseOffer == nil, "unsent request was accepted")
            } else { throw Failure(reason: "no fresh offer after selection") }
            passed("offers did not transfer between controllers, survive a target round trip or replace old text")
        }
        do {
            let count = Planner.requests
            for kind in ["escape", "focus", "sleep", "hide"] {
                let panel = try await onePhraseSample(0)
                defer { panel.hide() }
                let view = panel.view
                try enterRequest(view, draft)
                switch kind {
                case "focus": panel.windowDidResignKey(.init(name: NSWindow.didResignKeyNotification, object: view.window))
                case "sleep": NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.screensDidSleepNotification,
                                                                          object: NSWorkspace.shared)
                case "hide": panel.collapse(); panel.show()
                default: view.window?.cancelOperation(nil)
                }
                try await settle(930)
                view.layoutSubtreeIfNeeded()
                try check(!panel.hasTask && panel.isVisible && panel.compactPanel == nil &&
                          panel.onePhraseOffer == nil && view.status.stringValue != armed &&
                          view.progress.stringValue.isEmpty && !view.showsAutomaticProgressHint &&
                          (view.input.currentEditor()?.string ?? view.input.stringValue) == draft &&
                          Planner.requests == count, "single phrase survived " + kind)
            }
            passed("Escape, synthetic focus loss, display sleep and hide revoked pending work but preserved the text")
        }
        do {
            let panel = try await onePhraseSample(0)
            defer { panel.hide() }
            let view = panel.view
            view.window?.cancelOperation(nil)
            guard let offer = panel.onePhraseOffer, let editor = view.input.currentEditor() as? NSTextView else {
                throw Failure(reason: "no restored empty field")
            }
            editor.setMarkedText("ni", selectedRange: .init(location: 2, length: 0),
                                 replacementRange: .init(location: 0, length: 0))
            try check(!panel.summonOnce(offer) && panel.onePhraseOffer == nil && editor.hasMarkedText(),
                      "interrupted composition")
            editor.insertText("", replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
            view.itemize.performClick(nil)
            try check(panel.onePhraseOffer == nil && view.itemize.state == .on, "item choice discarded")
            view.itemize.performClick(nil)
            let body = "本机原文"
            let original = try QuickTextSource(text: body)
            try check(view.textIntake.receive?(.success(original)) == true && panel.onePhraseOffer == nil &&
                      !panel.summonOnce(offer) && view.taskCard.showsDocument(body), "document replaced")
            passed("marked text, explicit step mode and the original document could not be replaced by a menu action")
        }
        do {
            let panel = try make(1)
            defer { panel.hide() }
            let view = panel.view
            guard let window = view.window else { throw Failure(reason: "no preference window") }
            window.center()
            window.makeKeyAndOrderFront(nil)
            try await wait("preference sample") { window.isKeyWindow }
            panel.setAutomaticProgress(true)
            guard let offer = panel.onePhraseOffer, panel.summonOnce(offer) else { throw Failure(reason: "existing opt-in") }
            try check(panel.automaticProgressEnabled && !panel.summonOnce(offer), "setting changed on invocation")
            try enterRequest(view, practice)
            panel.setAutomaticProgress(false)
            let call = try await next()
            let full = panel.isVisible && panel.compactPanel == nil
            panel.stop()
            call.answer(increment)
            try await settle()
            try check(full && !panel.hasTask && view.count.stringValue == "0" && !panel.automaticProgressEnabled,
                      "opt-out defeated or late result")
            passed("a preexisting opt-in survived invocation, explicit opt-out revoked only the pending transition")
        }
        try check(Planner.requests == 6 && Planner.pending.isEmpty, "unexpected one phrase count \(Planner.requests)")
        print("RESULT \(passed) one phrase scenarios, \(Planner.requests) synthetic requests, no CLI or AX target")
    }
}


extension QuickActionFlowFixture {
    static func runPanelPhrase() async throws {
        let suffix = L10n.t("codex.phrase")
        let armed = L10n.f("codex.armed", suffix)
        let practice = "请给计数加一次，" + suffix
        let draft = "写一份邀请，" + suffix

        func open(_ index: Int) async throws -> Controller {
            let panel = try make(index)
            guard let window = panel.view.window else { throw Failure(reason: "panel phrase sample") }
            window.center()
            window.makeKeyAndOrderFront(nil)
            try await wait("panel phrase key window") { window.isKeyWindow }
            return panel
        }
        func button(_ panel: Controller) throws -> NSButton {
            let view = panel.view
            let button = view.panelPhrase
            view.layoutSubtreeIfNeeded()
            let center = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: view.superview)
            try check(panel.onePhraseOffer != nil && !button.isHiddenOrHasHiddenAncestor && button.isEnabled &&
                      button.window === view.window && button.target === panel && button.action != nil &&
                      view.hitTest(center) === button && button.title == L10n.t("codex.oncePanel") &&
                      button.toolTip == L10n.f("codex.onceHint", suffix), "missing or obscured one phrase control")
            return button
        }
        func arm(_ panel: Controller) throws {
            let view = panel.view
            let action = try button(panel)
            action.performClick(nil)
            view.layoutSubtreeIfNeeded()
            try check(panel.isVisible && !panel.hasTask && view.status.stringValue == armed &&
                      view.showsAutomaticProgressHint && !view.showsExampleAction &&
                      view.progress.stringValue == "1:30" && !panel.automaticProgressEnabled &&
                      panel.onePhraseOffer == nil && view.panelPhrase.isHidden && !view.panelPhrase.isEnabled &&
                      action !== view.panelPhrase && action.superview == nil && action.window == nil &&
                      action.target == nil && action.action == nil && !action.isEnabled &&
                      view.input.currentEditor() != nil && view.window?.firstResponder === view.input.currentEditor(),
                      "panel phrase did not arm exactly once")
        }
        func revoked(_ panel: Controller) -> Bool {
            panel.onePhraseOffer == nil && panel.view.panelPhrase.isHidden && !panel.view.panelPhrase.isEnabled
        }
        do {
            try await settle(350)
            let panel = try await open(0)
            defer { panel.hide() }
            let view = panel.view
            let original = try button(panel)
            guard let action = original.action else { throw Failure(reason: "initial action") }
            for index in [1, 0] {
                view.windows.selectItem(at: index)
                try check(view.windows.sendAction(view.windows.action, to: view.windows.target), "built-in target switch")
                let current = try button(panel)
                try check(current !== original && original.superview == nil &&
                          NSApp.sendAction(action, to: panel, from: original) && view.progress.stringValue.isEmpty &&
                          !panel.holdsWork, "detached button armed a later selection")
            }
            let stale = try button(panel)
            panel.collapse()
            try check(stale.isHidden && !stale.isEnabled && NSApp.sendAction(action, to: panel, from: stale) &&
                      !panel.isVisible && !panel.holdsWork, "hidden button reopened the panel")
            panel.show()
            try await wait("restored blank panel") { view.window?.isKeyWindow == true }
            let returned = try button(panel)
            try check(returned !== stale && NSApp.sendAction(action, to: panel, from: stale) &&
                      view.progress.stringValue.isEmpty, "reopened panel reused its old offer")
            try arm(panel)
            view.window?.cancelOperation(nil)
            let replacement = try button(panel)
            try check(replacement !== returned && NSApp.sendAction(action, to: panel, from: returned) &&
                      view.progress.stringValue.isEmpty && !panel.holdsWork, "cancelled control rearmed")
            passed("target round trip, hide, reopen and Escape retired each physical button")
        }
        do {
            let panel = try await open(0)
            defer { panel.hide() }
            let view = panel.view
            let old = try button(panel)
            guard let action = old.action else { throw Failure(reason: "old input action") }
            try keyReturn(view)
            try check(revoked(panel) && view.input.stringValue == L10n.t("codex.draftExample") &&
                      NSApp.sendAction(action, to: panel, from: old) && view.progress.stringValue.isEmpty,
                      "example consumed by one phrase")
            try enterRequest(view, "")
            _ = try button(panel)
            view.itemize.performClick(nil)
            try check(revoked(panel) && view.itemize.state == .on, "explicit item choice")
            view.itemize.performClick(nil)
            let offered = try button(panel)
            guard let editor = view.input.currentEditor() as? NSTextView else { throw Failure(reason: "composition editor") }
            editor.setMarkedText("ni", selectedRange: .init(location: 2, length: 0),
                                 replacementRange: .init(location: 0, length: 0))
            try check(NSApp.sendAction(action, to: panel, from: offered) && editor.hasMarkedText() &&
                      view.progress.stringValue.isEmpty && panel.onePhraseOffer == nil, "composition interrupted")
            editor.insertText("", replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
            let source = try QuickTextSource(text: "保留原文")
            try check(view.textIntake.receive?(.success(source)) == true && revoked(panel) &&
                      view.taskCard.showsDocument("保留原文") && Planner.requests == 0, "one phrase exposed with source")
            passed("blank Return, explicit steps, marked text and a source draft stayed separate")
        }
        do {
            let panel = try await open(1)
            defer { panel.hide() }
            let view = panel.view
            let previous = try button(panel)
            guard let action = previous.action else { throw Failure(reason: "mode action") }
            panel.setCodexMode(false)
            try check(revoked(panel) && NSApp.sendAction(action, to: panel, from: previous) &&
                      view.progress.stringValue.isEmpty && Planner.requests == 0, "local mode accepted a phrase")
            passed("local mode refused a delayed action without calling the planner")
        }
        do {
            let panel = try await open(0)
            defer { panel.hide() }
            let view = panel.view
            try arm(panel)
            try enterRequest(view, draft)
            view.window?.cancelOperation(nil)
            try await settle(990)
            try check(revoked(panel) && panel.isVisible && !panel.hasTask && view.input.stringValue == draft &&
                      view.progress.stringValue.isEmpty && Planner.requests == 0, "cancelled phrase sent")
            try enterRequest(view, "")
            try arm(panel)
            try enterRequest(view, draft)
            try keyReturn(view)
            let request = try await next()
            try await settle(970)
            let visible = panel.isVisible && panel.compactPanel == nil && panel.hasTask && revoked(panel) &&
                !request.prompt.contains(suffix) && Planner.requests == 1
            panel.stop()
            request.answer(outline)
            try await settle()
            try check(visible && !panel.hasTask && view.versions.isHidden, "Return duplicated or late answer leaked")
            passed("Escape kept the request and Return sent once in the full panel without the suffix")
        }
        do {
            let panel = try await open(1)
            defer { panel.hide() }
            let view = panel.view
            let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
            try arm(panel)
            try enterRequest(view, practice)
            let request = try await next()
            guard let strip = panel.compactPanel, strip.isVisible, strip.strip.stop.isEnabled,
                  !strip.isKeyWindow, !panel.isVisible, revoked(panel), !request.prompt.contains(suffix),
                  let front, front != getpid(), NSWorkspace.shared.frontmostApplication?.processIdentifier == front
            else { throw Failure(reason: "Practice did not float passively") }
            request.answer(increment)
            try await wait("panel phrase count") { !panel.hasTask }
            try check(view.count.stringValue == "1" && revoked(panel) && !panel.automaticProgressEnabled &&
                      strip.strip.stop.isHidden && strip.isVisible, "wrong count, setting or receipt")
            passed("one Practice phrase floated without changing the foreground and recorded one increment")
        }
        do {
            let panel = try await open(0)
            defer { panel.hide() }
            let view = panel.view
            try arm(panel)
            try enterRequest(view, L10n.t("codex.itemize") + "，" + draft)
            try check(view.progress.stringValue == "0:02" && revoked(panel) && !panel.hasTask, "cost cue lost")
            let plan = try await next()
            guard let mini = panel.compactPanel, mini.isVisible,
                  plan.schema == QuickCodexDraft.WritingRun.planSchema() else { throw Failure(reason: "missing outline") }
            plan.answer(outline)
            let first = try await next()
            let waiting = mini.strip.pause != nil && mini.strip.stop.isEnabled && !panel.isVisible
            mini.strip.stop.performClick(nil)
            first.answer(#"{"supported":true,"document":"迟到的结果"}"#)
            try await settle()
            try check(waiting && view.versions.isHidden && !panel.hasTask && !panel.automaticProgressEnabled &&
                      mini.strip.pause == nil && mini.onStop == nil, "late section or pause retained")
            passed("itemized writing kept its two-second cue, pause, Stop and late-result guard")
        }
        try check(Planner.requests == 4 && Planner.pending.isEmpty, "unexpected panel phrase requests")
        print("RESULT \(passed) panel phrase scenarios, \(Planner.requests) synthetic requests, no CLI or AX target")
    }
}
