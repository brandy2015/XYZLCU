import AppKit

/// Deterministic interleavings for paused writing. The test executable has
/// no production Codex host. No process, window target or clipboard is read.
extension QuickActionFlowFixture {
    private static let writingGoal = "分三项写评审材料"
    private static let writingPlan = #"{"supported":true,"title":"评审","sections":["邀请","提醒","清单"]}"#
    private static let firstItem = #"{"supported":true,"document":"周五评审。"}"#
    private static let secondItem = #"{"supported":true,"document":"请提前准备。"}"#
    private static let thirdItem = #"{"supported":true,"document":"检查演示。"}"#
    private static let firstText = "评审\n\n邀请\n周五评审。\n"
    private static let secondText = firstText + "\n提醒\n请提前准备。\n"
    private static let allText = secondText + "\n清单\n检查演示。\n"

    private static func text(_ view: QuickActionView) -> String? {
        view.taskCard.subviews.compactMap { ($0 as? NSScrollView)?.documentView as? NSTextView }.first?.string
    }

    private static func material(_ call: Planner.Call) throws -> JSONValue {
        guard let line = call.prompt.split(separator: "\n").last else { throw Failure(reason: "empty request") }
        return try JSONValue.parse(Data(line.utf8))
    }

    private static func startItems(_ panel: Controller) async throws -> Planner.Call {
        let view = panel.view
        try check(panel.writingPauseID == nil && view.pauseWriting.isHidden && view.resumeWriting.isHidden &&
                  view.guidance.isHidden && view.guidance.stringValue.isEmpty, "old pause visible at rest")
        view.itemize.state = .on
        try check(view.itemize.sendAction(view.itemize.action, to: view.itemize.target), "enable items")
        let plan = try await submit(panel, writingGoal)
        try check(plan.schema == QuickCodexDraft.WritingRun.planSchema() && panel.writingPauseID != nil &&
                  !view.pauseWriting.isHidden && view.pauseWriting.isEnabled && view.guidance.isHidden,
                  "pause unavailable during planning")
        return plan
    }

    private static func offer(_ panel: Controller) throws -> UUID {
        guard let id = panel.writingPauseID else { throw Failure(reason: "missing pause offer") }
        return id
    }

    private static func resume(_ view: QuickActionView) throws {
        try check(view.resumeWriting.sendAction(view.resumeWriting.action, to: view.resumeWriting.target), "resume action")
    }

    private static func paused(_ panel: Controller, completed: Int) async throws {
        let count = Planner.requests
        let view = panel.view
        try await wait("pause after \(completed) items") {
            view.progress.stringValue == "\(completed)/3" && !view.guidance.isHidden
        }
        try await settle()
        try check(panel.hasTask && panel.holdsWork && panel.writingPauseID == nil &&
                  !view.stop.isHidden && !view.resumeWriting.isHidden && view.isHidden == false &&
                  !view.input.isEditable && !view.spoken.isEnabled && !view.submit.isEnabled &&
                  view.guidance.isEditable && view.pauseWriting.isHidden && view.confirm.isHidden &&
                  view.windows.isEnabled == false && Planner.requests == count && Planner.pending.isEmpty,
                  "paused task dispatched work or changed ownership")
    }


    static func runPanelWritingActions() async throws {
        let panel = try make(0)
        let view = panel.view
        defer { panel.hide() }
        let plan = try await startItems(panel)
        let stop = view.stop
        let planningPause = view.pauseWriting
        guard let pause = planningPause.action else { throw Failure(reason: "no pause selector") }
        planningPause.performClick(nil)
        let oldResume = view.resumeWriting
        guard let resumeAction = oldResume.action else { throw Failure(reason: "no resume selector") }
        try check(!view.guidance.isHidden && !oldResume.isHidden && stop === view.stop, "no pausing state")
        plan.answer(writingPlan)
        try await paused(panel, completed: 0)
        try check(oldResume === view.resumeWriting && view.stop === stop, "parking changed active controls")
        oldResume.performClick(nil)
        let one = try await next()
        let nextPause = try offer(panel)
        try check(NSApp.sendAction(pause, to: panel, from: planningPause) &&
                  panel.writingPauseID == nextPause && view.pauseWriting !== planningPause &&
                  !view.pauseWriting.isHidden && view.guidance.isHidden && view.stop === stop,
                  "old pause crossed a writing step")
        passed("old pause refused between planning and writing, current stop retained")
        view.pauseWriting.performClick(nil)
        one.answer(firstItem)
        try await paused(panel, completed: 1)
        let active = view.resumeWriting
        try check(active !== oldResume && !active.isHidden && active.isEnabled &&
                  NSApp.sendAction(resumeAction, to: panel, from: oldResume), "resume did not rotate")
        try await settle(120)
        try check(view.resumeWriting === active && !active.isHidden && view.stop === stop &&
                  !view.guidance.isHidden && Planner.requests == 2 && Planner.pending.isEmpty,
                  "a stale resume started a new request")
        stop.performClick(nil)
        try check(!panel.hasTask && view.stop.isHidden && text(view) == firstText && view.guidance.isHidden,
                  "current Stop did not preserve the first item")
        passed("earlier resume refused while waiting on the next item, no extra request or lost work")
    }

