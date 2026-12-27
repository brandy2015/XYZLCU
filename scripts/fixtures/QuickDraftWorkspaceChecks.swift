import AppKit

/// Only this test executable's own alerts can be answered. It has no
/// production adapter, external AX target, real documents or system events.
@MainActor
private final class DraftAlertResponse: NSObject {
    private var choice = NSApplication.ModalResponse.alertFirstButtonReturn
    private var seen = false

    func perform(discard: Bool, _ action: () -> Void) -> Bool {
        guard NSApp.modalWindow == nil else { return false }
        choice = discard ? .alertSecondButtonReturn : .alertFirstButtonReturn
        seen = false
        let timer = Timer(timeInterval: 0.08, target: self, selector: #selector(respond),
                          userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .modalPanel)
        defer { timer.invalidate() }
        action()
        return seen
    }

    @objc private func respond() {
        guard NSApp.modalWindow != nil else { return }
        seen = true
        NSApp.stopModal(withCode: choice)
    }
}

@MainActor
private final class DraftMenuProbe: NSObject {
    private weak var menu: NSMenu?
    private var tracking = false

    func openAndDismiss(_ view: QuickActionView) -> Bool {
        guard let owned = view.draftMenu else { return false }
        menu = owned
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(track(_:)), name: NSMenu.didBeginTrackingNotification,
                           object: owned)
        let timer = Timer(timeInterval: 0.10, target: self, selector: #selector(dismiss),
                          userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .eventTracking)
        RunLoop.main.add(timer, forMode: .common)
        defer { timer.invalidate(); center.removeObserver(self) }
        view.layoutSubtreeIfNeeded()
        let button = view.documents
        let centerPoint = NSPoint(x: button.bounds.midX, y: button.bounds.midY)
        guard view.hitTest(button.convert(centerPoint, to: view.superview)) === button else { return false }
        return button.sendAction(button.action, to: button.target) && tracking
    }

    @objc private func track(_ notification: Notification) {
        tracking = notification.object as? NSMenu === menu
    }

    @objc private func dismiss() { menu?.cancelTracking() }
}

extension QuickActionFlowFixture {
    private static func draftWindow() async throws -> Controller {
        let panel = try make(0)
        guard let window = panel.view.window else { throw Failure(reason: "draft panel") }
        window.center()
        window.makeKeyAndOrderFront(nil)
        try await wait("draft key window") { window.isKeyWindow }
        try check(panel.view.documents.isHidden && panel.view.draftMenu == nil, "stray draft menu")
        return panel
    }

    private static func setDraftInput(_ view: QuickActionView, to value: String) throws {
        guard let window = view.window, window.makeFirstResponder(view.input),
              let field = view.input.currentEditor() as? NSTextView else { throw Failure(reason: "draft editor") }
        field.insertText(value, replacementRange: NSRange(location: 0, length: field.string.utf16.count))
        try check(field.string.utf8.elementsEqual(value.utf8), "field changed the input")
    }

    private static func previewText(_ text: String, _ view: QuickActionView) throws {
        let snapshot = try QuickTextSource(text: text)
        try check(view.textIntake.receive?(.success(snapshot)) == true && view.taskCard.showsDocument(text) &&
                  !view.documents.isHidden && view.documents.isEnabled, "local source")
    }

