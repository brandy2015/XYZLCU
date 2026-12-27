import AppKit
import UniformTypeIdentifiers

/// Never synthesize a general clipboard action. The command probe replaces
/// all three selectors and sends test data to one private pasteboard only.
@MainActor
private final class EditingProbe: NSTextView {
    let board = NSPasteboard.withUniqueName()
    var log = [String]()
    override func copy(_ sender: Any?) {
        log.append("copy")
        board.clearContents()
        if !writeSelection(to: board, types: writablePasteboardTypes) { log.append("copy failed") }
    }
    override func cut(_ sender: Any?) {
        log.append("cut")
        board.clearContents()
        guard writeSelection(to: board, types: writablePasteboardTypes) else {
            log.append("cut failed")
            return
        }
        insertText("", replacementRange: selectedRange())
    }
    override func pasteAsPlainText(_ sender: Any?) {
        log.append("paste")
        if !readSelection(from: board, type: .string) { log.append("paste failed") }
    }
}

extension QuickActionFlowFixture {
    private static func keyEvent(_ key: String, window: NSWindow, flags: NSEvent.ModifierFlags = .command,
                                 repeated: Bool = false) throws -> NSEvent {
        let codes: [String: UInt16] = ["a": 0, "z": 6, "x": 7, "c": 8, "v": 9, "o": 31, "n": 45, "s": 1, "\r": 36]
        guard let code = codes[key], let result = NSEvent.keyEvent(with: .keyDown, location: .zero,
            modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: repeated, keyCode: code)
        else { throw Failure(reason: "isolated editing event") }
        return result
    }

    private static func checkPrivateEdits(_ window: NSWindow) throws {
        let editor = EditingProbe(frame: .init(x: 0, y: 0, width: 240, height: 40))
        editor.isRichText = false
        defer { editor.board.releaseGlobally() }
        func run(_ letter: String, readOnly: Bool = false, repeatKey: Bool = false) throws {
            let event = try keyEvent(letter, window: window, repeated: repeatKey)
            guard let key = QuickTextKey(event) else { throw Failure(reason: "parse key " + letter) }
            key.perform(on: editor, readOnly: readOnly, repeated: event.isARepeat)
        }
        try check(try QuickTextKey(keyEvent("a", window: window, flags: .control)) == nil &&
                  QuickTextKey(keyEvent("v", window: window, flags: [.command, .option])) == nil &&
                  QuickTextKey(keyEvent("c", window: window, flags: [.command, .shift])) == nil &&
                  QuickTextKey(keyEvent("\r", window: window)) == nil, "unrelated shortcut consumed")
        editor.string = "前🧩后"
        editor.setSelectedRange(NSRange(location: 1, length: 2))
        try run("c", readOnly: true)
        try check(editor.board.string(forType: .string) == "🧩" && editor.log == ["copy"], "exact private selection")
        try run("x", readOnly: true)
        try run("v", readOnly: true)
        for key in ["c", "x", "v"] { try run(key, repeatKey: true) }
        try check(editor.log == ["copy"] && editor.string == "前🧩后", "read-only or repeated edit")
        try run("x")
        try check(editor.string == "前后" && editor.board.string(forType: .string) == "🧩",
                  "cut selection or private board")
        editor.setSelectedRange(NSRange(location: 1, length: 0))
        try run("c")
        try run("x")
        try run("v")
        try check(editor.string == "前🧩后" && editor.log == ["copy", "cut", "paste"], "plain paste or empty copy")
        passed("copy, cut and plain paste on a private board respect selection, read-only state, repeats and modifiers")
    }