    static func runWritingPauses() async throws {
        let panel = try make(0)
        defer { panel.hide() }
        var updates = [QuickTaskActivity?]()
        panel.onTaskChanged = { updates.append($0) }
        let view = panel.view
        let initial = Planner.requests
        let plan = try await startItems(panel)
        let stale = try offer(panel)
        panel.pauseWriting(id: stale)
        plan.progress(.planning)
        try await settle()
        try check(updates.last == .some(.pausing(0, 0)) && !view.guidance.isHidden &&
                  view.status.stringValue == L10n.t("codex.pausing"), "progress erased pause")
        plan.answer(writingPlan)
        try await paused(panel, completed: 0)
        plan.progress(.planning)
        try await settle()
        try check(updates.last == .some(.paused(0, 3)) && view.status.stringValue == L10n.t("codex.paused"),
                  "stale planning update overwrote pause")
        for value in ["a\nb", "\u{202e}", String(repeating: "x", count: 2049)] {
            view.guidance.stringValue = value
            try resume(view)
            panel.submit()
            panel.confirm()
            try check(view.status.stringValue == L10n.t("codex.guidanceInvalid") && Planner.requests == initial + 1 &&
                      !view.guidance.isHidden && !view.stop.isHidden && view.input.stringValue == writingGoal,
                      "invalid instruction escaped the pause")
        }
        panel.stop()
        try resume(view)
        try await settle()
        try check(!panel.hasTask && view.input.stringValue == writingGoal && view.versions.isHidden &&
                  panel.writingPauseID == nil && view.guidance.isHidden && view.guidance.stringValue.isEmpty &&
                  Planner.requests == initial + 1 && view.taskCard.preferredHeight == 0,
                  "stop at zero generated a version or continued")
        passed("pause before first request, late progress, invalid guidance and stop at 0/3")

        let nextPlan = try await startItems(panel)
        let planOffer = try offer(panel)
        panel.pauseWriting(id: stale)
        try check(panel.writingPauseID == planOffer && view.guidance.isHidden, "stale menu paused identical new job")
        nextPlan.answer(writingPlan)
        let one = try await next()
        let current = try offer(panel)
        panel.pauseWriting(id: planOffer)
        try check(current != planOffer && panel.writingPauseID == current, "stale offer crossed step")
        panel.pauseWriting(id: current)
        let note = "后面各项使用代号松林"
        view.guidance.stringValue = note
        one.answer(firstItem)
        try await paused(panel, completed: 1)
        try check(text(view) == firstText && updates.last == .some(.paused(1, 3)) &&
                  view.guidance.stringValue == note && view.input.stringValue == writingGoal, "lost draft in pause")
        try resume(view)
        try resume(view)
        let two = try await next()
        let input = try material(two)
        try check(input["completed"]?.string == firstText && input["goal"]?.string == writingGoal &&
                  input["current"]?.string == "提醒" && input["guidance"]?.string == note &&
                  view.guidance.isHidden && view.guidance.stringValue.isEmpty && text(view) == firstText,
                  "guidance, original request or first item changed")
        let secondOffer = try offer(panel)
        panel.pauseWriting(id: current)
        try check(panel.writingPauseID == secondOffer && secondOffer != current, "prior pause reused")
        two.answer(secondItem)
        let three = try await next()
        let last = try material(three)
        try check(last["position"] == .number(3) && last["completed"]?.string == secondText &&
                  last["guidance"]?.string == note && panel.writingPauseID == nil &&
                  view.pauseWriting.isHidden && !view.stop.isHidden, "last item or note retention")
        panel.pauseWriting(id: secondOffer)
        try resume(view)
        three.answer(thirdItem)
        try await wait("resumed draft") { !panel.hasTask }
        try check(Planner.requests == initial + 5 && text(view) == allText && view.versions.numberOfItems == 1 &&
                  updates.compactMap { $0?.title }.allSatisfy { !$0.contains(note) && !$0.contains(writingGoal) },
                  "duplicate request, dropped item or menu content")
        passed("stale offers refused, double resume sent once, guidance preserved for remaining items only")

        let early = try await startItems(panel)
        try check(try material(early)["guidance"] == nil && material(early)["source"]?.string == allText,
                  "prior instruction leaked into new plan")
        let beforePlan = try offer(panel)
        panel.pauseWriting(id: beforePlan)
        view.guidance.stringValue = "简洁"
        try resume(view)
        early.progress(.planning)
        try await settle()
        try check(view.status.stringValue == L10n.t("codex.guidanceApplied") && Planner.pending.isEmpty &&
                  Planner.requests == initial + 6, "early resume started a second planner")
        early.answer(writingPlan)
        let a = try await next()
        try check(try material(a)["guidance"]?.string == "简洁", "early plan guidance omitted")
        let currentA = try offer(panel)
        panel.pauseWriting(id: currentA)
        try check(view.guidance.stringValue == "简洁", "previous instruction not available to edit")
        view.guidance.stringValue = "分行"
        try resume(view)
        panel.pauseWriting(id: currentA)
        try check(panel.writingPauseID != currentA && view.guidance.isHidden && Planner.requests == initial + 7,
                  "early edit started next item")
        a.answer(firstItem)
        let b = try await next()
        try check(try material(b)["guidance"]?.string == "分行", "replacement instruction omitted")
        panel.pauseWriting(id: try offer(panel))
        b.answer(secondItem)
        try await paused(panel, completed: 2)
        view.guidance.stringValue = " "
        try resume(view)
        let c = try await next()
        try check(try material(c)["guidance"] == nil && material(c)["completed"]?.string == secondText,
                  "cleared instruction leaked")
        c.answer(thirdItem)
        try await wait("edited completion") { !panel.hasTask }
        try check(text(view) == allText && view.versions.numberOfItems == 2 && Planner.requests == initial + 9,
                  "edited version or request count")
        passed("early continue cannot start another planner, later instructions replace or clear previous ones")

        let late = try await startItems(panel)
        late.answer(writingPlan)
        let previous = try await next()
        previous.answer(firstItem)
        let waiting = try await next()
        panel.pauseWriting(id: try offer(panel))
        view.guidance.stringValue = "不应发送"
        panel.stop()
        waiting.answer(secondItem)
        try resume(view)
        try await settle()
        try check(text(view) == firstText && view.versions.numberOfItems == 3 && view.guidance.stringValue.isEmpty &&
                  view.versions.titleOfSelectedItem?.contains("1/3") == true && Planner.requests == initial + 12,
                  "late result replaced partial while pause was requested")
        passed("stop while a pause is pending preserves the completed item and refuses late delivery")

        let hidden = try await startItems(panel)
        hidden.answer(writingPlan)
        let piece = try await next()
        let id = try offer(panel)
        panel.collapse()
        panel.pauseWriting(id: id)
        piece.answer(firstItem)
        try await paused(panel, completed: 1)
        try resume(view)
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.screensDidSleepNotification, object: nil)
        try await settle()
        try check(updates.last == .some(.paused(1, 3)) && !panel.isVisible && panel.hasTask &&
                  Planner.pending.isEmpty, "hidden or workspace event resumed task")
        panel.stop()
        try check(updates.last == .some(.partial(1, 3, stopped: true)) && text(view) == firstText &&
                  view.versions.numberOfItems == 4 && Planner.requests == initial + 14,
                  "stop while waiting lost the hidden receipt")
        passed("hidden menu pause, sleep notification and hidden stop preserve 1/3 without another request")