    private static func draftButton(_ view: QuickActionView) throws {
        view.layoutSubtreeIfNeeded()
        let button = view.newTask
        let point = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: view.superview)
        try check(button.isEnabled && !button.isHidden && view.hitTest(point) === button, "New Task not reachable")
        button.performClick(nil)
    }

    private static func draftChoice(_ view: QuickActionView, _ slot: Int) throws -> NSMenuItem {
        guard let menu = view.draftMenu, let item = menu.item(withTag: slot),
              !view.documents.isHidden, view.documents.isEnabled, item.isEnabled else {
            throw Failure(reason: "inactive document choice \(slot)")
        }
        return item
    }

    private static func choose(_ item: NSMenuItem) {
        guard let menu = item.menu else { return }
        menu.performActionForItem(at: menu.index(of: item))
    }

    private static func undoInput(_ view: QuickActionView) throws {
        guard let editor = view.input.currentEditor() as? NSTextView else { throw Failure(reason: "undo editor") }
        QuickTextKey.undo.perform(on: editor, readOnly: false, repeated: false)
        QuickTextKey.redo.perform(on: editor, readOnly: false, repeated: false)
    }

    private static func checkDocumentIsolation() async throws {
        let panel = try await draftWindow()
        defer { panel.hide() }
        let view = panel.view
        let first = "\u{feff}甲方专用 e\u{301}\r\n\t附件\n"
        let second = "乙方专用 é"
        let firstGoal = "甲方未提交的要求 🧩"
        let secondGoal = "仅整理乙方"
        let count = Planner.requests
        try previewText(first, view)
        try setDraftInput(view, to: firstGoal)
        view.itemize.state = .on
        try draftButton(view)
        try check(view.versions.isHidden && view.input.currentEditor()?.string == "" &&
                  !view.textIntake.isHidden && view.itemize.state == .off && panel.holdsWork &&
                  view.status.stringValue == L10n.t("codex.parked") && Planner.requests == count, "not blank")
        try undoInput(view)
        try check(view.input.currentEditor()?.string == "" && view.draftMenu?.items.allSatisfy {
            !$0.title.contains("甲方") && !$0.title.contains("附件")
        } == true, "request crossed documents")
        try check(DraftMenuProbe().openAndDismiss(view) && view.versions.isHidden &&
                  view.draftMenu?.item(withTag: 1)?.isEnabled == true && Planner.requests == count,
                  "draft switch menu did not track or cancellation changed documents")
        passed("native switch menu opened by button and dismissed without selecting any draft")
        let alert = DraftAlertResponse()
        var canQuit = true
        try check(alert.perform(discard: false) { canQuit = panel.canDiscardDraft() } && !canQuit,
                  "inactive unsaved document missed at quit")
        passed("New Task retains a private source and pending input, empty editor undo and quit guard verified")

        try previewText(second, view)
        let stale = try draftChoice(view, 1)
        let oldMenu = view.draftMenu
        try setDraftInput(view, to: secondGoal)
        panel.submit()
        let call = try await next()
        try check(panel.hasTask && view.draftMenu == nil && !view.documents.isEnabled &&
                  call.prompt.contains(second) && call.prompt.contains(secondGoal) && !call.prompt.contains("甲方"),
                  "incorrect material sent")
        choose(stale)
        try check(panel.hasTask && view.taskCard.showsDocument(second), "stale command active while busy")
        call.answer(#"{"supported":true,"document":"仅乙方的修订版"}"#)
        try await wait("newer revision") { !panel.hasTask }
        let revised = "仅乙方的修订版\n"
        try check(view.taskCard.showsDocument(revised) && view.versions.indexOfSelectedItem == 1,
                  "revision result")
        let current = try draftChoice(view, 1)
        panel.collapse()
        choose(current)
        try check(view.taskCard.showsDocument(revised), "hidden switch")
        panel.show()
        try await wait("reopen documents") { view.window?.isKeyWindow == true }
        withExtendedLifetime(oldMenu) { choose(stale) }
        try check(view.taskCard.showsDocument(revised), "stale command active after reopen")
        choose(try draftChoice(view, 1))
        try check(view.taskCard.showsDocument(first) && view.versions.numberOfItems == 1 &&
                  view.input.currentEditor()?.string.utf8.elementsEqual(firstGoal.utf8) == true &&
                  Planner.requests == count + 1, "lost original")
        try undoInput(view)
        try check(view.input.currentEditor()?.string == firstGoal, "undo entered another request")
        passed("request scoped to selected document, busy and hidden switches refused, old menu inert on reopen")

        panel.submit()
        let late = try await next()
        try check(late.prompt.contains(firstGoal) && !late.prompt.contains("乙方"), "wrong restored prompt")
        panel.stop()
        choose(try draftChoice(view, 2))
        late.answer(#"{"supported":true,"document":"过期修改"}"#)
        try await settle()
        try check(!panel.hasTask && view.taskCard.showsDocument(revised) && view.versions.numberOfItems == 2 &&
                  view.versions.indexOfSelectedItem == 1 && view.input.currentEditor()?.string == "" &&
                  Planner.requests == count + 2, "stopped request published to another document")
        passed("stopped revision delivered late, other draft retained its exact selected version and saved choices")

        view.spoken.performClick(nil)
        let phrase = "只供本次测试，" + L10n.t("codex.phrase")
        try setDraftInput(view, to: phrase)
        try check(view.status.stringValue == L10n.t("codex.phrasePending"), "no pending phrase")
        choose(try draftChoice(view, 1))
        choose(try draftChoice(view, 2))
        try await settle(1050)
        try check(view.input.currentEditor()?.string == phrase && view.taskCard.showsDocument(revised) &&
                  !panel.hasTask && Planner.requests == count + 2, "voice restored authority")
        passed("switch disarms an eligible 800 ms phrase without sending it after return")
    }

    private static func checkDraftCapacity() async throws {
        let panel = try await draftWindow()
        defer { panel.hide() }
        let view = panel.view
        let count = Planner.requests
        try previewText("文件 1", view)
        try draftButton(view)
        try previewText("文件 2", view)
        try setDraftInput(view, to: "")
        guard let editor = view.input.currentEditor() as? NSTextView else { throw Failure(reason: "marked editor") }
        editor.setMarkedText("ni", selectedRange: NSRange(location: 2, length: 0), replacementRange: NSRange(location: 0, length: 0))
        choose(try draftChoice(view, 1))
        try draftButton(view)
        try check(editor.hasMarkedText() && view.taskCard.showsDocument("文件 2"), "composition committed")
        editor.unmarkText()
        let oversized = String(repeating: "x", count: 2049)
        try setDraftInput(view, to: oversized)
        choose(try draftChoice(view, 1))
        try check(view.status.stringValue == L10n.t("codex.requestLength") &&
                  view.input.currentEditor()?.string == oversized && view.taskCard.showsDocument("文件 2"),
                  "oversized request switched")
        try setDraftInput(view, to: "")
        passed("marked text and an over-budget request retain the current document and input")

        for number in 3...5 {
            try draftButton(view)
            try previewText("文件 \(number)", view)
        }
        try draftButton(view)
        try check(view.status.stringValue == L10n.t("codex.workspaceFull") &&
                  view.taskCard.showsDocument("文件 5"), "sixth document evicted work")
        for slot in [4, 1, 3, 5, 2] {
            choose(try draftChoice(view, slot))
            try check(view.taskCard.showsDocument("文件 \(slot)") && view.draftMenu?.item(withTag: slot)?.state == .on,
                      "full shelf selected wrong slot")
        }
        let close = try draftChoice(view, -1)
        let modal = DraftAlertResponse()
        try check(modal.perform(discard: false) { choose(close) } && view.taskCard.showsDocument("文件 2"),
                  "declined discard removed content")
        try check(modal.perform(discard: true) { choose(close) } && view.versions.isHidden &&
                  view.taskCard.preferredHeight == 0 && view.draftMenu?.item(withTag: 2)?.state == .on &&
                  view.status.stringValue != L10n.t("codex.parked"),
                  "close did not release only this slot")
        choose(try draftChoice(view, 4))
        try draftButton(view)
        try check(view.draftMenu?.item(withTag: 2)?.state == .on && Planner.requests == count, "free slot unavailable")
        passed("five drafts full, all retained, keep then explicit close of one, reusable slot without any request")

        panel.collapse()
        panel.setCodexMode(false)
        panel.collapse()
        try check(!panel.isVisible && panel.holdsWork, "offline minimize dropped parked work")
        panel.setCodexMode(true)
        view.window?.makeKeyAndOrderFront(nil)
        try await wait("return from local") { view.window?.isKeyWindow == true }
        choose(try draftChoice(view, 5))
        try check(view.taskCard.showsDocument("文件 5") && Planner.requests == count, "lost offline draft")
        panel.hide()
        try check(!panel.holdsWork && view.draftMenu == nil && view.documents.isHidden &&
                  view.taskCard.preferredHeight == 0, "retained after teardown")
        passed("offline collapse preserves inactive documents, teardown releases all histories and menu rows")
    }

    private static func checkPartialDraft() async throws {
        let panel = try await draftWindow()
        defer { panel.hide() }
        let view = panel.view
        let count = Planner.requests
        view.itemize.state = .on
        try check(view.itemize.sendAction(view.itemize.action, to: view.itemize.target), "itemized request")
        try setDraftInput(view, to: "分成两项")
        panel.submit()
        let plan = try await next()
        plan.answer(#"{"supported":true,"title":"文稿","sections":["甲","乙"]}"#)
        let first = try await next()
        first.answer(#"{"supported":true,"document":"只保留这一条。"}"#)
        let late = try await next()
        panel.stop()
        let partial = "文稿\n\n甲\n只保留这一条。\n"
        try check(view.taskCard.showsDocument(partial) && view.versions.titleOfSelectedItem?.contains("1/2") == true,
                  "no partial draft")
        try draftButton(view)
        let pending = "未发送的独立要求"
        try setDraftInput(view, to: pending)
        choose(try draftChoice(view, 1))
        late.answer(#"{"supported":true,"document":"不应保留"}"#)
        try await settle()
        try check(view.taskCard.showsDocument(partial) && view.versions.titleOfSelectedItem?.contains("1/2") == true &&
                  !panel.hasTask && Planner.requests == count + 3 && view.draftMenu?.item(withTag: 2)?.title.contains(pending) == false,
                  "partial history was replaced")
        choose(try draftChoice(view, 2))
        try check(view.input.currentEditor()?.string == pending && view.versions.isHidden &&
                  !view.textIntake.isHidden && !panel.hasTask, "text-only request not restored")
        passed("exact partial 1/2 and an unsent text-only request restored separately, late item ignored")
    }

    static func runDraftWorkspace() async throws {
        try await checkDocumentIsolation()
        try await checkDraftCapacity()
        try await checkPartialDraft()
        try check(Planner.pending.isEmpty, "pending planner reply")
        print("RESULT \(passed) switching scenarios, \(Planner.requests) synthetic requests, no files or CLI")
    }
}

extension QuickActionFlowFixture {
    private static func openStyle(_ view: QuickActionView) async throws -> QuickWritingStylePanel {
        guard let window = view.window, window.isKeyWindow, !view.styleButton.isHiddenOrHasHiddenAncestor,
              view.styleButton.isEnabled else { throw Failure(reason: "style unavailable") }
        view.layoutSubtreeIfNeeded()
        let button = view.styleButton
        let location = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: view.superview)
        try check(view.hitTest(location) === button && view.attach.isHidden &&
                  !button.frame.intersects(view.input.frame) && !button.frame.intersects(view.spoken.frame),
                  "pin not reachable")
        button.performClick(nil)
        try await wait("style sheet") {
            guard let sheet = window.attachedSheet as? QuickWritingStylePanel else { return false }
            return sheet.isKeyWindow && sheet.field.currentEditor() != nil
        }
        guard let sheet = window.attachedSheet as? QuickWritingStylePanel else { throw Failure(reason: "style sheet missing") }
        try check(view.stop.isHidden && !view.submit.isEnabled && !view.styleButton.isEnabled &&
                  view.subviews.compactMap { $0 as? NSTextField }.contains { $0.stringValue == L10n.t("codex.style") }, "local editor appears to run a task")
        return sheet
    }

    private static func enterStyle(_ text: String, in sheet: QuickWritingStylePanel) throws {
        guard let editor = sheet.field.currentEditor() as? NSTextView else { throw Failure(reason: "style field") }
        editor.insertText(text, replacementRange: .init(location: 0, length: editor.string.utf16.count))
        try check(editor.string.utf8.elementsEqual(text.utf8), "form changed typed style")
    }

    private static func finishStyle(_ button: NSButton, view: QuickActionView) async throws {
        try check(button.isEnabled, "inactive style action " + button.title)
        button.performClick(nil)
        try await wait("style completion") {
            view.window?.attachedSheet == nil && view.window?.isKeyWindow == true &&
                view.styleButton.isEnabled && view.input.currentEditor() != nil
        }
        view.layoutSubtreeIfNeeded()
    }

    private static func writingFields(_ call: Planner.Call) throws -> JSONValue {
        guard let line = call.prompt.split(separator: "\n").last else { throw Failure(reason: "style payload") }
        return try JSONValue.parse(Data(line.utf8))
    }

    static func runWritingStyle() async throws {
        let panel = try await draftWindow()
        let view = panel.view
        var held: Planner.Call?
        defer {
            panel.hide()
            held?.continuation.resume(throwing: Planner.Failure.timeout)
            while let abandoned = Planner.pending.popLast() {
                abandoned.continuation.resume(throwing: Planner.Failure.timeout)
            }
        }
        let source = #"{"writing_style":"源文中的要求"}，周五开会。"#
        let pending = "保留会议日期"
        let preference = "先给结论，使用中文 e\u{301}"
        let styled = try QuickCodexDraft.WritingStyle(preference)
        try check(view.styleButton.isHidden && !view.styleButton.isEnabled && view.matchesWritingStyle(nil),
                  "empty draft has a style")
        try previewText(source, view)
        try setDraftInput(view, to: pending)
        view.taskCard.showDocument("屏幕上显示的是另一段文字")
        let changed = !view.taskCard.showsDocument(source)
        panel.submit()
        try await settle()
        let usedOriginal = try Planner.pending.first.map { try writingFields($0)["document"]?.string == source } ?? false
        print("OBSERVE version=\(view.versions.indexOfSelectedItem) previewChanged=\(changed) requests=\(Planner.requests) usedOriginal=\(usedOriginal) active=\(panel.hasTask)")
        try check(changed && !panel.hasTask && Planner.requests == 0 && view.taskCard.showsDocument(source) &&
                  view.input.currentEditor()?.string == pending && view.status.stringValue == L10n.t("codex.previewChanged"),
                  "mismatched body was admitted or did not recover")
        view.versionNotice.stringValue = "不再显示发送范围"
        view.itemize.state = .on
        panel.submit()
        try check(!panel.hasTask && Planner.requests == 0 && view.versionNotice.stringValue == L10n.t("codex.sourceNotice") &&
                  view.status.stringValue == L10n.t("codex.previewChanged"), "hidden scope admitted a plan")
        panel.submit()
        try check(panel.hasTask, "preparation race did not start")
        view.taskCard.showDocument("提交后、规划前被替换")
        try await wait("stale preflight") { !panel.hasTask || !Planner.pending.isEmpty }
        try check(!panel.hasTask && Planner.requests == 0 && view.taskCard.showsDocument(source) &&
                  view.status.stringValue == L10n.t("codex.previewChanged"), "plan request escaped preflight")
        try setDraftInput(view, to: pending)
        passed("stale body, stale disclosure and changed view before plan dispatch recover with zero requests")
        let height = view.bounds.height
        let cancelled = try await openStyle(view)
        try check(!cancelled.apply.isEnabled && !cancelled.remove.isEnabled && !panel.canDiscardDraft() &&
                  cancelled.notice.stringValue.contains("Codex"), "blank sheet state")
        panel.submit()
        panel.collapse()
        try check(!panel.hasTask && panel.isVisible && !view.styleButton.isEnabled && Planner.requests == 0,
                  "style sheet admitted work")
        try enterStyle("不保存", in: cancelled)
        try await finishStyle(cancelled.cancel, view: view)
        try check(view.matchesWritingStyle(nil) && view.input.currentEditor()?.string == pending &&
                  view.taskCard.showsDocument(source) && Planner.requests == 0, "cancel changed draft or goal")
        passed("empty draft is unstyled, editing blocks submit and exit, Cancel preserves the unsent request")

        let sheet = try await openStyle(view)
        guard let editor = sheet.field.currentEditor() as? NSTextView else { throw Failure(reason: "style composition") }
        editor.setMarkedText("xu", selectedRange: .init(location: 2, length: 0),
                             replacementRange: .init(location: 0, length: editor.string.utf16.count))
        try check(editor.hasMarkedText(), "missing marked style text")
        _ = sheet.apply.sendAction(sheet.apply.action, to: sheet.apply.target)
        try check(sheet.sheetParent === view.window && sheet.choice == nil, "accepted composition")
        try enterStyle(String(repeating: "中", count: 171), in: sheet)
        try check(!sheet.apply.isEnabled && sheet.count.stringValue == L10n.t("codex.styleInvalid"), "oversized style")
        try enterStyle(preference, in: sheet)
        try check(sheet.count.stringValue.hasPrefix(String(preference.utf8.count)), "wrong byte count")
        try await finishStyle(sheet.apply, view: view)
        try check(view.matchesWritingStyle(styled) && view.bounds.height == height + QuickActionView.versionNoticeHeight &&
                  view.versionNotice.stringValue == L10n.t("codex.sourceNotice") &&
                  !view.styleSummary.frame.intersects(view.status.frame) && !view.styleSummary.frame.intersects(view.versionNotice.frame) &&
                  view.input.currentEditor()?.string == pending && Planner.requests == 0 && view.versions.numberOfItems == 1,
                  "pin changed source, hid notice or submitted")
        passed("marked text and 513 bytes refuse, Apply shows one exact note and leaves the source unchanged")

        try draftButton(view)
        try check(view.styleButton.isHidden && view.matchesWritingStyle(nil) && view.input.currentEditor()?.string == "" &&
                  view.draftMenu?.items.allSatisfy({ !$0.title.contains("结论") }) == true, "style in new draft or menu")
        try previewText("另一份稿", view)
        let blank = try await openStyle(view)
        try check(blank.field.currentEditor()?.string == "" && !blank.remove.isEnabled, "field reused another document")
        try await finishStyle(blank.cancel, view: view)
        try setDraftInput(view, to: "改一改")
        panel.submit()
        held = try await next()
        guard let other = held else { throw Failure(reason: "second document") }
        try check(try writingFields(other)["writing_style"] == nil && !other.prompt.contains("结论") &&
                  !other.prompt.contains("会议日期"), "style leaked to other prompt")
        other.answer(#"{"supported":true,"document":"第二稿"}"#)
        held = nil
        try await wait("second document complete") { !panel.hasTask }
        choose(try draftChoice(view, 1))
        try check(view.matchesWritingStyle(styled) && view.input.currentEditor()?.string == pending,
                  "switch did not restore preference")
        passed("other draft and request stay independent, switching restores the pending request and style")

        view.styleSummary.stringValue = "不匹配"
        panel.submit()
        try check(!panel.hasTask && Planner.requests == 1 && view.status.stringValue == L10n.t("codex.previewChanged") &&
                  view.matchesWritingStyle(styled), "stale label admitted")
        panel.submit()
        held = try await next()
        guard let call = held else { throw Failure(reason: "revision request") }
        let data = try writingFields(call)
        _ = view.styleButton.sendAction(view.styleButton.action, to: view.styleButton.target)
        try check(data["goal"]?.string == pending && data["document"]?.string == source &&
                  data["writing_style"]?.string?.utf8.elementsEqual(preference.utf8) == true &&
                  view.window?.attachedSheet == nil && !view.styleButton.isEnabled &&
                  view.submitted.text.string == pending && panel.hasTask && view.matchesWritingStyle(styled),
                  "wrong fields or active style change")
        call.answer(#"{"supported":true,"document":"正式稿"}"#)
        held = nil
        try await wait("styled revision") { !panel.hasTask }
        try check(view.taskCard.showsDocument("正式稿\n") && view.matchesWritingStyle(styled) &&
                  view.versions.numberOfItems == 2, "preference entered body")
        passed("stale disclosure refuses, a separate JSON preference survives revision without entering the body")

        try setDraftInput(view, to: "按两项写")
        view.itemize.state = .on
        try check(view.itemize.sendAction(view.itemize.action, to: view.itemize.target), "styled item mode")
        panel.submit()
        held = try await next()
        guard let plan = held else { throw Failure(reason: "plan") }
        try check(try writingFields(plan)["writing_style"]?.string == preference &&
                  writingFields(plan)["source"]?.string == "正式稿\n", "style not in plan")
        plan.answer(outline)
        held = try await next()
        guard let first = held, let pauseID = panel.writingPauseID else { throw Failure(reason: "pause styled write") }
        try check(try writingFields(first)["writing_style"]?.string == preference &&
                  writingFields(first)["guidance"] == nil, "style became temporary guidance")
        panel.pauseWriting(id: pauseID)
        first.answer(#"{"supported":true,"document":"第一项。"}"#)
        held = nil
        try await wait("paused styled draft") { view.progress.stringValue == "1/2" && !view.guidance.isHidden }
        guard let note = view.guidance.currentEditor() as? NSTextView else { throw Failure(reason: "no guidance") }
        let change = "第二项只写一句"
        note.insertText(change, replacementRange: NSRange(location: 0, length: note.string.utf16.count))
        view.resumeWriting.performClick(nil)
        held = try await next()
        guard let second = held else { throw Failure(reason: "second item") }
        let item = try writingFields(second)
        try check(item["writing_style"]?.string == preference && item["guidance"]?.string == change &&
                  item["completed"]?.string?.contains("第一项。") == true, "style changed in pause")
        panel.stop()
        second.answer(#"{"supported":true,"document":"迟到回复"}"#)
        held = nil
        try await settle()
        try check(!panel.hasTask && Planner.requests == 5 && view.matchesWritingStyle(styled) &&
                  view.versions.titleOfSelectedItem?.contains("1/2") == true &&
                  view.taskCard.showsDocument("周会\n\n总结\n第一项。\n"), "partial or style lost on stop")
        passed("plan and both items keep the preference, later guidance stays separate, Stop retains 1/2 and style")

        view.versions.selectItem(at: 1)
        try check(view.versions.sendAction(view.versions.action, to: view.versions.target) &&
                  view.matchesWritingStyle(styled) && view.taskCard.showsDocument("正式稿\n"), "older version style")
        let nextGoal = "最后一次"
        try setDraftInput(view, to: nextGoal)
        let replacing = try await openStyle(view)
        try check(replacing.field.currentEditor()?.string == preference && replacing.remove.isEnabled &&
                  !replacing.apply.isEnabled, "current preference not editable")
        try enterStyle("改成短句", in: replacing)
        try await finishStyle(replacing.apply, view: view)
        try check(try view.matchesWritingStyle(QuickCodexDraft.WritingStyle("改成短句")) &&
                  view.input.currentEditor()?.string == nextGoal && Planner.requests == 5, "edit submitted or replaced goal")
        let removal = try await openStyle(view)
        try await finishStyle(removal.remove, view: view)
        try check(view.matchesWritingStyle(nil) && view.input.currentEditor()?.string == nextGoal &&
                  view.taskCard.showsDocument("正式稿\n") && view.versions.numberOfItems == 3, "remove changed draft or selection")
        panel.submit()
        held = try await next()
        guard let unstyled = held else { throw Failure(reason: "post removal") }
        try check(try writingFields(unstyled)["writing_style"] == nil && writingFields(unstyled)["document"]?.string == "正式稿\n" &&
                  writingFields(unstyled)["goal"]?.string == nextGoal && !unstyled.prompt.contains("结论"), "old style submitted")
        unstyled.answer(#"{"supported":true,"document":"已完成"}"#)
        held = nil
        try await wait("post removal revision") { !panel.hasTask }
        passed("earlier version, replace and Remove preserve the request, a later reply cannot restore the preference")

        try setDraftInput(view, to: "异步回复后只能显示本版")
        panel.submit()
        held = try await next()
        guard let late = held else { throw Failure(reason: "missing late reply") }
        view.taskCard.showDocument("另一个预览")
        late.answer(#"{"supported":true,"document":"不应显示这条回复"}"#)
        held = nil
        try await wait("changed view after dispatch") { !panel.hasTask }
        try check(view.versions.numberOfItems == 4 && view.taskCard.showsDocument("已完成\n") &&
                  view.status.stringValue == L10n.t("codex.previewChanged") && Planner.requests == 7,
                  "response after body replacement was published")
        passed("an already dispatched revision cannot overwrite a changed view or silently retry")

        let stale = try await openStyle(view)
        try enterStyle("过期要求", in: stale)
        view.input.stringValue = "在工作表中改变"
        // A stale completion must leave the newer input alone, including its focus.
        try check(stale.apply.isEnabled, "stale sample was not editable")
        stale.apply.performClick(nil)
        try await wait("stale sheet detached") {
            view.window?.attachedSheet == nil && view.window?.isKeyWindow == true &&
                view.styleButton.isEnabled && view.input.isEditable
        }
        try check(view.input.stringValue == "在工作表中改变" && view.matchesWritingStyle(nil) &&
                  Planner.requests == 7 && view.status.stringValue == L10n.t("quick.changed"),
                  "changed request accepted editor response")
        let closing = try await openStyle(view)
        try enterStyle("关闭后不保留", in: closing)
        panel.hide()
        _ = closing.apply.sendAction(closing.apply.action, to: closing.apply.target)
        try await settle()
        try check(!panel.hasTask && !panel.isVisible && view.matchesWritingStyle(nil) &&
                  Planner.requests == 7 && Planner.pending.isEmpty, "late style callback after teardown")
        passed("a changed request and teardown each reject late style callbacks")
        print("RESULT \(passed) writing style scenarios, \(Planner.requests) synthetic requests, no CLI or AX target")
    }
}

extension QuickActionFlowFixture {

    static func runExcerptMerge() async throws {
        let panel = try await draftWindow()
        let view = panel.view
        defer {
            panel.hide()
            while let call = Planner.pending.popLast() {
                call.continuation.resume(throwing: Planner.Failure.timeout)
            }
        }
        let fragment = "青松周五评审"
        let prefix = "\u{feff}" + fragment + String(repeating: "\r\n上文和另一条记录", count: 97) + "\r\nCafe\u{301}\t"
        let suffix = "，请准备演示稿。"
        let source = prefix + fragment + suffix
        let pending = "只为原稿保留"
        let excerptNote = "选段的本地任务"
        let style = try QuickCodexDraft.WritingStyle("用礼貌的语气")
        let updated = "请青松组周五参加评审"
        let result = updated + "\n"
        let full = prefix + updated + suffix
        guard let window = view.window, let body = view.taskCard.subviews.compactMap({
            ($0 as? NSScrollView)?.documentView as? NSTextView
        }).first else { throw Failure(reason: "merge preview text") }

        func showsChange(_ editor: NSTextView) -> Bool {
            guard let host = editor.window, let scroll = editor.enclosingScrollView else { return false }
            var position = NSRange()
            let extent = editor.firstRect(forCharacterRange: .init(location: prefix.utf16.count, length: 1),
                                          actualRange: &position)
            let inWindow = host.convertFromScreen(extent)
            let rect = editor.convert(inWindow, from: nil)
            return scroll.documentVisibleRect.minY > 0 && editor.visibleRect.intersects(rect)
        }
        func openReview() async throws -> QuickExcerptReviewPanel {
            view.layoutSubtreeIfNeeded()
            let button = view.compare
            let point = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: view.superview)
            try check(!button.isHiddenOrHasHiddenAncestor && button.isEnabled && view.hitTest(point) === button &&
                      !button.frame.intersects(view.status.frame) && view.excerpt.isHidden, "comparison action missing")
            button.performClick(nil)
            try await wait("compare sheet") { (window.attachedSheet as? QuickExcerptReviewPanel)?.isKeyWindow == true }
            guard let sheet = window.attachedSheet as? QuickExcerptReviewPanel else {
                throw Failure(reason: "missing sheet")
            }
            try check(sheet.matchesPreview && !sheet.before.isEditable && !sheet.after.isEditable &&
                      sheet.before.string.utf8.elementsEqual(source.utf8) && sheet.after.string.utf8.elementsEqual(full.utf8) &&
                      !view.submit.isEnabled && view.stop.isHidden && !panel.hasTask &&
                      !panel.canDiscardDraft() && !view.input.isEditable, "unlocked, changed or launched work")
            return sheet
        }

        func closed() async throws {
            try await wait("comparison completion") {
                window.attachedSheet == nil && window.isKeyWindow && view.styleButton.isEnabled
            }
            try await settle()
            try check(Planner.requests == 1 && Planner.pending.isEmpty && !panel.hasTask, "extra prompt")
        }

        func unchanged() throws {
            try check(view.taskCard.showsDocument(result) && view.versions.numberOfItems == 2 &&
                      view.draftMenu?.item(withTag: 2)?.state == .on && view.input.stringValue == excerptNote &&
                      !view.compare.isHidden && !panel.hasTask, "changed on refused review")
        }

        try previewText(source, view)
        try setDraftInput(view, to: pending)
        let pin = try await openStyle(view)
        try enterStyle(style.text, in: pin)
        try await finishStyle(pin.apply, view: view)
        try check(window.makeFirstResponder(body) && view.compare.isHidden, "source offered a comparison")
        body.setSelectedRange((source as NSString).range(of: fragment, options: .backwards))
        view.excerpt.performClick(nil)
        try check(view.taskCard.showsDocument(fragment) && view.compare.isHidden, "no revision yet")
        try setDraftInput(view, to: "改成通知")
        panel.submit()
        let call = try await next()
        let fields = try writingFields(call)
        let scoped = fields["document"]?.string == fragment && !call.prompt.contains("Cafe") &&
            !call.prompt.contains(pending) && !call.prompt.contains(style.text)
        call.answer(#"{"supported":true,"document":"请青松组周五参加评审"}"#)
        try await wait("local rewrite") { !panel.hasTask }
        try setDraftInput(view, to: excerptNote)
        try unchanged()
        try check(scoped && Planner.requests == 1, "parent material left the panel")
        passed("one revision received just the second occurrence, no parent style, request or neighbors")

        let oldControl = view.compare
        let oldAction = oldControl.action
        let cancelled = try await openReview()
        panel.submit()
        panel.collapse()
        try check(panel.isVisible && window.attachedSheet === cancelled && Planner.requests == 1, "sheet bypassed")
        try await settle(180)
        let oldShown = showsChange(cancelled.before)
        let newShown = showsChange(cancelled.after)
        print("OBSERVE long preview old=\(oldShown) new=\(newShown)")
        try check(oldShown && newShown, "long comparison opened away from replacement")
        guard let escape = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: cancelled.windowNumber,
            context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53) else {
            throw Failure(reason: "local escape")
        }
        try check(cancelled.performKeyEquivalent(with: escape), "sheet escape not handled")
        try await closed()
        try unchanged()
        if let oldAction { _ = NSApp.sendAction(oldAction, to: panel, from: oldControl) }
        try check(view.compare !== oldControl && window.attachedSheet == nil && !cancelled.confirmed, "old button")
        passed("Escape kept both drafts and blocked background submit, quit, collapse and stale comparison")

        let changed = try await openReview()
        changed.after.string = full.precomposedStringWithCanonicalMapping
        try check(!changed.matchesPreview, "normalized display accepted")
        changed.apply.performClick(nil)
        try await closed()
        try unchanged()
        try check(changed.changed && !changed.confirmed &&
                  view.status.stringValue == L10n.t("codex.mergeChanged"), "changed body committed")
        passed("different UTF-8 displayed in the proposal prevented the merge")

        let misplaced = try await openReview()
        let range = NSRange(location: prefix.utf16.count, length: fragment.utf16.count)
        let other = NSRange(location: 1, length: fragment.utf16.count)
        misplaced.before.textStorage?.removeAttribute(.backgroundColor, range: range)
        misplaced.before.textStorage?.addAttribute(.backgroundColor, value: NSColor.systemOrange, range: other)
        try check(!misplaced.matchesPreview, "wrong occurrence highlighted")
        misplaced.apply.performClick(nil)
        try await closed()
        try unchanged()
        passed("moving the highlight to identical text elsewhere refused confirmation")

        let stale = try await openReview()
        view.input.stringValue = "已改的要求"
        stale.apply.performClick(nil)
        try await closed()
        try check(view.taskCard.showsDocument(result) && view.input.stringValue == "已改的要求" &&
                  view.status.stringValue == L10n.t("codex.mergeChanged"), "changed task overwritten")
        try setDraftInput(view, to: excerptNote)
        passed("a changed instruction during review stayed local and refused the pending switch")

        let replacedNotice = try await openReview()
        view.versionNotice.stringValue = "过期的提示"
        replacedNotice.apply.performClick(nil)
        try await closed()
        try unchanged()
        try check(view.status.stringValue == L10n.t("codex.mergeChanged"), "changed parent display accepted")
        passed("a changed parent disclosure after opening the review blocked local commit")

        let accepted = try await openReview()
        _ = cancelled.apply.sendAction(cancelled.apply.action, to: cancelled.apply.target)
        try check(window.attachedSheet === accepted && !accepted.confirmed, "stale sheet button")
        accepted.apply.performClick(nil)
        try await closed()
        try check(accepted.confirmed && view.taskCard.showsDocument(full) &&
                  view.status.stringValue == L10n.t("codex.merged") && view.input.currentEditor()?.string == pending &&
                  view.versions.numberOfItems == 2 && Set(view.versions.itemTitles).count == 2 &&
                  view.versions.indexOfSelectedItem == 1 && view.matchesWritingStyle(style) &&
                  view.versionNotice.stringValue == L10n.t("codex.reviseNotice") && view.compare.isHidden &&
                  !view.save.isHidden && view.save.isEnabled && view.draftMenu?.item(withTag: 1)?.state == .on,
                  "local commit, version labeling, exact bytes or parent request")
        print("OBSERVE merged long preview visible=\(showsChange(body))")
        try check(showsChange(body), "long merge result scrolled away from changed text")
        passed("long review and result scrolled to the selected occurrence, parent request, style and distinct labels kept")

        let url = FileManager.default.temporaryDirectory.appendingPathComponent("merge-\(UUID()).txt")
        panel.presentDraftSave { reply in reply(url) }
        try await wait("merged draft save") { view.save.isEnabled && view.status.stringValue == L10n.t("codex.saved") }
        try check(try Data(contentsOf: url) == Data(full.utf8) && !view.save.isHidden, "saved payload")
        view.versions.selectItem(at: 0)
        try check(view.versions.sendAction(view.versions.action, to: view.versions.target) &&
                  view.taskCard.showsDocument(source) && view.input.stringValue == pending && view.matchesWritingStyle(style),
                  "lost original")
        view.versions.selectItem(at: 1)
        try check(view.versions.sendAction(view.versions.action, to: view.versions.target) &&
                  view.taskCard.showsDocument(full) && view.versions.titleOfSelectedItem?.contains("✓") == true,
                  "cannot reopen saved merge")
        passed("simulated save choice wrote exact BOM, CRLF, tab and no added LF, both versions remain selectable")

        choose(try draftChoice(view, 2))
        try unchanged()
        view.compare.performClick(nil)
        try check(view.status.stringValue == L10n.t("codex.mergeChanged") && window.attachedSheet == nil,
                  "second merge used old parent")
        choose(try draftChoice(view, 1))
        try check(view.taskCard.showsDocument(full) && view.versions.numberOfItems == 2 &&
                  Planner.pending.isEmpty && Planner.requests == 1 && !panel.hasTask, "replayed or extra request")
        passed("the excerpt and its request remain available but cannot reapply to a changed parent")
        print("RESULT \(passed) excerpt merge scenarios, \(Planner.requests) synthetic request, owned files only")
    }

    static func runExcerptVoice() async throws {
        let source = "不应发送的左段\n青松周五验收 e\u{301} 和 👨‍👧\n不要发送的右段"
        let fragment = "青松周五验收 e\u{301} 和 👨‍👧"
        let span = (source as NSString).range(of: fragment)
        let pending = "原稿未发指令"
        let style = "只属于原稿的偏好"
        let goal = "帮我写一句通知"
        let suffix = L10n.t("codex.phrase")
        let phrase = goal + "，" + suffix
        let armed = L10n.f("codex.excerptArmed", suffix)
        func openSource() async throws -> Controller {
            let panel = try await draftWindow()
            try previewText(source, panel.view)
            try setDraftInput(panel.view, to: pending)
            return panel
        }
        func select(_ view: QuickActionView, range: NSRange? = nil) throws {
            guard let window = view.window, let text = view.taskCard.subviews.compactMap({
                ($0 as? NSScrollView)?.documentView as? NSTextView
            }).first, window.makeFirstResponder(text) else { throw Failure(reason: "selectable draft") }
            text.setSelectedRange(range ?? span)
            view.layoutSubtreeIfNeeded()
        }
        func ask(_ view: QuickActionView, _ flags: NSEvent.ModifierFlags = [.command, .shift],
                 repeated: Bool = false) throws -> Bool {
            guard let window = view.window,
                  let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                      timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                      context: nil, characters: "D", charactersIgnoringModifiers: "D", isARepeat: repeated, keyCode: 2)
            else { throw Failure(reason: "excerpt key") }
            return window.performKeyEquivalent(with: event)
        }
        func verifyArmed(_ panel: Controller) throws {
            let view = panel.view
            view.layoutSubtreeIfNeeded()
            try check(view.status.stringValue == armed && view.progress.stringValue == "1:30" &&
                      view.taskCard.showsDocument(fragment) && view.matchesWritingStyle(nil) &&
                      view.versions.numberOfItems == 1 && view.input.currentEditor()?.string == "" &&
                      view.showsAutomaticProgressHint && view.displayedPlaceholder == QuickActionView.spokenExcerptExample &&
                      view.versionNotice.stringValue == L10n.t("codex.excerptNotice") &&
                      !panel.hasTask && panel.compactPanel == nil &&
                      !panel.automaticProgressEnabled && panel.onePhraseOffer == nil &&
                      view.excerpt.isHidden && view.excerptVoice.isHidden, "did not isolate and arm one selection")
        }
        var held: Planner.Call?
        defer {
            held?.continuation.resume(throwing: Planner.Failure.timeout)
            while let abandoned = Planner.pending.popLast() {
                abandoned.continuation.resume(throwing: Planner.Failure.timeout)
            }
        }
        do {
            let panel = try await openSource()
            defer { panel.hide() }
            let view = panel.view
            let sheet = try await openStyle(view)
            try enterStyle(style, in: sheet)
            try await finishStyle(sheet.apply, view: view)
            try check(view.excerptVoice.isHidden && !view.excerptVoice.isEnabled, "voice without selection")
            try select(view, range: .init(location: 0, length: 2))
            let old = view.excerptVoice
            guard let action = old.action else { throw Failure(reason: "excerpt action") }
            try select(view)
            let button = view.excerptVoice
            let point = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: view.superview)
            try check(button !== old && !old.isEnabled && old.superview == nil &&
                      button.isEnabled && !button.isHidden && button.target === panel &&
                      button.accessibilityIdentifier() == "quick.excerptVoice" && view.hitTest(point) === button &&
                      !view.excerpt.frame.intersects(button.frame) && !view.status.frame.intersects(button.frame) &&
                      NSApp.sendAction(action, to: panel, from: old), "selection did not replace offered voice button")
            _ = try ask(view, [.command, .shift, .option])
            _ = try ask(view, repeated: true)
            try check(view.taskCard.showsDocument(source) && Planner.requests == 0 && view.progress.stringValue.isEmpty,
                      "stale, modified or repeated action created a draft")
            passed("selection-specific button, stale sender and nonmatching shortcuts leave the source alone")

            try check(try ask(view), "missing Shift-Command-D route")
            try verifyArmed(panel)
            try check(Planner.requests == 0, "selection or shortcut sent data")
            try setDraftInput(view, to: goal)
            try await settle(900)
            try check(!panel.hasTask && view.status.stringValue == armed && Planner.requests == 0, "no suffix sent")
            let start = ContinuousClock.now
            try setDraftInput(view, to: phrase)
            try check(view.progress.stringValue == "0:02" && view.status.stringValue == L10n.t("codex.excerptPending"),
                      "missing two-second notice")
            try await settle(1150)
            try check(!panel.hasTask && view.progress.stringValue == "0:01" && Planner.requests == 0, "early submission")
            held = try await next()
            guard let call = held, let mini = panel.compactPanel else { throw Failure(reason: "automatic excerpt strip") }
            let fields = try writingFields(call)
            try check(start.duration(to: .now) >= .milliseconds(1950) && !panel.isVisible && mini.isVisible &&
                      panel.hasTask && mini.strip.stop.isEnabled && fields["goal"]?.string == goal &&
                      fields["document"]?.string?.utf8.elementsEqual(fragment.utf8) == true && fields["writing_style"] == nil &&
                      !["不应发送", "不要发送", pending, style, suffix].contains(where: call.prompt.contains),
                      "incorrect timing or source boundaries")
            passed("exact excerpt and clean goal sent once after 2s, automatic floating progress without a preference")
            mini.strip.stop.performClick(nil)
            call.answer(#"{"supported":true,"document":"过期结果"}"#)
            held = nil
            try await settle(120)
            panel.show()
            try check(!panel.hasTask && view.taskCard.showsDocument(fragment) && view.versions.numberOfItems == 1 &&
                      !view.showsAutomaticProgressHint && !panel.automaticProgressEnabled, "stop lost the excerpt")
            choose(try draftChoice(view, 1))
            try check(try view.input.currentEditor()?.string == pending && view.taskCard.showsDocument(source) &&
                      view.matchesWritingStyle(QuickCodexDraft.WritingStyle(style)), "source state changed")
            passed("floating Stop keeps the selection and rejects late results, source keeps its own request and style")
        }

        do {
            let panel = try await openSource()
            defer { panel.hide() }
            let view = panel.view
            try select(view)
            view.excerptVoice.performClick(nil)
            try verifyArmed(panel)
            try setDraftInput(view, to: phrase)
            try await settle(240)
            view.window?.cancelOperation(nil)
            try await settle(1880)
            try check(!panel.hasTask && view.progress.stringValue.isEmpty && !view.showsAutomaticProgressHint &&
                      view.input.currentEditor()?.string == phrase && Planner.requests == 1, "Escape sent or discarded text")
            passed("explicit button arms the new draft, Escape preserves both the text and the instruction")
        }

        do {
            let panel = try await openSource()
            defer { panel.hide() }
            let view = panel.view
            try select(view)
            view.excerptVoice.performClick(nil)
            try verifyArmed(panel)
            guard let editor = view.input.currentEditor() as? NSTextView else { throw Failure(reason: "marked editor") }
            editor.setMarkedText(phrase, selectedRange: .init(location: phrase.utf16.count, length: 0),
                                 replacementRange: .init(location: 0, length: 0))
            try await settle(2120)
            try check(editor.hasMarkedText() && !panel.hasTask && Planner.requests == 1, "marked text submitted")
            editor.unmarkText()
            try setDraftInput(view, to: "分步完成，" + phrase)
            try await settle(220)
            try check(!panel.hasTask && view.status.stringValue == L10n.t("codex.stepScope") &&
                      view.itemize.state == .off, "unapproved itemization")
            try setDraftInput(view, to: phrase)
            view.taskCard.showDocument(fragment.precomposedStringWithCanonicalMapping)
            try await settle(2140)
            try check(!panel.hasTask && view.status.stringValue == L10n.t("codex.previewChanged") &&
                      view.taskCard.showsDocument(fragment) && view.input.currentEditor()?.string == phrase &&
                      Planner.requests == 1, "changed visible text authorized a request")
            passed("marked input, unapproved step prefix and canonically changed text never dispatch")
        }

        do {
            let panel = try await openSource()
            defer { panel.hide() }
            let view = panel.view
            try select(view)
            try check(try ask(view), "manual input arm")
            try verifyArmed(panel)
            try setDraftInput(view, to: phrase)
            panel.submit()
            held = try await next()
            guard let call = held else { throw Failure(reason: "manual excerpt request") }
            let fields = try writingFields(call)
            try check(panel.isVisible && panel.compactPanel == nil && fields["goal"]?.string == goal &&
                      fields["document"]?.string?.utf8.elementsEqual(fragment.utf8) == true, "manual submit moved the panel")
            call.answer(#"{"supported":true,"document":"周五验收提醒"}"#)
            held = nil
            try await wait("excerpt result") { !panel.hasTask }
            try await settle(2100)
            print("OBSERVE manual total=\(Planner.requests) pending=\(Planner.pending.count) versions=\(view.versions.numberOfItems) " +
                  "trailingLF=\(view.taskCard.showsDocument("周五验收提醒\n"))")
            try check(Planner.requests == 2 && Planner.pending.isEmpty, "timer replayed manual submission")
            try check(view.versions.numberOfItems == 2 && view.taskCard.showsDocument("周五验收提醒\n"),
                      "revision must match the parsed plain text including its final line break")
            passed("manual submit keeps the full panel and the delayed timer cannot submit a second time")
        }
        do {
            let panel = try await openSource()
            defer { panel.hide() }
            let view = panel.view
            try select(view)
            try check(try ask(view), "armed switch")
            try verifyArmed(panel)
            try setDraftInput(view, to: phrase)
            choose(try draftChoice(view, 1))
            try check(panel.isVisible && !panel.hasTask && view.taskCard.showsDocument(source) &&
                      view.input.currentEditor()?.string == pending && !view.showsAutomaticProgressHint,
                      "switch lost the original instruction or retained arming")
            choose(try draftChoice(view, 2))
            try await settle(2150)
            try check(view.input.currentEditor()?.string == phrase && view.taskCard.showsDocument(fragment) &&
                      view.progress.stringValue.isEmpty && !view.showsAutomaticProgressHint &&
                      view.versionNotice.stringValue == L10n.t("codex.sourceNotice") &&
                      view.displayedPlaceholder == L10n.t("codex.sourceExample") &&
                      !panel.hasTask && Planner.requests == 2, "switch returned to an armed excerpt")
            passed("switching away and back saves the unsent text, never the countdown")
        }
        do {
            let panel = try await openSource()
            defer { panel.hide() }
            let view = panel.view
            try select(view)
            try check(try ask(view), "changed scope")
            try verifyArmed(panel)
            try setDraftInput(view, to: phrase)
            view.versionNotice.stringValue = L10n.t("codex.sourceNotice")
            try await settle(2130)
            try check(!panel.hasTask && Planner.requests == 2 && view.status.stringValue == L10n.t("codex.previewChanged") &&
                      view.taskCard.showsDocument(fragment) && view.input.currentEditor()?.string == phrase &&
                      !view.showsAutomaticProgressHint, "scope change sent or discarded the task")
            passed("a substituted upload notice refuses automatic submission and keeps the input")
        }
        do {
            let panel = try await openSource()
            defer { panel.hide() }
            let view = panel.view
            try select(view)
            try check(try ask(view), "loss of focus")
            try verifyArmed(panel)
            try setDraftInput(view, to: phrase)
            guard let window = view.window else { throw Failure(reason: "excerpt window") }
            panel.windowDidResignKey(Notification(name: NSWindow.didResignKeyNotification, object: window))
            try await settle(2120)
            try check(Planner.requests == 2 && !panel.hasTask && !view.showsAutomaticProgressHint &&
                      view.taskCard.showsDocument(fragment) && view.input.currentEditor()?.string == phrase &&
                      view.progress.stringValue.isEmpty, "focus loss sent or lost an excerpt task")
            passed("simulated focus loss during the countdown revokes arming without consuming either field")
        }
        do {
            let panel = try await openSource()
            defer { panel.hide() }
            let view = panel.view
            panel.setAutomaticProgress(true)
            try select(view)
            try check(try ask(view), "preference case")
            view.layoutSubtreeIfNeeded()
            try check(view.showsAutomaticProgressHint && panel.automaticProgressEnabled &&
                      view.versionNotice.stringValue == L10n.t("codex.excerptNotice") &&
                      view.displayedPlaceholder == QuickActionView.spokenExcerptExample, "missing armed notice")
            try setDraftInput(view, to: "丢弃旧指令，" + suffix)
            try await settle(400)
            try setDraftInput(view, to: phrase)
            panel.setAutomaticProgress(false)
            try check(!view.showsAutomaticProgressHint && view.versionNotice.stringValue == L10n.t("codex.sourceNotice"),
                      "floating progress opt-out kept stale notice")
            try await settle(1700)
            try check(Planner.requests == 2 && !panel.hasTask && panel.isVisible, "timer did not restart on edit")
            held = try await next()
            guard let call = held else { throw Failure(reason: "preference request") }
            let fields = try writingFields(call)
            try check(panel.isVisible && panel.compactPanel == nil && !panel.automaticProgressEnabled &&
                      fields["goal"]?.string == goal && !call.prompt.contains("丢弃旧指令") &&
                      fields["document"]?.string?.utf8.elementsEqual(fragment.utf8) == true, "stale edit or moved panel")
            panel.stop()
            call.answer(#"{"supported":true,"document":"迟到"}"#)
            held = nil
            try await settle()
            passed("edits restart the two seconds, opt-out keeps the full panel without restoring the old goal")
        }
        do {
            let panel = try await openSource()
            defer { panel.hide() }
            let view = panel.view
            for _ in 1..<QuickCodexDraft.Workspace.limit {
                try select(view)
                view.excerpt.performClick(nil)
                choose(try draftChoice(view, 1))
            }
            try select(view)
            try check(try ask(view), "workspace capacity")
            try check(!panel.hasTask && !view.showsAutomaticProgressHint &&
                      view.input.stringValue == pending && view.taskCard.showsDocument(source) &&
                      view.progress.stringValue.isEmpty && view.status.stringValue == L10n.t("codex.workspaceFull"),
                      "full workspace lost or armed original")
            passed("a full workspace refuses a new excerpt and cannot arm the original")
        }
        try check(Planner.requests == 3 && Planner.pending.isEmpty, "extra excerpt request")
        print("RESULT \(passed) excerpt voice scenarios, \(Planner.requests) synthetic requests, no CLI or AX target")
    }

    static func runExcerpt() async throws {
        let panel = try await draftWindow()
        let view = panel.view
        var held: Planner.Call?
        defer {
            panel.hide()
            held?.continuation.resume(throwing: Planner.Failure.timeout)
            while let abandoned = Planner.pending.popLast() {
                abandoned.continuation.resume(throwing: Planner.Failure.timeout)
            }
        }
        guard let window = view.window else { throw Failure(reason: "excerpt window") }
        let fragment = "周五青松组评审👨‍👧，Cafe\u{301}"
        let left = "原稿左侧不发送"
        let right = "原稿右侧不发送"
        let source = left + "\n" + fragment + "\n" + right
        let pending = "暂时不发的要求"
        let preference = "原稿固定要求"
        let style = try QuickCodexDraft.WritingStyle(preference)
        let span = (source as NSString).range(of: fragment)
        try previewText(source, view)
        try setDraftInput(view, to: pending)
        let sheet = try await openStyle(view)
        try enterStyle(preference, in: sheet)
        try await finishStyle(sheet.apply, view: view)
        guard let document = view.taskCard.subviews.compactMap({ $0 as? NSScrollView }).first?.documentView as? NSTextView
        else { throw Failure(reason: "excerpt document") }
        func select(_ range: NSRange) throws {
            try check(window.makeFirstResponder(document), "selectable body")
            document.setSelectedRange(range)
            view.layoutSubtreeIfNeeded()
        }
        func key(_ flags: NSEvent.ModifierFlags = [.command, .shift], repeated: Bool = false) throws -> Bool {
            guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, characters: "N", charactersIgnoringModifiers: "N", isARepeat: repeated, keyCode: 45)
            else { throw Failure(reason: "new excerpt key") }
            return window.performKeyEquivalent(with: event)
        }
        func checkButton() throws {
            let button = view.excerpt
            let pt = button.convert(.init(x: button.bounds.midX, y: button.bounds.midY), to: view.superview)
            try check(button.isEnabled && !button.isHiddenOrHasHiddenAncestor && view.hitTest(pt) === button &&
                      button.toolTip == L10n.t("codex.excerptHint") + "  ⇧⌘N" &&
                      !button.frame.intersects(view.status.frame) && !button.frame.intersects(view.taskCard.frame) &&
                      !button.frame.intersects(view.styleSummary.frame), "unreachable excerpt button")
        }
        try check(view.excerpt.isHidden && !view.excerpt.isEnabled && !panel.hasTask, "empty selection offered")
        try select(span)
        try checkButton()
        _ = try key([.command, .option, .shift])
        _ = try key(repeated: true)
        try check(view.taskCard.showsDocument(source) && view.matchesWritingStyle(style), "modified or repeated key")
        document.setSelectedRanges([NSValue(range: NSRange(location: 1, length: 2)), NSValue(range: span)],
                                   affinity: .downstream, stillSelecting: false)
        try check(document.selectedRanges.count == 2 && view.excerpt.isHidden && !view.excerpt.isEnabled, "disjoint text")
        _ = view.excerpt.sendAction(view.excerpt.action, to: view.excerpt.target)
        try check(view.taskCard.showsDocument(source) && !panel.hasTask && Planner.requests == 0, "disjoint excerpt dispatched")
        passed("selection action follows its own text view, ignores extra modifiers, repeats and disjoint ranges")

        try select(NSRange(location: left.utf16.count, length: 1))
        view.excerpt.performClick(nil)
        try check(view.status.stringValue == L10n.t("codex.excerptInvalid") && view.taskCard.showsDocument(source) &&
                  view.matchesWritingStyle(style) && view.input.stringValue == pending, "blank excerpt created a new draft")
        try select(span)
        document.string = source.precomposedStringWithCanonicalMapping
        try select(NSRange(location: 1, length: 2))
        view.excerpt.performClick(nil)
        try check(view.status.stringValue == L10n.t("codex.previewChanged") && view.versions.numberOfItems == 1 &&
                  Planner.requests == 0 && view.matchesWritingStyle(style), "different UTF-8 source accepted")
        view.taskCard.showDocument(source)
        try select(span)
        try checkButton()
        passed("whitespace and a canonically equal replacement with different UTF-8 cannot create an excerpt")

        try check(try key(), "excerpt shortcut")
        try check(!panel.hasTask && Planner.requests == 0 && view.taskCard.showsDocument(fragment) &&
                  view.status.stringValue == L10n.t("codex.excerptReady") && view.matchesWritingStyle(nil) &&
                  view.input.currentEditor()?.string == "" && view.excerpt.isHidden && view.versions.numberOfItems == 1 &&
                  !view.save.isHidden && view.save.isEnabled, "shortcut carried prior state")
        let originalItem = try draftChoice(view, 1)
        try check(!originalItem.title.contains(left) && !originalItem.title.contains(pending), "content in document menu")
        passed("Shift-Command-N creates an unsaved local source without neighboring text, request, or style")

        try setDraftInput(view, to: "整理成一句")
        panel.submit()
        held = try await next()
        guard let call = held else { throw Failure(reason: "excerpt request") }
        let payload = try writingFields(call)
        try check(payload["document"]?.string?.utf8.elementsEqual(fragment.utf8) == true && payload["goal"]?.string == "整理成一句" &&
                  payload["writing_style"] == nil && ![left, right, pending, preference].contains(where: call.prompt.contains),
                  "nonselected source entered prompt")
        try select(NSRange(location: 0, length: 2))
        _ = try key()
        _ = view.excerpt.sendAction(view.excerpt.action, to: view.excerpt.target)
        try check(panel.hasTask && view.excerpt.isHidden && view.versions.numberOfItems == 1 && Planner.requests == 1,
                  "busy document opened another excerpt")
        panel.stop()
        call.answer(#"{"supported":true,"document":"迟到的结果"}"#)
        held = nil
        try await settle()
        try check(!panel.hasTask && view.taskCard.showsDocument(fragment) && view.versions.numberOfItems == 1,
                  "late reply changed selection draft")
        passed("only the new passage and task enter the prompt, busy selection is inert, Stop rejects a late reply")

        choose(try draftChoice(view, 1))
        try check(view.matchesWritingStyle(style) && view.taskCard.showsDocument(source) &&
                  view.input.currentEditor()?.string == pending && view.versions.numberOfItems == 1,
                  "original lost after excerpt")
        try select(span)
        try checkButton()
        view.excerpt.performClick(nil)
        try check(view.taskCard.showsDocument(fragment) && view.matchesWritingStyle(nil) &&
                  view.input.currentEditor()?.string == "" && view.draftMenu?.item(withTag: 3)?.state == .on,
                  "click did not copy selection locally")
        passed("original request and style return on switch, a real local button can start another independent draft")

        for slot in 4...5 {
            try select(NSRange(location: 0, length: 2))
            view.excerpt.performClick(nil)
            try check(view.draftMenu?.item(withTag: slot)?.state == .on && view.taskCard.showsDocument("周五"),
                      "missing new slot")
        }
        try select(NSRange(location: 0, length: 1))
        view.excerpt.performClick(nil)
        try check(view.draftMenu?.item(withTag: 5)?.state == .on && view.taskCard.showsDocument("周五") &&
                  view.status.stringValue == L10n.t("codex.workspaceFull") && !panel.hasTask && Planner.requests == 1,
                  "full workspace lost a document")
        choose(try draftChoice(view, 1))
        try check(view.taskCard.showsDocument(source) && view.matchesWritingStyle(style) &&
                  view.input.currentEditor()?.string == pending, "full refusal displaced original")
        passed("capacity refusal preserves all five slots and the first pending request")
        print("RESULT \(passed) excerpt scenarios, \(Planner.requests) synthetic request, no CLI or AX target")
    }
}

extension QuickActionFlowFixture {
    static func runCollection() async throws {
        let panel = try await draftWindow()
        defer { panel.hide() }
        let view = panel.view
        guard let window = view.window else { throw Failure(reason: "collection window") }
        let first = "\u{feff}青松组 e\u{301}\r\n\t周三整理反馈。"
        let privateText = "不应入选的白桦备忘"
        let last = "红枫组周五评审。\n"
        let expected = "青松组 e\u{301}\r\n\t周三整理反馈。\n\n---\n\n" + last
        let localNote = "只在青松稿内的要求"
        let currentNote = "原稿未提交"
        let style = "标题用黑体字"
        let limitKey = "codex.collectTooLarge"
        func item() throws -> NSMenuItem {
            guard let menu = view.draftMenu, let option = menu.item(withTag: -2), option.isEnabled,
                  option.identifier?.rawValue == "quick.collect", option.title == L10n.t("codex.collect"),
                  menu.items.allSatisfy({ !$0.title.contains("青松") && !$0.title.contains("白桦") &&
                      !$0.title.contains("红枫") && !$0.title.contains("原稿未提交") }) else {
                throw Failure(reason: "missing collection item or private text in menu")
            }
            return option
        }
        func open() async throws -> QuickCollectionPanel {
            choose(try item())
            try await wait("collection sheet") { (window.attachedSheet as? QuickCollectionPanel)?.isKeyWindow == true }
            guard let sheet = window.attachedSheet as? QuickCollectionPanel else {
                throw Failure(reason: "no collection preview")
            }
            try check(sheet.choices.allSatisfy({ $0.state == .off }) && sheet.preview.string.isEmpty &&
                      !sheet.preview.isEditable && !sheet.apply.isEnabled && !view.submit.isEnabled &&
                      !view.input.isEditable && !panel.hasTask && view.stop.isHidden && !panel.canDiscardDraft(),
                      "sheet was unlocked or preselected")
            return sheet
        }
        func toggle(_ slot: Int, in sheet: QuickCollectionPanel) throws {
            guard let button = sheet.choices.first(where: { $0.tag == slot }), button.isEnabled,
                  let body = sheet.contentView, !button.isHidden else { throw Failure(reason: "missing source \(slot)") }
            let point = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: body.superview)
            try check(body.hitTest(point) === button, "unchecked row cannot be reached")
            button.performClick(nil)
        }
        func ready() async throws -> QuickCollectionPanel {
            let sheet = try await open()
            try toggle(3, in: sheet)
            try check(!sheet.apply.isEnabled && sheet.preview.string == last, "one material enabled creation")
            try toggle(1, in: sheet)
            try check(sheet.apply.isEnabled && sheet.matchesPreview && sheet.preview.string.utf8.elementsEqual(expected.utf8),
                      "order, selection, encoding marker or exact line endings changed")
            return sheet
        }
        func closed() async throws {
            try await wait("collection detachment") {
                window.attachedSheet == nil && window.isKeyWindow && view.documents.isEnabled
            }
            try await settle()
        }
        func stillOnThree() throws {
            try check(view.draftMenu?.item(withTag: 3)?.state == .on && view.taskCard.showsDocument(last) &&
                      view.draftMenu?.item(withTag: 4) == nil && !panel.hasTask && Planner.requests == 0,
                      "assembly changed the original or created work")
        }

        try previewText(first, view)
        try setDraftInput(view, to: localNote)
        let pin = try await openStyle(view)
        try enterStyle(style, in: pin)
        try await finishStyle(pin.apply, view: view)
        try check(view.draftMenu?.item(withTag: -2) == nil, "collection offered for one document")
        try draftButton(view)
        try previewText(privateText, view)
        let stale = try item()
        guard let oldAction = stale.action else { throw Failure(reason: "collection action") }
        try draftButton(view)
        try previewText(last, view)
        try setDraftInput(view, to: currentNote)
        try check(NSApp.sendAction(oldAction, to: panel, from: stale) && window.attachedSheet == nil,
                  "stale menu reopened the selector")
        let fresh = try item()
        guard let copy = fresh.copy() as? NSMenuItem else { throw Failure(reason: "copy item") }
        try check(NSApp.sendAction(oldAction, to: panel, from: copy) && window.attachedSheet == nil,
                  "copied menu reopened the selector")
        passed("one document offered no action, stale and copied menu items could not open a later set")

        let cancel = try await ready()
        panel.submit()
        panel.collapse()
        panel.stop()
        try check(panel.isVisible && window.attachedSheet === cancel && Planner.requests == 0,
                  "hidden parent control changed work")
        cancel.cancelOperation(nil)
        try await closed()
        try stillOnThree()
        try check(!cancel.confirmed && view.input.currentEditor()?.string == currentNote,
                  "Escape discarded unsent instructions")
        passed("empty by default, a single text is preview-only, Escape kept every draft and unsent input")

        let bytes = try await ready()
        bytes.preview.string = expected.precomposedStringWithCanonicalMapping
        try check(!bytes.matchesPreview, "canonical text replacement accepted")
        bytes.apply.performClick(nil)
        try await closed()
        try stillOnThree()
        try check(bytes.changed && !bytes.confirmed, "different bytes accepted")
        passed("different displayed UTF-8 blocked creation even when strings compare equal")

        let mismatch = try await ready()
        mismatch.choices[1].state = .on
        mismatch.apply.performClick(nil)
        try await closed()
        try stillOnThree()
        try check(mismatch.changed && !mismatch.confirmed, "extra selected row accepted")
        passed("changing a checkbox without a matching review could not include an extra source")

        let note = try await ready()
        view.input.stringValue = "用户已改的要求"
        note.apply.performClick(nil)
        try await closed()
        try stillOnThree()
        try check(view.input.stringValue == "用户已改的要求" && view.status.stringValue == L10n.t("codex.previewChanged"),
                  "replaced an updated instruction while closing the sheet")
        try setDraftInput(view, to: currentNote)
        passed("a changed instruction survived and prevented the pending switch")

        let scope = try await ready()
        view.versionNotice.stringValue = "changed"
        scope.apply.performClick(nil)
        try await closed()
        try stillOnThree()
        try check(view.status.stringValue == L10n.t("codex.previewChanged"), "changed scope accepted")
        passed("a changed source disclosure stopped the merge before document creation")

        let confirm = try await ready()
        try toggle(1, in: confirm)
        try check(!confirm.apply.isEnabled && confirm.preview.string == last, "unchecked text stayed visible")
        try toggle(1, in: confirm)
        confirm.apply.performClick(nil)
        try await closed()
        try check(confirm.confirmed && view.draftMenu?.item(withTag: 4)?.state == .on &&
                  view.taskCard.showsDocument(expected) && view.matchesWritingStyle(nil) &&
                  view.input.currentEditor()?.string == "" && view.versions.numberOfItems == 1 &&
                  view.versionNotice.stringValue == L10n.t("codex.sourceNotice") && view.compare.isHidden &&
                  view.panelPhrase.isHidden && !view.save.isHidden && view.save.isEnabled && Planner.requests == 0,
                  "not a clean, independent local source")
        passed("checked drafts only, in number order, exact tabs and CRLF, creation made zero requests")

        let goal = "按日期列出待办"
        try setDraftInput(view, to: goal)
        panel.submit()
        let call = try await next()
        let fields = try writingFields(call)
        let exact = fields["document"]?.string?.utf8.elementsEqual(expected.utf8) == true &&
            fields["goal"]?.string == goal && fields["writing_style"] == nil &&
            !call.prompt.contains(privateText) && !call.prompt.contains(localNote) &&
            !call.prompt.contains(currentNote) && !call.prompt.contains(style)
        panel.stop()
        call.answer(#"{"supported":true,"document":"迟到的结果"}"#)
        try await settle()
        try check(exact && view.taskCard.showsDocument(expected) && view.versions.numberOfItems == 1 &&
                  !panel.hasTask && Planner.pending.isEmpty && Planner.requests == 1, "material disclosure or late rewrite")
        passed("one explicit request matched the preview and goal only, Stop discarded a late reply")

        choose(try draftChoice(view, 1))
        let originalStyle = try QuickCodexDraft.WritingStyle(style)
        try check(view.taskCard.showsDocument(first) && view.matchesWritingStyle(originalStyle) &&
                  view.input.currentEditor()?.string == localNote, "first source lost")
        choose(try draftChoice(view, 2))
        try check(view.taskCard.showsDocument(privateText), "omitted source lost")
        choose(try draftChoice(view, 3))
        try check(view.taskCard.showsDocument(last) && view.input.currentEditor()?.string == currentNote,
                  "third source lost")
        passed("original BOM, notes, unselected text and document-specific style stayed in their own slots")

        try draftButton(view)
        let fifth = try await open()
        try check(fifth.choices.map(\.tag) == [1, 2, 3, 4], "blank destination absent")
        fifth.cancel.performClick(nil)
        try await closed()
        let big = String(repeating: "本", count: QuickTextSource.maximumBytes / 3)
        try previewText(big, view)
        try check(view.draftMenu?.item(withTag: -2)?.isEnabled == false && Planner.requests == 1,
                  "full workspace allowed replacing a document")
        passed("empty fifth slot remained usable and the full workspace refused a sixth")

        let limited = try await draftWindow()
        defer { limited.hide() }
        let other = limited.view
        try previewText(big, other)
        try draftButton(other)
        try previewText("A", other)
        try draftButton(other)
        try previewText("B", other)
        choose(try draftChoice(other, -2))
        try await wait("size sheet") { (other.window?.attachedSheet as? QuickCollectionPanel)?.isKeyWindow == true }
        guard let sheet = other.window?.attachedSheet as? QuickCollectionPanel else { throw Failure(reason: "size sheet") }
        try toggle(2, in: sheet)
        try toggle(3, in: sheet)
        try check(sheet.apply.isEnabled, "two small texts refused")
        try toggle(1, in: sheet)
        try check(!sheet.apply.isEnabled && sheet.review == nil && sheet.preview.string.isEmpty &&
                  sheet.status.stringValue == L10n.t(limitKey), "oversize left stale submission")
        try toggle(1, in: sheet)
        try check(sheet.matchesPreview && sheet.apply.isEnabled && sheet.preview.string == "A\n\n---\n\nB",
                  "could not recover from oversize")
        limited.hide()
        try await settle()
        try check(!limited.isVisible && !limited.hasTask && Planner.requests == 1 && Planner.pending.isEmpty,
                  "owner close left work behind")
        passed("oversize cleared the prior preview, unchecking recovered it, closing left no planner work")
        print("RESULT \(passed) collection scenarios, \(Planner.requests) synthetic request, no CLI or AX target")
    }
}

extension QuickActionFlowFixture {
    /// Exercise the visible full-text action using the real editor. All
    /// planner replies in this fixture belong to the in-memory test runner.
    static func runFullPhrase() async throws {
        let source = "红枫组周五给出原型。\r\n青松组周三确认 e\u{301} 和 🌲。"
        let different = source.precomposedStringWithCanonicalMapping
        let goal = "按日期排序"
        let suffix = L10n.t("codex.phrase")
        let phrase = goal + "，" + suffix
        let marker = L10n.t("codex.itemize")
        var held: Planner.Call?
        defer {
            held?.continuation.resume(throwing: Planner.Failure.timeout)
            while let abandoned = Planner.pending.popLast() {
                abandoned.continuation.resume(throwing: Planner.Failure.timeout)
            }
        }

        func open() async throws -> Controller {
            let panel = try await draftWindow()
            let view = panel.view
            try check(view.fullPhrase.isHidden && !view.fullPhrase.isEnabled, "offered for empty draft")
            try previewText(source, view)
            return panel
        }
        func textView(_ view: QuickActionView) throws -> NSTextView {
            guard let text = view.taskCard.subviews.compactMap({ ($0 as? NSScrollView)?.documentView as? NSTextView }).first
            else { throw Failure(reason: "document preview") }
            return text
        }
        func arm(_ panel: Controller, itemized: Bool = false) throws {
            let view = panel.view
            view.layoutSubtreeIfNeeded()
            let b = view.fullPhrase
            let point = b.convert(.init(x: b.bounds.midX, y: b.bounds.midY), to: view.superview)
            try check(!b.isHidden && b.isEnabled && b.title == L10n.t("codex.fullPhrase") &&
                      view.hitTest(point) === b && view.panelPhrase.isHidden && !view.showsAutomaticProgressHint &&
                      view.excerptVoice.isHidden && view.compare.isHidden && panel.onePhraseOffer == nil,
                      "missing isolated full-text action")
            b.performClick(nil)
            view.layoutSubtreeIfNeeded()
            try check(view.showsAutomaticProgressHint && view.progress.stringValue == "1:30" &&
                      view.versionNotice.stringValue == L10n.t(itemized ? "codex.fullStepsNotice" : "codex.fullNotice") &&
                      view.input.currentEditor()?.string == "" && view.fullPhrase.isHidden && !view.fullPhrase.isEnabled &&
                      !panel.hasTask && !panel.automaticProgressEnabled, "not armed for displayed version")
        }
        func checkPayload(_ call: Planner.Call, text: String, target: String) throws {
            let body = try writingFields(call)
            try check(body["document"]?.string?.utf8.elementsEqual(text.utf8) == true &&
                      body["goal"]?.string == target && body["writing_style"] == nil && !call.prompt.contains(suffix),
                      "wrong displayed version, goal or style")
        }

        do {
            let panel = try await open()
            defer { panel.hide() }
            let view = panel.view
            let b = view.fullPhrase
            guard let action = b.action else { throw Failure(reason: "action") }
            let text = try textView(view)
            text.setSelectedRange(.init(location: 0, length: 3))
            try check(view.fullPhrase.isHidden && !view.fullPhrase.isEnabled && !view.excerptVoice.isHidden,
                      "selected passage exposed full-text action")
            text.selectedRanges = [NSValue(range: .init(location: 0, length: 1)),
                                   NSValue(range: .init(location: 3, length: 2))]
            try check(text.selectedRanges.count == 2 && view.excerptVoice.isHidden &&
                      view.fullPhrase.isHidden && !view.taskCard.hasSingleDocumentCaret, "multiple selections")
            text.setSelectedRange(.init(location: 0, length: 0))
            try check(view.fullPhrase !== b && !view.fullPhrase.isHidden && b.window == nil && b.target == nil,
                      "stale selection action retained")
            _ = b.sendAction(action, to: panel)
            try check(!view.showsAutomaticProgressHint && view.progress.stringValue.isEmpty, "stale action armed")
            passed("empty, selected and disjoint views never offered full text, old action detached on reselection")
            let old = view.fullPhrase
            try draftButton(view)
            try previewText(source, view)
            _ = old.sendAction(action, to: panel)
            try check(!view.showsAutomaticProgressHint && view.progress.stringValue.isEmpty && old !== view.fullPhrase,
                      "same text in another slot reused an action")
            try setDraftInput(view, to: "本地要求")
            try check(view.fullPhrase.isHidden && view.input.currentEditor()?.string == "本地要求",
                      "pending input was eligible")
            try setDraftInput(view, to: "")
            let sheet = try await openStyle(view)
            try enterStyle("保留专用写作风格", in: sheet)
            try await finishStyle(sheet.apply, view: view)
            try check(view.fullPhrase.isHidden && view.matchesWritingStyle(try QuickCodexDraft.WritingStyle("保留专用写作风格")) &&
                      Planner.requests == 0, "style was silently included")
            passed("identical second document refused the old action, pending input and a writing style stayed private")
        }

        do {
            let panel = try await open()
            defer { panel.hide() }
            let view = panel.view
            try arm(panel)
            try setDraftInput(view, to: phrase)
            try check(view.progress.stringValue == "0:02" && view.status.stringValue == L10n.t("codex.fullPending"),
                      "no two second warning")
            view.window?.cancelOperation(nil)
            try await settle(2120)
            try check(view.taskCard.showsDocument(source) && view.input.currentEditor()?.string == phrase &&
                      !view.showsAutomaticProgressHint && view.versionNotice.stringValue == L10n.t("codex.sourceNotice") &&
                      view.progress.stringValue.isEmpty && !panel.hasTask && Planner.requests == 0, "Escape")
            passed("Escape kept both unsent texts, restored the regular notice and prevented late submission")
            try setDraftInput(view, to: "")
            try arm(panel)
            try setDraftInput(view, to: marker + "，" + phrase)
            try check(view.status.stringValue == L10n.t("codex.stepScope") && view.itemize.state == .off,
                      "unchecked steps")
            try setDraftInput(view, to: phrase)
            try textView(view).setSelectedRange(.init(location: 0, length: 3))
            try await settle(2110)
            try check(!view.showsAutomaticProgressHint && !panel.hasTask && Planner.requests == 0 &&
                      view.input.currentEditor()?.string == phrase, "selection did not cancel commitment")
            passed("a spoken prefix could not opt into steps and a new selection cancelled the pending full-text request")
        }

        do {
            let panel = try await open()
            defer { panel.hide() }
            let view = panel.view
            try arm(panel)
            try setDraftInput(view, to: phrase)
            try check(source == different && !source.utf8.elementsEqual(different.utf8), "byte sample")
            try textView(view).string = different
            try await settle(2140)
            try check(view.taskCard.showsDocument(source) && !panel.hasTask && Planner.requests == 0 &&
                      view.input.currentEditor()?.string == phrase && !view.showsAutomaticProgressHint &&
                      view.status.stringValue == L10n.t("codex.previewChanged"), "changed presentation")
            passed("an equivalent-looking byte change restored the source without sending or consuming the phrase")
        }

        do {
            let panel = try await open()
            defer { panel.hide() }
            let view = panel.view
            try arm(panel)
            try setDraftInput(view, to: phrase)
            view.versionNotice.stringValue = L10n.t("codex.sourceNotice")
            panel.submit()
            try check(!panel.hasTask && Planner.requests == 0 && view.taskCard.showsDocument(source) &&
                      view.input.currentEditor()?.string == phrase && !view.showsAutomaticProgressHint, "stale notice")
            passed("a replaced full-text disclosure refused manual submission before consuming the suffix")
        }

        do {
            let panel = try await open()
            defer { panel.hide() }
            let view = panel.view
            try arm(panel)
            try setDraftInput(view, to: phrase)
            view.itemize.state = .on
            panel.submit()
            try check(!panel.hasTask && Planner.requests == 0 && !view.showsAutomaticProgressHint &&
                      view.input.currentEditor()?.string == phrase, "changed check state")
            passed("changing the step checkbox during the pending cue never upgraded a single revision into a plan")
        }

        do {
            let panel = try await open()
            defer { panel.hide() }
            let view = panel.view
            try arm(panel)
            try setDraftInput(view, to: phrase)
            panel.submit()
            held = try await next()
            guard let manual = held else { throw Failure(reason: "manual request") }
            try checkPayload(manual, text: source, target: goal)
            try check(panel.isVisible && panel.compactPanel == nil, "manual submission floated")
            manual.answer(#"{"supported":true,"document":"第一版正式记录。"}"#)
            held = nil
            try await wait("manual result") { !panel.hasTask }
            try await settle(2080)
            let result = "第一版正式记录。\n"
            try check(Planner.requests == 1 && view.versions.numberOfItems == 2 &&
                      view.taskCard.showsDocument(result), "manual request replay")
            passed("manual Return kept the panel and cancelled the automatic timer, one exact revision only")
            try setDraftInput(view, to: "")
            let old = view.fullPhrase
            guard let action = old.action else { throw Failure(reason: "version action") }
            for version in [0, 1] {
                view.versions.selectItem(at: version)
                try check(view.versions.sendAction(view.versions.action, to: view.versions.target), "switch versions")
            }
            _ = old.sendAction(action, to: panel)
            try check(!view.showsAutomaticProgressHint && old !== view.fullPhrase, "version action survived")
            try arm(panel)
            let start = ContinuousClock.now
            try setDraftInput(view, to: phrase)
            held = try await next()
            guard let automatic = held, let mini = panel.compactPanel else { throw Failure(reason: "generated strip") }
            try checkPayload(automatic, text: result, target: goal)
            try check(!automatic.prompt.contains("红枫组") && start.duration(to: .now) >= .milliseconds(1950) &&
                      !panel.isVisible && mini.isVisible && mini.strip.stop.isEnabled, "generated version scope")
            passed("after changing versions only the selected revision and clean goal went to floating progress after 2s")
            mini.strip.stop.performClick(nil)
            automatic.answer(#"{"supported":true,"document":"不应显示的迟到稿"}"#)
            held = nil
            try await settle(180)
            panel.show()
            try check(!panel.hasTask && view.taskCard.showsDocument(result) && view.versions.numberOfItems == 2 &&
                      Planner.requests == 2 && !panel.automaticProgressEnabled && !view.showsAutomaticProgressHint,
                      "Stop retained a late revision")
            passed("floating Stop kept both versions and discarded a late reply without enabling a preference")
        }

        do {
            let panel = try await open()
            defer { panel.hide() }
            let view = panel.view
            panel.setAutomaticProgress(true)
            view.spoken.performClick(nil)
            try check(!view.showsAutomaticProgressHint && view.versionNotice.stringValue == L10n.t("codex.sourceNotice"),
                      "regular voice opted a source into floating progress")
            try setDraftInput(view, to: phrase)
            held = try await next()
            guard let ordinary = held else { throw Failure(reason: "ordinary request") }
            try checkPayload(ordinary, text: source, target: goal)
            try check(panel.isVisible && panel.compactPanel == nil && Planner.requests == 3, "ordinary source floated")
            panel.stop()
            ordinary.answer(#"{"supported":true,"document":"迟到"}"#)
            held = nil
            try await settle()
            passed("existing waveform behaviour stayed on the main panel even with the blank-draft preference")
        }

        do {
            let panel = try await open()
            defer { panel.hide() }
            let view = panel.view
            view.itemize.state = .on
            try check(view.itemize.sendAction(view.itemize.action, to: view.itemize.target), "check steps")
            try arm(panel, itemized: true)
            let scenario = "严格分成两项中文待办，第一项只写青松组周三的事项，第二项只写红枫组周五的事项。每项正文都保留该组名字和星期，只写一句"
            let priorGoal = scenario + "。"
            let start = ContinuousClock.now
            try setDraftInput(view, to: marker + "，" + priorGoal + "，" + suffix)
            held = try await next()
            guard let plan = held, let mini = panel.compactPanel else { throw Failure(reason: "step strip") }
            let body = try writingFields(plan)
            let normalized = view.submitted.text.string
            print("FULL-CUE rawMatch=\(normalized == priorGoal) cleanMatch=\(normalized == scenario) " +
                  "compact=\(mini.isVisible) stop=\(mini.strip.stop.isEnabled) hidden=\(!panel.isVisible) " +
                  "modeConsumed=\(view.itemize.state == .off && view.itemize.isHidden)")
            try check(normalized == scenario && normalized != priorGoal && start.duration(to: .now) >= .milliseconds(1980) &&
                      body["goal"]?.string == scenario && view.itemize.state == .off && view.itemize.isHidden,
                      "step punctuation or checkbox consumption")
            try check(body["source"]?.string?.utf8.elementsEqual(source.utf8) == true &&
                      !panel.isVisible && mini.isVisible && mini.strip.stop.isEnabled &&
                      !plan.prompt.contains(suffix), "multi-step source")
            plan.answer(outline)
            held = try await next()
            guard let first = held else { throw Failure(reason: "first step") }
            first.answer(#"{"supported":true,"document":"周三处理设计反馈。"}"#)
            held = try await next()
            guard let last = held else { throw Failure(reason: "second step") }
            mini.strip.stop.performClick(nil)
            last.answer(#"{"supported":true,"document":"不应保留"}"#)
            held = nil
            try await settle(160)
            panel.show()
            try check(view.taskCard.showsDocument("周会\n\n总结\n周三处理设计反馈。\n") &&
                      view.versions.titleOfSelectedItem?.contains("1/2") == true && !panel.hasTask &&
                      Planner.requests == 6 && Planner.pending.isEmpty, "partial result changed")
            try setDraftInput(view, to: "")
            try check(view.fullPhrase.isHidden && !view.fullPhrase.isEnabled, "partial material")
            passed("explicitly checked steps used the original, floating Stop kept 1/2, partial result not offered")
        }
        print("RESULT \(passed) full phrase scenarios, \(Planner.requests) synthetic requests, no CLI or AX target")
    }
}