    static func runEditingKeys() async throws {
        let panel = try make(0)
        let view = panel.view
        guard let window = view.window else { throw Failure(reason: "editing panel") }
        window.center()
        window.makeKeyAndOrderFront(nil)
        defer { panel.hide() }
        try await wait("active editor") { window.isKeyWindow }
        try checkPrivateEdits(window)
        func select(_ editor: NSTextView, tag: String) throws {
            try check(window.firstResponder === editor && !editor.string.isEmpty, "inactive " + tag)
            let expected = NSRange(location: 0, length: editor.string.utf16.count)
            editor.setSelectedRange(.init(location: 0, length: 0))
            try check(try window.performKeyEquivalent(with: keyEvent("a", window: window)) &&
                      editor.selectedRange() == expected, "direct select all " + tag)
            editor.setSelectedRange(.init(location: 0, length: 0))
            NSApp.sendEvent(try keyEvent("a", window: window))
            try check(editor.selectedRange() == expected, "app select all " + tag)
        }
        guard window.makeFirstResponder(view.input), let field = view.input.currentEditor() as? NSTextView
        else { throw Failure(reason: "request editor") }
        field.setMarkedText("ni", selectedRange: .init(location: 2, length: 0),
                            replacementRange: .init(location: 0, length: 0))
        _ = window.performKeyEquivalent(with: try keyEvent("a", window: window))
        try check(field.hasMarkedText() && field.selectedRange().length == 0, "key shortcut consumed composition")
        field.insertText("拟一份邀请🧩", replacementRange: .init(location: 0, length: field.string.utf16.count))
        try select(field, tag: "request")
        let before = field.string
        // The system groups undo by event. Deliver the two insertions in
        // separate turns just as a user would.
        try await settle()
        field.breakUndoCoalescing()
        field.insertText("临时", replacementRange: field.selectedRange())
        try await settle()
        let debug = "focused=\(window.firstResponder === field), canUndo=\(field.undoManager?.canUndo == true), grouping=\(field.undoManager?.groupingLevel ?? -1), beforeCount=\(before.utf16.count), insertedCount=\(field.string.utf16.count)"
        let routed = try window.performKeyEquivalent(with: keyEvent("z", window: window))
        try check(routed && field.string == before, "undo failed \(debug), routed=\(routed), restoredCount=\(field.string.utf16.count), canRedo=\(field.undoManager?.canRedo == true)")
        try check(try window.performKeyEquivalent(with: keyEvent("z", window: window, flags: [.command, .shift])) &&
                  field.string == "临时", "redo failed in field editor")
        view.spoken.performClick(nil)
        guard let spoken = view.input.currentEditor() as? NSTextView else { throw Failure(reason: "phrase editor") }
        let goal = "只做本机编辑，" + L10n.t("codex.phrase")
        spoken.insertText(goal, replacementRange: NSRange(location: 0, length: spoken.string.utf16.count))
        try select(spoken, tag: "spoken")
        try await settle(940)
        try check(!panel.hasTask && Planner.requests == 0 && spoken.string == goal, "editing let armed phrase submit")
        passed("real request selection, marked text, Undo, Redo and disarming a pending phrase before delivery")

        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        var calls = 0
        func destination() -> NSPasteboard { calls += 1; return board }
        let joined = "组合表情👩🏻‍💻"
        try check(joined.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) },
                  "fixture expected a Unicode format control")
        spoken.insertText(joined, replacementRange: NSRange(location: 0, length: spoken.string.utf16.count))
        panel.submit()
        try check(!panel.hasTask && Planner.requests == 0 && view.status.stringValue == L10n.t("codex.requestSymbols"),
                  "format control crossed existing request policy")
        for (value, key) in [(String(repeating: "x", count: 2049), "codex.requestLength"),
                             ("\u{fe0f}", "codex.invalid"), ("a\u{202e}b", "codex.requestSymbols")] {
            spoken.insertText(value, replacementRange: NSRange(location: 0, length: spoken.string.utf16.count))
            panel.submit()
            try check(!panel.hasTask && Planner.requests == 0 && view.status.stringValue == L10n.t(key),
                      "input not rejected with specific error " + key)
        }
        let sample = String(repeating: "先写周五邀请，再写行动清单，保留测试序号🧩💻。", count: 16) + "到这里结束"
        try check(sample.utf8.count <= 2048 && !panel.copyDisplayedVersion(to: destination()) &&
                  calls == 0, "empty version copied")
        spoken.insertText(sample, replacementRange: NSRange(location: 0, length: spoken.string.utf16.count))
        view.itemize.state = .on
        try check(view.itemize.sendAction(view.itemize.action, to: view.itemize.target), "select writing")
        panel.submit()
        try check(panel.hasTask, "plan refused \(view.status.stringValue)")
        let plan = try await next()
        let request = view.submitted.text
        window.setContentSize(NSSize(width: 430, height: window.frame.height))
        view.layoutSubtreeIfNeeded()
        try await settle()
        try check(!view.submitted.isHidden && view.input.isHiddenOrHasHiddenAncestor &&
                  !request.isEditable && request.isSelectable && request.string.utf8.elementsEqual(sample.utf8) &&
                  view.copyVersion.isHidden && !panel.copyDisplayedVersion(to: destination()) && calls == 0,
                  "busy request or early copy")
        try check(window.makeFirstResponder(request), "request focus")
        try select(request, tag: "running request")
        request.setSelectedRange(NSRange(location: request.string.utf16.count, length: 0))
        request.scrollToEndOfDocument(nil)
        try await settle(220)
        guard let viewport = request.enclosingScrollView, viewport.documentVisibleRect.minY > 0,
              viewport.documentVisibleRect.maxY >= request.frame.height - 2
        else { throw Failure(reason: "long request clipped \(request.frame) \(request.visibleRect)") }
        let afterScroll = viewport.documentVisibleRect.minY
        view.pauseWriting.performClick(nil)
        guard let note = view.guidance.currentEditor() as? NSTextView else { throw Failure(reason: "guidance focus") }
        note.insertText("两行", replacementRange: .init(location: 0, length: 0))
        try select(note, tag: "guidance")
        plan.answer(outline)
        try await wait("paused before first item") { view.progress.stringValue == "0/2" }
        try check(view.submitted.text.string == sample && viewport.documentVisibleRect.minY == afterScroll,
                  "pause reset request or viewport")
        view.resumeWriting.performClick(nil)
        try check(panel.hasTask && view.guidance.isHidden, "first item \(view.status.stringValue)")
        let first = try await next()
        first.answer(#"{"supported":true,"document":"仅第一项 🧩"}"#)
        try check(panel.hasTask, "first delivery stopped the task")
        let second = try await next()
        guard let doc = view.taskCard.subviews.compactMap({ ($0 as? NSScrollView)?.documentView as? NSTextView }).first
        else { throw Failure(reason: "document view") }
        try check(window.makeFirstResponder(doc), "document focus")
        try select(doc, tag: "partial")
        let prefix = "周会\n\n总结\n仅第一项 🧩\n"
        try check(doc.string == prefix && !doc.isEditable, "incorrect read-only prefix")
        passed("430-point request scrolls to the last line and retains position, guidance and partial text select correctly")

        panel.stop()
        second.answer(#"{"supported":true,"document":"迟到内容"}"#)
        try await settle()
        view.layoutSubtreeIfNeeded()
        let copy = view.copyVersion
        let point = copy.convert(.init(x: copy.bounds.midX, y: copy.bounds.midY), to: view.superview)
        try check(!panel.hasTask && request.string.isEmpty && view.submitted.isHidden && view.input.isEditable &&
                  !view.input.isHiddenOrHasHiddenAncestor && !copy.isHidden && copy.isEnabled &&
                  copy.action != nil && copy.target === panel && view.hitTest(point) === copy &&
                  !copy.frame.intersects(view.versions.frame) && !copy.frame.intersects(view.close.frame),
                  "copy placement or request not cleared")
        try check(panel.copyDisplayedVersion(to: destination()) && calls == 1 &&
                  board.string(forType: .string)?.utf8.elementsEqual(prefix.utf8) == true &&
                  copy.toolTip == L10n.t("codex.copied") && view.versions.titleOfSelectedItem?.contains("✓") == false,
                  "partial private copy or incorrect saved flag")
        let generation = board.changeCount
        panel.collapse()
        try check(!panel.copyDisplayedVersion(to: destination()) && calls == 1 && board.changeCount == generation,
                  "copy while collapsed")
        panel.show()
        try await wait("copy panel returns") { window.isKeyWindow }
        let revision = try await submit(panel, "写得更短")
        try check(view.copyVersion.isHidden && !panel.copyDisplayedVersion(to: destination()) && calls == 1,
                  "copied stale version during revision")
        revision.answer(#"{"supported":true,"document":"新版专用"}"#)
        try await wait("second version") { !panel.hasTask }
        try check(view.versions.numberOfItems == 2 && doc.string == "新版专用\n" &&
                  panel.copyDisplayedVersion(to: destination()) && calls == 2 &&
                  board.string(forType: .string) == "新版专用\n", "second version contents")
        view.versions.selectItem(at: 0)
        try check(!panel.copyDisplayedVersion(to: destination()) && calls == 2, "copied on mismatched menu")
        try check(view.versions.sendAction(view.versions.action, to: view.versions.target), "switch version")
        try check(doc.string == prefix && copy.toolTip == L10n.t("codex.copyVersion"), "stale copy feedback")
        doc.string = "与文稿不一致"
        try check(!panel.copyDisplayedVersion(to: destination()) && calls == 2 &&
                  board.string(forType: .string) == "新版专用\n", "mismatched document altered clipboard")
        doc.string = prefix
        try check(panel.copyDisplayedVersion(to: destination()) && calls == 3 && board.string(forType: .string) == prefix,
                  "selected version mismatch")
        try await wait("copy feedback resets") { copy.toolTip == L10n.t("codex.copyVersion") }
        try check(!panel.hasTask && Planner.pending.isEmpty && Planner.requests == 4, "copy started a request")
        passed("private whole-version copy, mismatch refusal before acquisition, hidden and active denial, feedback reset")
        print("RESULT \(passed) editing scenarios, \(Planner.requests) synthetic requests, private boards only")
    }
}

/// The first blank activation is an edit. Only the next deliberate
/// activation may submit. No request can leave this fixture process.
extension QuickActionFlowFixture {
    static func runExampleControls() async throws {
        func open(_ choice: Int) async throws -> (Controller, QuickPanel) {
            let panel = try make(choice)
            let view = panel.view
            guard let window = view.window as? QuickPanel else { throw Failure(reason: "missing window") }
            window.center()
            window.makeKeyAndOrderFront(nil)
            try await wait("example editor") { window.isKeyWindow }
            view.layoutSubtreeIfNeeded()
            try check(window.makeFirstResponder(view.input) && view.showsExampleAction &&
                      view.submit.toolTip == L10n.t("codex.fillExample") &&
                      view.input.currentEditor()?.string == "", "empty editor affordance")
            return (panel, window)
        }
        func field(_ view: QuickActionView) throws -> NSTextView {
            guard let editor = view.input.currentEditor() as? NSTextView,
                  view.window?.firstResponder === editor else { throw Failure(reason: "no active editor") }
            return editor
        }
        func click(_ button: NSButton, count: Int) throws -> NSEvent {
            let point = button.convert(.init(x: button.bounds.midX, y: button.bounds.midY), to: nil)
            guard let number = button.window?.windowNumber,
                  let event = NSEvent.mouseEvent(with: .leftMouseDown, location: point, modifierFlags: [],
                      timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: number, context: nil,
                      eventNumber: 1, clickCount: count, pressure: 1) else { throw Failure(reason: "click event") }
            return event
        }
        for index in [0, 1] {
            for useButton in [false, true] {
                let (panel, window) = try await open(index)
                defer { panel.hide() }
                let view = panel.view
                let prior = Planner.requests
                let example = L10n.t(index == 0 ? "codex.draftExample" : "codex.practiceExample")
                if useButton { view.submit.performClick(nil) }
                else { window.sendEvent(try keyEvent("\r", window: window, flags: [])) }
                try await settle()
                view.layoutSubtreeIfNeeded()
                let editor = try field(view)
                try check(!view.showsExampleAction && editor.string == example &&
                          editor.selectedRange() == .init(location: 0, length: example.utf16.count) &&
                          view.status.stringValue == L10n.t("codex.exampleReady") &&
                          !panel.hasTask && view.submit.isEnabled && view.stop.isHidden && !view.input.isHidden,
                          "blank input submitted or lost selection")
                let double = try click(view.submit, count: 2)
                try check(try window.ignoresRepeatedSubmit(double) &&
                          !window.ignoresRepeatedSubmit(click(view.submit, count: 1)) &&
                          !window.ignoresRepeatedSubmit(click(view.spoken, count: 2)),
                          "wrong mouse event scope")
                window.sendEvent(double)
                window.sendEvent(try keyEvent("\r", window: window, flags: [], repeated: true))
                guard let keypad = NSEvent.keyEvent(with: .keyDown, location: .zero,
                        modifierFlags: [.numericPad], timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: window.windowNumber, context: nil, characters: "\u{3}",
                        charactersIgnoringModifiers: "\u{3}", isARepeat: true, keyCode: 76)
                else { throw Failure(reason: "keypad") }
                window.sendEvent(keypad)
                try await settle(150)
                try check(!panel.hasTask && panel.compactPanel == nil && Planner.pending.isEmpty &&
                          Planner.requests == prior && editor.string == example, "repeated gesture submitted")
                let intended = useButton ? (index == 0 ? "另拟一句邀请🧩" : "加一次") : example
                if useButton {
                    editor.insertText(intended, replacementRange: editor.selectedRange())
                    try check(editor.string == intended && view.status.stringValue != L10n.t("codex.exampleReady"),
                              "did not replace the entire example")
                    view.submit.performClick(nil)
                } else {
                    window.sendEvent(try keyEvent("\r", window: window, flags: []))
                }
                let call = try await next()
                let exact = call.prompt.contains(intended) && (!useButton || !call.prompt.contains(example)) &&
                    view.submitted.text.string == intended && panel.hasTask && Planner.requests == prior + 1
                panel.stop()
                call.continuation.resume(throwing: Planner.Failure.timeout)
                try await settle()
                try check(exact && Planner.pending.isEmpty && !panel.hasTask && view.count.stringValue == "0",
                          "wrong request after explicit submission")
                let whereTested = index == 0 ? "draft" : "Practice"
                passed(whereTested + (useButton ? " button and replacement" : " Return and unchanged example") +
                       " previewed, refused double and repeated events, then submitted once")
            }
        }
        do {
            let (panel, window) = try await open(0)
            let view = panel.view
            defer { panel.hide() }
            let editor = try field(view)
            editor.setMarkedText("ni", selectedRange: .init(location: 2, length: 0),
                                 replacementRange: .init(location: 0, length: 0))
            panel.submit()
            try check(try editor.hasMarkedText() && !panel.hasTask &&
                      !window.ignoresRepeatedSubmit(keyEvent("\r", window: window, flags: [], repeated: true)),
                      "composition intercepted")
            editor.insertText("   ", replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
            panel.submit()
            try check(view.status.stringValue == L10n.t("codex.invalid") && editor.string == "   " && !panel.hasTask,
                      "whitespace became an example")
            editor.insertText("", replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
            view.itemize.performClick(nil)
            panel.submit()
            try check(view.input.stringValue.isEmpty && !view.showsExampleAction &&
                      view.status.stringValue == L10n.t("codex.invalid") && !panel.hasTask, "empty multi-step example")
            view.itemize.performClick(nil)
            view.spoken.performClick(nil)
            panel.submit()
            try check(view.input.stringValue.isEmpty && !view.showsExampleAction &&
                      view.status.stringValue == L10n.f("codex.phraseNeeded", L10n.t("codex.phrase")) && !panel.hasTask,
                      "empty phrase started or previewed")
            passed("marked text, whitespace, empty itemization and empty armed phrase did not fill or submit")
        }
        do {
            let (panel, _) = try await open(0)
            let view = panel.view
            defer { panel.hide() }
            let original = "独立资料🧩"
            let source = try QuickTextSource(text: original)
            try check(view.textIntake.receive?(.success(source)) == true, "sample source")
            view.submit.performClick(nil)
            try check(!panel.hasTask && view.input.stringValue.isEmpty && !view.showsExampleAction &&
                      view.status.stringValue == L10n.t("codex.invalid") && view.taskCard.showsDocument(original),
                      "empty revision replaced material or sent a request")
            passed("a local source survived empty revision without any request or sample insertion")
        }
        do {
            let (panel, window) = try await open(0)
            let view = panel.view
            defer { panel.hide() }
            view.submit.performClick(nil)
            try await settle()
            let editor = try field(view)
            editor.breakUndoCoalescing()
            try check(try window.performKeyEquivalent(with: keyEvent("z", window: window)) &&
                      editor.string.isEmpty && view.showsExampleAction, "undo did not restore the blank action")
            try check(try window.performKeyEquivalent(with: keyEvent("z", window: window, flags: [.command, .shift])) &&
                      editor.string == L10n.t("codex.draftExample") && !view.showsExampleAction, "redo did not restore example")
            panel.collapse()
            panel.summon()
            try check(try !panel.hasTask && field(view).string == L10n.t("codex.draftExample") &&
                      view.progress.stringValue.isEmpty && panel.compactPanel == nil, "reopen armed old example")
            passed("Undo restored the local action, Redo and reopening kept the example without arming")
        }
        do {
            let (panel, window) = try await open(1)
            defer { panel.hide() }
            panel.setCodexMode(false)
            let view = panel.view
            try check(try !window.ignoresRepeatedSubmit(click(view.submit, count: 2)) &&
                      !view.showsExampleAction, "local workflow intercepted")
            view.submit.performClick(nil)
            try check(!view.confirm.isHidden && view.confirm.isEnabled && view.count.stringValue == "0" &&
                      !panel.hasTask, "local review no longer offered")
            panel.stop()
            passed("local Quick Actions kept its empty practice preview and count with no Codex request")
        }
        try check(Planner.requests == 4 && Planner.pending.isEmpty, "unexpected example request count")
        print("RESULT \(passed) example scenarios, \(Planner.requests) synthetic requests, no CLI or AX target")
    }
}


extension QuickActionFlowFixture {
    static func runDraftKeys() async throws {
        let panel = try make(0)
        let view = panel.view
        guard let window = view.window else { throw Failure(reason: "draft shortcuts window") }
        let fs = FileManager.default
        let root = fs.temporaryDirectory.appendingPathComponent("xyzlcu-doc-\(UUID())", isDirectory: true)
        try fs.createDirectory(at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        window.center()
        window.makeKeyAndOrderFront(nil)
        defer {
            (window.attachedSheet as? NSSavePanel)?.cancel(nil)
            panel.hide()
            do { try fs.removeItem(at: root) }
            catch { FileHandle.standardError.write(Data("Draft key fixture cleanup failed.\n".utf8)) }
        }
        try await wait("focused panel") { window.isKeyWindow }
        guard window.makeFirstResponder(view.input), let input = view.input.currentEditor() as? NSTextView else {
            throw Failure(reason: "empty draft editor")
        }
        input.setMarkedText("ni", selectedRange: .init(location: 2, length: 0),
                            replacementRange: .init(location: 0, length: 0))
        try check(try window.performKeyEquivalent(with: keyEvent("o", window: window)) &&
                  input.hasMarkedText() && window.attachedSheet == nil, "open during composition")
        input.insertText("先读材料", replacementRange: .init(location: 0, length: input.string.utf16.count))
        NSApp.sendEvent(try keyEvent("o", window: window, repeated: true))
        try check(window.attachedSheet == nil, "repeat opened picker")
        NSApp.sendEvent(try keyEvent("o", window: window))
        try await wait("Command-O picker") { (window.attachedSheet as? NSOpenPanel)?.isVisible == true }
        guard let picker = window.attachedSheet as? NSOpenPanel, picker.sheetParent === window else {
            throw Failure(reason: "picker parent")
        }
        try check(picker.canChooseFiles && !picker.canChooseDirectories && !picker.allowsMultipleSelection &&
                  picker.allowedContentTypes.contains(.png) && picker.allowedContentTypes.contains(.plainText) &&
                  !view.attach.isEnabled && !view.input.isEditable, "picker restrictions")
        picker.cancel(nil)
        try await wait("cancel open") { window.attachedSheet == nil && window.isKeyWindow && view.input.isEditable }
        try check(view.input.stringValue == "先读材料" && view.taskCard.preferredHeight == 0 && Planner.requests == 0,
                  "picker lost the request or started work")
        passed("Command-O refused composition and repeat, then opened and cancelled a single-file text or PNG picker, preserving the request")

        let original = "周三\r\n会议材料 e\u{301} 🍵"
        let wrong = original.precomposedStringWithCanonicalMapping
        try check(original == wrong && !original.utf8.elementsEqual(wrong.utf8), "normalization fixture")
        let source = try QuickTextSource(text: original)
        try check(view.textIntake.receive?(.success(source)) == true && !view.save.isHidden &&
                  view.save.isEnabled && view.taskCard.showsDocument(original), "unsaved version")
        view.taskCard.showDocument(wrong)
        try check(view.save.sendAction(view.save.action, to: view.save.target), "save button")
        try check(try window.performKeyEquivalent(with: keyEvent("s", window: window)), "save shortcut refused")
        try await settle(230)
        try check(window.attachedSheet == nil && view.save.isEnabled && view.taskCard.showsDocument(wrong) &&
                  view.status.stringValue == L10n.t("codex.saveChanged") && Planner.requests == 0, "mismatch opened save")
        view.taskCard.showDocument(original)
        passed("button and Command-S refused canonically equal text with different UTF-8 before opening a sheet")

        let other = NSPanel(contentRect: .init(x: 0, y: 0, width: 180, height: 100),
                            styleMask: .titled, backing: .buffered, defer: false)
        defer { other.orderOut(nil) }
        for key in ["n", "s"] {
            for flags: NSEvent.ModifierFlags in [[.command, .shift], [.command, .option], .control] {
                _ = window.performKeyEquivalent(with: try keyEvent(key, window: window, flags: flags))
            }
            _ = window.performKeyEquivalent(with: try keyEvent(key, window: other))
            _ = window.performKeyEquivalent(with: try keyEvent(key, window: window, repeated: true))
        }
        try check(window.attachedSheet == nil && view.taskCard.showsDocument(original) &&
                  view.save.isEnabled && !view.save.isHidden, "different window, modifier or repeat routed")
        guard window.makeFirstResponder(view.input), let field = view.input.currentEditor() as? NSTextView else {
            throw Failure(reason: "review editor")
        }
        field.setMarkedText("ni", selectedRange: .init(location: 2, length: 0),
                            replacementRange: .init(location: 0, length: field.string.utf16.count))
        for key in ["n", "s"] { NSApp.sendEvent(try keyEvent(key, window: window)) }
        try check(window.attachedSheet == nil && field.hasMarkedText() && view.taskCard.showsDocument(original),
                  "save or switch during composition")
        let pending = "保留要求 e\u{301} 🍵"
        field.insertText(pending, replacementRange: .init(location: 0, length: field.string.utf16.count))
        passed("Command-N and Command-S ignored extra modifiers, another window, repeats and marked text")
        NSApp.sendEvent(try keyEvent("n", window: window))
        try check(view.versions.isHidden && view.input.currentEditor()?.string == "" && view.taskCard.preferredHeight == 0 &&
                  !view.attach.isHidden && view.status.stringValue == L10n.t("codex.parked"), "new document")
        guard let menu = view.draftMenu, let item = menu.item(withTag: 1), item.isEnabled else {
            throw Failure(reason: "parked document")
        }
        menu.performActionForItem(at: menu.index(of: item))
        try check(view.input.currentEditor()?.string.utf8.elementsEqual(pending.utf8) == true &&
                  view.taskCard.showsDocument(original) && !view.save.isHidden &&
                  view.versions.indexOfSelectedItem == 0 && Planner.requests == 0, "parked text or request lost")
        passed("Command-N parked unsaved text and its unsent request, exact bytes restored from document menu")

        view.spoken.performClick(nil)
        guard let spoken = view.input.currentEditor() as? NSTextView else { throw Failure(reason: "phrase editor") }
        let goal = "文件框取消后不提交，" + L10n.t("codex.phrase")
        spoken.insertText(goal, replacementRange: .init(location: 0, length: spoken.string.utf16.count))
        try check(view.status.stringValue == L10n.t("codex.phrasePending"), "phrase never armed")
        NSApp.sendEvent(try keyEvent("s", window: window))
        try await wait("Command-S save sheet") { window.attachedSheet?.isVisible == true }
        guard let sheet = window.attachedSheet as? NSSavePanel, !(sheet is NSOpenPanel), sheet.sheetParent === window else {
            throw Failure(reason: "save sheet parent")
        }
        try check(!view.save.isEnabled && !view.input.isEditable && sheet.allowedContentTypes == [.plainText] &&
                  sheet.nameFieldStringValue == "XYZLCU.txt", "unexpected save configuration")
        sheet.cancel(nil)
        try await wait("cancel save") { window.attachedSheet == nil && view.save.isEnabled && window.isKeyWindow }
        try await settle(980)
        try check(!view.save.isHidden && view.taskCard.showsDocument(original) && view.input.stringValue == goal &&
                  view.status.stringValue != L10n.t("codex.phrasePending") && !panel.hasTask && Planner.requests == 0,
                  "cancel marked saved, lost or submitted a request")
        passed("Command-S opened and cancelled a real save sheet, leaving the original unsaved and automatic submission disarmed")

        let changed = root.appendingPathComponent("changed.txt")
        let target = root.appendingPathComponent("reviewed.txt")
        let replay = root.appendingPathComponent("replayed.txt")
        var callback: (@MainActor (URL?) -> Void)?
        panel.presentDraftSave { callback = $0 }
        guard let first = callback, !view.save.isEnabled else { throw Failure(reason: "missing first choice") }
        view.taskCard.showDocument(wrong)
        first(changed)
        try check(view.save.isEnabled && !view.save.isHidden && !fs.fileExists(atPath: changed.path) &&
                  view.status.stringValue == L10n.t("codex.saveChanged") &&
                  view.taskCard.showsDocument(wrong), "wrote or marked an unexpected version")
        view.taskCard.showDocument(original)
        passed("a version changed before a simulated selection was refused before writing or marking saved")

        callback = nil
        panel.presentDraftSave { callback = $0 }
        guard let second = callback else { throw Failure(reason: "missing second choice") }
        first(replay)
        try check(!view.save.isEnabled && !view.newTask.isEnabled && !view.input.isEditable, "stale reply changed state")
        for key in ["s", "n"] { NSApp.sendEvent(try keyEvent(key, window: window)) }
        try check(window.attachedSheet == nil && view.taskCard.showsDocument(original), "key bypassed save lock")
        second(target)
        second(replay)
        try await wait("source written") { view.save.isHidden && view.status.stringValue == L10n.t("codex.saved") }
        try check(try Data(contentsOf: target) == Data(original.utf8) && !fs.fileExists(atPath: replay.path) &&
                  view.taskCard.showsDocument(original), "save readback or source flag")
        do {
            try QuickActionController.writeDraftFile("not the original", to: target)
            throw Failure(reason: "duplicate file overwritten")
        } catch let error as CocoaError where error.code == .fileWriteFileExists {}
        try check(try Data(contentsOf: target) == Data(original.utf8) &&
                  fs.contentsOfDirectory(atPath: root.path) == ["reviewed.txt"] && Planner.requests == 0, "overwritten original")
        passed("a simulated selection wrote exact UTF-8 once, ignoring duplicate or late replies, locked keys and existing destinations")
        print("RESULT \(passed) draft key scenarios, \(Planner.requests) synthetic requests, owned files only")
    }
}