        weak var released: Controller?
        do {
            let local = try make(0)
            released = local
            let held = try await startItems(local)
            local.pauseWriting(id: try offer(local))
            held.answer(writingPlan)
            try await paused(local, completed: 0)
            local.hide()
        }
        try await wait("paused controller release") { released == nil }
        try check(Planner.pending.isEmpty && Planner.requests == initial + 15, "teardown sent work")
        passed("paused controller releases without a suspended driver or automatic resume")

        let budget = try make(0)
        defer { budget.hide() }
        let budgetPlan = try await startItems(budget)
        budgetPlan.answer(writingPlan)
        let large = try await next()
        budget.pauseWriting(id: try offer(budget))
        let excess = String(repeating: "\"", count: 2_048)
        budget.view.guidance.stringValue = excess
        try resume(budget.view)
        let body = String(repeating: "x", count: 29_900)
        large.answer(#"{"supported":true,"document":""# + body + #""}"#)
        try await paused(budget, completed: 1)
        try check(budget.view.guidance.stringValue == excess &&
                  budget.view.status.stringValue == L10n.t("codex.guidanceLarge") &&
                  text(budget.view)?.contains(body) == true && Planner.requests == initial + 17,
                  "overflowing note sent or dropped the original document")
        budget.view.guidance.stringValue = "短句"
        try resume(budget.view)
        let short = try await next()
        try check(try material(short)["guidance"]?.string == "短句" &&
                  material(short)["completed"]?.string?.contains(body) == true &&
                  Planner.requests == initial + 18, "resuming after a local refusal changed the material")
        budget.stop()
        short.answer(secondItem)
        try await settle()
        try check(text(budget.view)?.contains(body) == true && !budget.hasTask &&
                  budget.view.versions.numberOfItems == 1 && Planner.pending.isEmpty, "lost partial after correction")
        passed("oversized guidance pauses before delivery, shorter guidance preserves the entire prior item")
    }
}

