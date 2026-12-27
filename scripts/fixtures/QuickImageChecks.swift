import AppKit
import UniformTypeIdentifiers

extension QuickActionFlowFixture {
    static func runImage() async throws {
        let fs = FileManager.default
        let dir = fs.temporaryDirectory.appendingPathComponent("xyzlcu-png-\(UUID())", isDirectory: true)
        try fs.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer {
            do { try fs.removeItem(at: dir) }
            catch { FileHandle.standardError.write(Data("PNG fixture cleanup failed.\n".utf8)) }
        }
        let url = dir.appendingPathComponent("LOCAL_ONLY_42.PNG")
        let invalid = dir.appendingPathComponent("invalid.png")
        let blank = dir.appendingPathComponent("white.png")
        let original = try QuickImageSample.data()
        try original.write(to: url, options: .withoutOverwriting)
        try Data(original.dropLast(12)).write(to: invalid, options: .withoutOverwriting)
        try QuickImageSample.data(blank: true).write(to: blank, options: .withoutOverwriting)
        let timeout = QuickActionTextImport()
        var notices = [QuickActionTextImport.Outcome]()
        timeout.start(url, timeout: .zero) { notices.append($0) }
        try await wait("local image timeout") { !notices.isEmpty }
        try await settle(100)
        try check(notices == [.failure(.timeout)] && timeout.imageElapsed == nil && Planner.requests == 0,
                  "import timeout duplicated or accepted an image")
        passed("expired PNG import returned one local timeout and no text or request")

        func finish(_ palette: Controller) async throws {
            let deadline = ContinuousClock.now + .seconds(65)
            while palette.hasTask {
                try check(ContinuousClock.now < deadline, "local Vision timeout")
                try await settle(15)
            }
        }
        func visibleEntry(_ window: NSWindow) async throws -> QuickTextEntry {
            try await wait("visible image review") { window.attachedSheet is QuickTextEntry }
            guard let sheet = window.attachedSheet as? QuickTextEntry else {
                throw Failure(reason: "review unavailable")
            }
            try await wait("image editor") { sheet.isKeyWindow && sheet.firstResponder === sheet.editor }
            return sheet
        }

        let panel = try make(0)
        let view = panel.view
        guard let window = view.window else { throw Failure(reason: "image fixture") }
        window.center()
        window.makeKeyAndOrderFront(nil)
        defer { panel.hide() }
        try await wait("image input") { window.isKeyWindow }
        let goal = "保留原来的任务要求"
        view.input.stringValue = goal
        var statuses = [QuickTaskActivity?]()
        panel.onTaskChanged = { statuses.append($0) }
        for file in [invalid, blank] {
            panel.openSourceFile(file)
            try await finish(panel)
            try check(view.status.stringValue == L10n.t("codex.imageInvalid") &&
                      view.input.stringValue == goal && window.attachedSheet == nil &&
                      view.versions.isHidden && Planner.requests == 0 && view.attach.isEnabled,
                      "corrupt or blank PNG accepted, or goal lost")
        }
        passed("a truncated PNG and a blank image left the instruction intact and opened no review")

        panel.openSourceFile(url)
        try check(panel.hasTask && !view.stop.isHidden && !view.input.isEditable && !view.attach.isEnabled &&
                  statuses.last == .some(.recognizing(0)) && panel.onePhraseOffer == nil, "busy local reading controls")
        panel.submit()
        window.cancelOperation(nil)
        try await settle(400)
        try check(!panel.hasTask && window.attachedSheet == nil && view.versions.isHidden &&
                  view.input.stringValue == goal && view.status.stringValue == L10n.t("quick.stopped") &&
                  Planner.requests == 0, "late PNG after Escape")
        passed("Escape stopped the local reader and no late sheet, planner job or preview appeared")

        view.input.stringValue = ""
        view.spoken.performClick(nil)
        guard let editor = view.input.currentEditor() as? NSTextView else { throw Failure(reason: "image input editor") }
        let phrase = goal + "，" + L10n.t("codex.phrase")
        editor.insertText(phrase, replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
        try check(view.status.stringValue == L10n.t("codex.phrasePending"), "image test did not have a pending phrase")
        panel.openSourceFile(url)
        try await finish(panel)
        let cancelled = try await visibleEntry(window)
        try await settle(920)
        try check(cancelled.reviewingImage && cancelled.preview.isEnabled && !view.input.isEditable &&
                  !view.spoken.isEnabled && Planner.requests == 0, "auto-submitted before review")
        cancelled.dismiss.performClick(nil)
        try await wait("cancel image") { window.attachedSheet == nil && view.input.isEditable }
        try check(view.versions.isHidden && view.input.stringValue == phrase && Planner.requests == 0 &&
                  !panel.hasTask && view.progress.stringValue.isEmpty, "image cancel lost input or rearmed")
        passed("a pending phrase was revoked and the original unsent instruction survived review cancellation")

        window.makeFirstResponder(nil)
        view.input.stringValue = goal
        panel.openSourceFile(url)
        panel.collapse()
        try await finish(panel)
        let expected = QuickImageSample.lines.joined(separator: "\n")
        try check(!panel.isVisible && window.attachedSheet == nil && panel.holdsWork &&
                  statuses.last == .some(.sourceReady) && Planner.requests == 0 && !panel.hasTask &&
                  panel.onePhraseOffer == nil && !view.input.isEditable, "hidden review exposed or lost")
        let drag = QuickDropFixture(view.textIntake)
        defer { drag.draggingPasteboard.releaseGlobally() }
        try check(drag.declinedDiscard(panel), "unreviewed text lacked keep prompt")
        panel.show()
        let sheet = try await visibleEntry(window)
        try check(sheet.title == L10n.t("codex.imageTitle") && sheet.notice.stringValue == L10n.t("codex.imageHint") &&
                  sheet.editor.string == expected && sheet.accepted == nil && sheet.preview.isEnabled &&
                  view.versions.isHidden && statuses.last == .some(nil) && view.input.stringValue == goal,
                  "mixed Chinese and English review differed")
        panel.stop()
        panel.submit()
        panel.collapse()
        try check(window.attachedSheet === sheet && panel.isVisible && Planner.requests == 0,
                  "review bypassed")
        passed("a hidden bilingual result remained unsaved, protected and local until the review sheet was opened")

        let revised = "周五评审\nPrepare the checklist\n开始执行"
        let text = sheet.editor
        text.setMarkedText("x", selectedRange: NSRange(location: 1, length: 0),
                           replacementRange: NSRange(location: 0, length: text.string.utf16.count))
        sheet.preview.performClick(nil)
        try check(window.attachedSheet === sheet && text.hasMarkedText(), "composing image text previewed")
        text.insertText(revised, replacementRange: NSRange(location: 0, length: text.string.utf16.count))
        try check(sheet.preview.isEnabled && sheet.editor.string == revised, "editing OCR text")
        sheet.preview.performClick(nil)
        try await wait("review to preview") { window.attachedSheet == nil && !view.versions.isHidden }
        try await settle(925)
        try check(view.taskCard.showsDocument(revised) && view.versions.numberOfItems == 1 && !view.save.isHidden &&
                  !view.newTask.isHidden && view.input.stringValue == goal &&
                  view.versionNotice.stringValue == L10n.t("codex.sourceNotice") &&
                  Planner.requests == 0 && !panel.hasTask && !panel.automaticProgressEnabled,
                  "edited source did not stay local until submission")
        try check(try Data(contentsOf: url) == original && drag.declinedDiscard(panel),
                  "source image changed or edited text was marked saved")
        passed("composition blocked preview, edits stayed unsaved and a phrase inside the source had no effect")

        // Replace only the generated file after review. Requests must use
        // the local text snapshot without any image, name, path or old line.
        try Data("REPLACEMENT_ONLY".utf8).write(to: url, options: .atomic)
        let instruction = "按要求整理"
        let captured = try await submit(panel, instruction)
        let payload = try captured.prompt.split(separator: "\n").last.map { try JSONValue.parse(Data($0.utf8)) }
        try check(payload?.object?.count == 2 && payload?["document"]?.string == revised &&
                  payload?["goal"]?.string == instruction && !captured.prompt.contains("MANGO PROJECT") &&
                  !captured.prompt.contains("REPLACEMENT_ONLY") && !captured.prompt.contains(url.lastPathComponent) &&
                  !captured.prompt.contains(dir.path), "hidden text or location in request")
        panel.stop()
        captured.answer(#"{"supported":true,"document":"不应显示"}"#)
        try await settle(180)
        try check(Planner.requests == 1 && Planner.pending.isEmpty && view.taskCard.showsDocument(revised) &&
                  !panel.hasTask && view.versions.numberOfItems == 1 && !view.save.isHidden,
                  "late result replaced the reviewed version")
        passed("one explicit synthetic request included only revised text and goal, Stop rejected its late result")
        print("RESULT \(passed) image scenarios, \(Planner.requests) synthetic request, no capture or CLI")
    }
}