extension QuickActionFlowFixture {
    static func runWritingPauseControls() async throws {
        let panel = try make(0)
        let view = panel.view
        guard let window = view.window else { throw Failure(reason: "guidance window") }
        window.center()
        window.makeKeyAndOrderFront(nil)
        defer { panel.hide() }
        try await wait("active pause panel") { window.isKeyWindow }
        func hit(_ button: NSButton) throws {
            view.layoutSubtreeIfNeeded()
            let point = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: view.superview)
            try check(!button.isHidden && button.isEnabled && view.hitTest(point) === button,
                      "inactive control " + button.title)
            button.performClick(nil)
        }
        func field() throws -> NSTextView {
            guard let editor = view.guidance.currentEditor() as? NSTextView, window.firstResponder === editor,
                  editor.isEditable else { throw Failure(reason: "guidance not first responder") }
            return editor
        }
        func key(_ value: String, _ code: UInt16, repeatKey: Bool = false) throws {
            guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, characters: value, charactersIgnoringModifiers: value, isARepeat: repeatKey, keyCode: code)
            else { throw Failure(reason: "build isolated test event") }
            window.sendEvent(event)
        }

        let plan = try await startItems(panel)
        try hit(view.pauseWriting)
        let editor = try field()
        editor.setMarkedText("ni", selectedRange: NSRange(location: 2, length: 0),
                             replacementRange: NSRange(location: 0, length: 0))
        try check(editor.hasMarkedText(), "no marked text")
        try resume(view)
        try check(!view.guidance.isHidden && Planner.requests == 1, "IME text submitted")
        let note = "每项只写一句"
        editor.insertText(note, replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
        try check(editor.string == note && !editor.hasMarkedText() && view.input.stringValue == writingGoal,
                  "editing changed goal")
        plan.answer(writingPlan)
        try await paused(panel, completed: 0)
        try check(try field().string == note, "note lost while crossing pause boundary")
        let modal = QuickDropFixture(view)
        defer { modal.draggingPasteboard.releaseGlobally() }
        try check(modal.declinedDiscard(panel) && panel.hasTask, "quit lost note")
        try hit(view.close)
        try await settle()
        try check(panel.hasTask && !panel.isVisible && Planner.requests == 1, "collapse submitted note")
        panel.show()
        try await wait("active guidance on return") { window.isKeyWindow }
        try check(try field().string == note, "note lost after reopen")
        try key("\r", 36)
        let first = try await next()
        try check(try material(first)["guidance"]?.string == note && material(first)["goal"]?.string == writingGoal &&
                  view.guidance.isHidden && !view.pauseWriting.isHidden, "Return did not submit note")
        try key("\r", 36, repeatKey: true)
        try await settle()
        try check(Planner.requests == 2 && Planner.pending.isEmpty, "repeat started another request")
        passed("native pause at plan, marked text blocked, note recovered after quit keep and collapse, Return once")

        try hit(view.pauseWriting)
        let change = try field()
        let replacement = "余下两项换成问句"
        change.insertText(replacement, replacementRange: NSRange(location: 0, length: change.string.utf16.count))
        try hit(view.close)
        first.answer(firstItem)
        try await paused(panel, completed: 1)
        panel.show()
        try await wait("active panel after first item") { window.isKeyWindow }
        try check(try field().string == replacement && text(view) == firstText, "first item or note not visible")
        try hit(view.resumeWriting)
        let second = try await next()
        try check(try material(second)["guidance"]?.string == replacement && material(second)["completed"]?.string == firstText &&
                  material(second)["goal"]?.string == writingGoal && !second.prompt.contains(note), "guide replacement")
        try hit(view.pauseWriting)
        second.answer(secondItem)
        try await paused(panel, completed: 2)
        try check(try field().string == replacement && text(view) == secondText, "second item or note missing")
        try key("\u{1b}", 53)
        try await wait("Escape stops paused task") { !panel.hasTask }
        try check(view.guidance.isHidden && view.guidance.stringValue.isEmpty &&
                  view.resumeWriting.isHidden && view.pauseWriting.isHidden && view.stop.isHidden &&
                  view.versions.numberOfItems == 1 && view.versions.titleOfSelectedItem?.contains("2/3") == true &&
                  !view.save.isHidden && text(view) == secondText && Planner.requests == 3 && Planner.pending.isEmpty,
                  "escape lost saved work or dispatched third item")
        passed("hidden edit after item one, Resume button updates item two, Escape at 2/3 keeps both")
        print("RESULT \(passed) native pause scenarios, \(Planner.requests) synthetic requests, no CLI or AX target")
    }
}

extension QuickActionFlowFixture {
    private static func parkedWithEditor() async throws -> Controller {
        let panel = try make(0)
        let view = panel.view
        guard let window = view.window else { throw Failure(reason: "guidance palette") }
        window.center()
        window.makeKeyAndOrderFront(nil)
        try await wait("key guidance palette") { window.isKeyWindow }
        let plan = try await startItems(panel)
        try check(view.guidanceVoice.isHidden && !view.guidanceVoice.isEnabled, "voice during plan")
        panel.pauseWriting(id: try offer(panel))
        try check(!view.guidance.isHidden && view.guidanceVoice.isHidden && !view.guidanceVoice.isEnabled,
                  "voice enabled while planning")
        try check(view.guidanceVoice.sendAction(view.guidanceVoice.action, to: view.guidanceVoice.target) &&
                  view.status.stringValue == L10n.t("codex.pausing"), "pending pause armed")
        plan.answer(writingPlan)
        try await paused(panel, completed: 0)
        try check(!view.guidanceVoice.isHidden && view.guidanceVoice.isEnabled, "guidance action unavailable")
        return panel
    }

    private static func noteEditor(_ view: QuickActionView) throws -> NSTextView {
        guard let editor = view.guidance.currentEditor() as? NSTextView, editor.isEditable,
              editor.window?.firstResponder === editor else { throw Failure(reason: "inactive guidance") }
        return editor
    }

    private static func changeNote(_ value: String, on view: QuickActionView) throws {
        let editor = try noteEditor(view)
        editor.insertText(value, replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
        try check(editor.string == value, "note mismatch")
    }

    static func runGuidanceExpiry() async throws {
        let panel = try await parkedWithEditor()
        defer { panel.hide() }
        let view = panel.view
        let previous = "添加小标题"
        try changeNote(previous, on: view)
        view.guidanceVoice.performClick(nil)
        let start = ContinuousClock.now
        try check(view.progress.stringValue == "0/3 · 1:30", "90 second guidance budget")
        var labels: [String] = []
        while view.progress.stringValue != "0/3" {
            let value = view.progress.stringValue
            if labels.last != value { labels.append(value) }
            try check(start.duration(to: .now) < .seconds(96), "guidance wait did not expire")
            try await settle(70)
        }
        let elapsed = start.duration(to: .now)
        let currentEditor = view.guidance.currentEditor()
        let savedNote = currentEditor?.string ?? view.guidance.stringValue
        print("CLOCK guidance elapsed=\(elapsed) key=\(view.window?.isKeyWindow == true) " +
              "editor=\(currentEditor != nil) task=\(panel.hasTask) paused=\(view.status.stringValue == L10n.t("codex.paused")) " +
              "sameNote=\(savedNote.utf8.elementsEqual(previous.utf8)) samples=\(labels.count) " +
              "minute=\(labels.contains("0/3 · 1:00")) rolled=\(labels.contains("0/3 · 0:59")) " +
              "final=\(labels.contains("0/3 · 0:01")) requests=\(Planner.requests)")
        try check(elapsed >= .seconds(89) && labels.contains("0/3 · 1:00") && labels.contains("0/3 · 0:59") &&
                  labels.contains("0/3 · 0:01") && panel.hasTask && view.status.stringValue == L10n.t("codex.paused") &&
                  noteEditor(view).string == previous, "guidance expiry changed note or lost task")
        try changeNote(previous + "，" + L10n.t("codex.resumePhrase"), on: view)
        try await settle(2200)
        try await paused(panel, completed: 0)
        try check(Planner.requests == 1 && Planner.pending.isEmpty, "late note sent")
        panel.stop()
        print("PASS guidance countdown 1:30, 1:00, 0:59, 0:01, expired after \(elapsed), still paused, no additional request")
    }
}

extension QuickActionFlowFixture {
    static func runSpokenGuidance() async throws {
        let panel = try await parkedWithEditor()
        defer { panel.hide() }
        let view = panel.view
        let suffix = L10n.t("codex.resumePhrase")
        let armed = L10n.f("codex.guidanceArmed", suffix)
        let pending = L10n.t("codex.guidancePending")
        let original = "先写两行，" + suffix
        guard let window = view.window else { throw Failure(reason: "missing shortcut window") }
        func key(_ value: String = "d", _ code: UInt16 = 2, command: Bool = true, repeatKey: Bool = false) throws {
            guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: command ? .command : [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, characters: value, charactersIgnoringModifiers: value, isARepeat: repeatKey, keyCode: code)
            else { throw Failure(reason: "guidance key") }
            if command { try check(window.performKeyEquivalent(with: event), "guidance shortcut not handled") }
            else { window.sendEvent(event) }
        }
        func arm() throws {
            try key()
            try check(view.status.stringValue == armed && view.progress.stringValue.hasSuffix("1:30") &&
                      !view.stop.isHidden && view.stop.isEnabled && !view.spoken.isEnabled, "guidance did not arm")
        }
        func pendingNote(_ text: String) throws {
            try changeNote(text + "，" + suffix + "。", on: view)
            try check(view.status.stringValue == pending && view.progress.stringValue.hasSuffix("0:02"), "missing timer")
        }

        try changeNote(original, on: view)
        try key(repeatKey: true)
        try check(view.progress.stringValue == "0/3", "auto-repeat entered guidance")
        try arm()
        panel.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: view.guidance))
        try await settle(2150)
        try check(Planner.requests == 1 && view.status.stringValue == armed &&
                  noteEditor(view).string == original, "existing text was sent")
        for invalid in [suffix, original + "，" + suffix, "不要" + suffix, suffix + " 余下的分条",
                        String(repeating: "a", count: 2049) + ", " + suffix] {
            try changeNote(invalid, on: view)
            try resume(view)
            try check(view.status.stringValue == L10n.f("codex.phraseNeeded", suffix) && Planner.requests == 1 &&
                      !view.guidance.isHidden && view.progress.stringValue.hasPrefix("0/3 · "), "malformed cue accepted")
        }
        for held in ["…，" + suffix, "先不要，" + suffix, "暂不 " + suffix] {
            try changeNote(held, on: view)
            if held.hasPrefix("先不要") { try await settle(2150) }
            try resume(view)
            try check(view.status.stringValue == L10n.t("codex.cueHeld") && Planner.requests == 1 &&
                      noteEditor(view).string == held && view.progress.stringValue.hasPrefix("0/3 · ") &&
                      view.resumeWriting.isEnabled, "held guidance started an item or hid the original")
        }
        print("OBSERVE held guidance 0/3 text retained, 1 plan, no writing request")
        try changeNote("另起一段，" + L10n.t("codex.phrase"), on: view)
        try await settle(2100)
        try check(view.status.stringValue == armed && Planner.requests == 1, "start phrase resumed")
        passed("only a parked task arms, existing text, repeat, empty, duplicate and start cues refuse")

        try pendingNote("待组词")
        let editor = try noteEditor(view)
        editor.setMarkedText("hou，" + suffix, selectedRange: .init(location: 3, length: 0),
                             replacementRange: .init(location: 0, length: editor.string.utf16.count))
        try check(editor.hasMarkedText(), "guidance marked text missing")
        try key()
        try resume(view)
        try await settle(2140)
        try check(panel.hasTask && Planner.requests == 1 && editor.hasMarkedText(), "marked guidance sent")
        try changeNote("暂不处理", on: view)
        if view.status.stringValue == armed { try key() }
        try await paused(panel, completed: 0)
        passed("marked composition blocks shortcut, automatic resume and explicit Resume")

        for path in ["secondKey", "select", "resign", "sleep", "hide", "field"] {
            try arm()
            try pendingNote(path)
            switch path {
            case "secondKey": try key()
            case "select": try key("a", 0)
            case "resign": panel.windowDidResignKey(Notification(name: NSWindow.didResignKeyNotification, object: window))
            case "sleep": NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.screensDidSleepNotification,
                                                                      object: NSWorkspace.shared)
            case "field":
                try check(window.makeFirstResponder(nil), "end editing")
                try await settle()
                try check(window.makeFirstResponder(view.guidance), "restore note")
            default:
                panel.collapse()
                panel.show()
                try await wait("restore guidance") { window.isKeyWindow && view.guidance.currentEditor() != nil }
            }
            try await paused(panel, completed: 0)
            try check(view.status.stringValue == L10n.t("codex.paused") && noteEditor(view).string.hasPrefix(path),
                      "lost note on " + path)
        }
        try await settle(2080)
        try check(Planner.requests == 1, "late resume after revoke")
        passed("toggle, select, focus loss, display sleep, collapse and leaving the field revoke without discarding")

        try arm()
        try pendingNote("不得使用旧说明")
        try noteEditor(view).string = "默改，" + suffix
        try await paused(panel, completed: 0)
        try arm()
        try pendingNote("不得切换目标")
        view.windows.selectItem(at: 1)
        try await paused(panel, completed: 0)
        view.windows.selectItem(at: 0)
        try check(Planner.requests == 1 && view.input.stringValue == writingGoal, "unchecked context")
        passed("last-moment raw text and selected target checks reject stale guidance")

        try arm()
        try pendingNote("旧要求")
        try await settle(1090)
        try check(view.progress.stringValue == "0/3 · 0:01" && Planner.requests == 1, "early submission")
        let note = "只写一句"
        let start = ContinuousClock.now
        try pendingNote(note)
        try await settle(1160)
        try check(view.progress.stringValue == "0/3 · 0:01" && Planner.requests == 1, "old countdown sent")
        let first = try await next()
        try check(start.duration(to: .now) >= .milliseconds(1980) && material(first)["guidance"]?.string == note &&
                  material(first)["goal"]?.string == writingGoal && !first.prompt.contains(suffix) &&
                  !first.prompt.contains("旧要求") && view.guidance.isHidden && view.guidanceVoice.isHidden &&
                  Planner.requests == 2, "wrong automatic note")
        passed("editing replaces the two-second timer, preserves the original goal and sends only the latest note")

        panel.pauseWriting(id: try offer(panel))
        first.answer(firstItem)
        try await paused(panel, completed: 1)
        try check(try noteEditor(view).string == note && text(view) == firstText, "first item or clean note lost")
        try arm()
        let replacement = "改用问句"
        try pendingNote(replacement)
        try key("\r", 36, command: false)
        let second = try await next()
        try await settle(2140)
        try check(try material(second)["guidance"]?.string == replacement &&
                  material(second)["completed"]?.string == firstText && !second.prompt.contains(suffix) &&
                  Planner.requests == 3 && Planner.pending.isEmpty, "manual Return lost or duplicated note")
        passed("Return during countdown reuses the one resume action and keeps the first item intact")

        panel.pauseWriting(id: try offer(panel))
        second.answer(secondItem)
        try await paused(panel, completed: 2)
        try arm()
        try pendingNote("最后补充")
        try key("\u{1b}", 53, command: false)
        try await settle(2140)
        try check(!panel.hasTask && view.guidance.isHidden && view.guidanceVoice.isHidden && view.guidance.stringValue.isEmpty &&
                  view.versions.numberOfItems == 1 && view.versions.titleOfSelectedItem?.contains("2/3") == true &&
                  text(view) == secondText && Planner.requests == 3 && Planner.pending.isEmpty, "late note after stop")
        passed("Escape cancels countdown and task, retaining only the two completed items")
        panel.hide()

        let other = try await parkedWithEditor()
        defer { other.hide() }
        try changeNote(original, on: other.view)
        try await settle(2100)
        try check(Planner.requests == 4 && other.view.progress.stringValue == "0/3", "unarmed sent")
        try resume(other.view)
        let manual = try await next()
        try check(try material(manual)["guidance"]?.string == original &&
                  material(manual)["goal"]?.string == writingGoal, "ordinary note rewritten")
        other.stop()
        manual.answer(firstItem)
        try await settle()
        try check(!other.hasTask && other.view.versions.isHidden && Planner.pending.isEmpty &&
                  Planner.requests == 5, "stopped job resurrected")
        passed("unarmed manual note remains literal, a late reply cannot resurrect stopped work")
        print("RESULT \(passed) spoken guidance scenarios, \(Planner.requests) synthetic requests, no CLI or AX target")
    }
}

extension QuickActionFlowFixture {
    /// No real UI input or production host. Only the explicit parked
    /// intervals are subtracted from the measured wall-time ceiling.
    static func runActiveTime() async throws {
        let panel = try make(0)
        let view = panel.view
        var held: Planner.Call?
        defer {
            panel.hide()
            held?.continuation.resume(throwing: Planner.Failure.timeout)
            while let abandoned = Planner.pending.popLast() {
                abandoned.continuation.resume(throwing: Planner.Failure.timeout)
            }
        }
        func reading() throws -> Int {
            let label = view.progress.stringValue
            guard let clock = label.components(separatedBy: " · ").last else { throw Failure(reason: "missing time") }
            let values = clock.split(separator: ":").compactMap { Int($0) }
            guard values.count == 2, (0..<60).contains(values[1]) else { throw Failure(reason: "unreadable clock") }
            return values[0] * 60 + values[1]
        }
        let origin = QuickActionPolicy.continuousSeconds
        let plan = try await startItems(panel)
        let token = panel.stopTaskID
        let id = try offer(panel)
        panel.pauseWriting(id: id)
        // A request still in flight counts, even with a pause requested.
        try await settle(1200)
        plan.answer(writingPlan)
        try await paused(panel, completed: 0)
        let waiting = QuickActionPolicy.continuousSeconds
        try await settle(2300)
        let initialPark = QuickActionPolicy.continuousSeconds - waiting
        try resume(view)
        held = try await next()
        guard let first = held else { throw Failure(reason: "first item unavailable") }
        let initial = try reading()
        let wall = QuickActionPolicy.continuousSeconds - origin
        let upper = Int(wall - initialPark + 0.1)
        print("CLOCK first active=\(initial) minimum=1 ceiling=\(upper) parkedMs=\(Int(initialPark * 1000))")
        try check(initial >= 1 && initial <= upper && view.progress.stringValue.hasPrefix("1/3 · ") &&
                  panel.stopTaskID == token && token != nil, "display included time spent paused")
        panel.pauseWriting(id: try offer(panel))
        try await settle(1200)
        first.answer(firstItem)
        held = nil
        try await paused(panel, completed: 1)
        let parked = QuickActionPolicy.continuousSeconds
        view.guidance.stringValue = String(repeating: "x", count: 2049)
        try resume(view)
        try check(view.status.stringValue == L10n.t("codex.guidanceInvalid") && Planner.requests == 2,
                  "invalid note resumed work")
        try await settle(2100)
        let totalParked = initialPark + (QuickActionPolicy.continuousSeconds - parked)
        view.guidance.stringValue = "只写两行"
        try resume(view)
        held = try await next()
        guard let second = held else { throw Failure(reason: "second item unavailable") }
        let repeated = try reading()
        let total = QuickActionPolicy.continuousSeconds - origin
        let limit = Int(total - totalParked + 0.1)
        print("CLOCK second active=\(repeated) minimum=2 ceiling=\(limit) parkedMs=\(Int(totalParked * 1000))")
        try check(repeated >= 2 && repeated <= limit && repeated >= initial && view.progress.stringValue.hasPrefix("2/3 · ") &&
                  panel.stopTaskID == token && Planner.requests == 3, "second pause lost active work or included a parked interval")
        panel.stop()
        second.answer(secondItem)
        held = nil
        try await settle()
        try check(!panel.hasTask && panel.stopTaskID == nil && text(view) == firstText && Planner.requests == 3,
                  "late item altered the stopped version")
        print("PASS two waits excluded, in-flight work counted, one stop identity, retained item one after Stop")
    }
}
