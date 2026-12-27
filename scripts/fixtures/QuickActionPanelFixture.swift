// Compiled only by the owned integration harness. Never include this entry
// point in the Agent. No activation, system input, permission request or TCC edit.
import AppKit

@main @MainActor
struct QuickActionPanelFixture {
    struct Failure: Error, CustomStringConvertible { let description: String }

    static func require(_ condition: Bool, _ reason: String) throws {
        guard condition else { throw Failure(description: reason) }
    }

    static func wait(_ reason: String, timeout: TimeInterval = 12, until done: () throws -> Bool) throws {
        let end = ProcessInfo.processInfo.systemUptime + timeout
        while !(try done()) {
            try require(ProcessInfo.processInfo.systemUptime < end, reason)
            RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        }
    }

    static func checkCodexReview(_ card: QuickActionTaskView, count: Int = 2) throws {
        let expected = L10n.f("codex.press", "Fixture counter")
        let fields = card.subviews.compactMap { $0 as? NSTextField }
        let steps = fields.filter { !$0.isHidden && $0.accessibilityIdentifier().hasPrefix("quick.step.") }
        let titles = steps.sorted { $0.frame.minY < $1.frame.minY }
        try require(!card.isHiddenOrHasHiddenAncestor && titles.count == count && expected.contains("Fixture counter"),
                    "unexpected number of visible Codex steps")
        for (index, title) in titles.enumerated() {
            try require(title.accessibilityIdentifier() == "quick.step.\(index)" &&
                        !title.bounds.isEmpty && title.visibleRect.contains(title.bounds) &&
                        ceil(title.intrinsicContentSize.width) <= title.bounds.width &&
                        title.stringValue.utf16.elementsEqual(expected.utf16),
                        "unexpected or clipped Codex step \(index + 1)")
        }
    }

    static func main() {
        do {
            try exercise()
            print("PASS: numbered review row matched the owned window before progress approval")
            print("PASS: owned panel selected, stopped, reviewed and dispatched once")
        } catch {
            FileHandle.standardError.write(Data("Panel fixture failed: \(error)\n".utf8))
            exit(1)
        }
    }

    static func exercise() throws {
        let args = CommandLine.arguments
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        guard args.count == 8, let pid = Int32(args[2]), let window = UInt32(args[3]),
              let before = Int(args[6]), let read = Int(args[7]),
              let application = NSRunningApplication(processIdentifier: pid),
              let app = application.bundleURL, let bundle = Bundle(url: app)
        else { throw Failure(description: "test process metadata unavailable") }
        try require(application.bundleIdentifier == "com.xyztech.xyzlcu.identity-fixture", "test bundle ID")
        let intended = URL(fileURLWithPath: args[4]).resolvingSymlinksInPath()
        try require(app.resolvingSymlinksInPath().path == intended.path, "test application path")
        try require(args[5].count == 32 && bundle.object(forInfoDictionaryKey: "XYZLCUTestRunID") as? String == args[5],
                    "test run identity")
        try require(bundle.object(forInfoDictionaryKey: "XYZLCUTestOwnerPID") as? Int == Int(getppid()), "test parent")
        let home = URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath()
        try require(home.path == app.deletingLastPathComponent().appendingPathComponent("home").resolvingSymlinksInPath().path,
                    "test home isolation")
        let directory = intended.deletingLastPathComponent()
        func sample() -> [String: Any]? {
            guard let data = try? Data(contentsOf: directory.appendingPathComponent("state.json")),
                  let value = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  value["runID"] as? String == args[5], value["pid"] as? Int32 == pid,
                  value["everFrontmost"] as? Bool == false else { return nil }
            return value
        }
        guard let start = sample(), let windows = start["windowIDs"] as? [UInt32],
              windows.count == 2, windows.first == window, windows.last != window,
              start["counter"] as? Int == before, before == 3 else {
            throw Failure(description: "unexpected starting window or count")
        }
        L10n.useLanguageForTesting(.zhHans)
        let palette = QuickActionController(core: args[1])
        defer { palette.hide() }
        let view = palette.view
        let picker = view.windows
        palette.setCodexMode(false)
        palette.show()
        guard let panel = view.window, palette.isVisible else { throw Failure(description: "panel did not show") }
        func press(_ button: NSButton) throws {
            view.layoutSubtreeIfNeeded()
            let center = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: view.superview)
            try require(!button.isHidden && button.isEnabled && view.hitTest(center) === button, "button failed hit test")
            try require(button.sendAction(button.action, to: button.target), "button action failed")
        }
        func submit(_ text: String) throws {
            try require(panel.makeFirstResponder(view.input), "cannot focus command field")
            guard let editor = view.input.currentEditor() as? NSTextView,
                  let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                      timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                      context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)
            else { throw Failure(description: "missing editor or Return event") }
            editor.insertText(text, replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
            try require(editor.string == text, "field editor content changed")
            panel.sendEvent(event)
            try require(!view.submit.isEnabled, "Return did not start lookup")
        }
        let suffix = "  #\(window)"
        func selectFixture(codex: Bool) throws {
            try require(view.mode.selectedSegment == (codex ? 1 : 0), "unexpected panel mode")
            try wait("missing fixture window") { picker.itemTitles.contains(where: { $0.hasSuffix(suffix) }) }
            let indices = picker.itemTitles.indices.filter { picker.itemTitles[$0].hasSuffix(suffix) }
            guard indices.count == 1, let index = indices.first, index >= (codex ? 2 : 1) else {
                throw Failure(description: "ambiguous target")
            }
            picker.selectItem(at: index)
            try require(picker.sendAction(picker.action, to: picker.target) && picker.indexOfSelectedItem == index,
                        "selection failed")
        }
#if XYZLCU_OFFLINE_PANEL
        try wait("initial local picker missing") {
            panel.isKeyWindow && picker.itemTitles.contains(where: { $0.hasSuffix(suffix) })
        }
        let initialChoice = picker.indexOfSelectedItem
        let preserved = "保留原任务 e\u{301}"
        guard panel.makeFirstResponder(view.input), let input = view.input.currentEditor() as? NSTextView
        else { throw Failure(description: "local editor missing before search") }
        input.insertText(preserved, replacementRange: NSRange(location: 0, length: input.string.utf16.count))
        let caret = NSRange(location: 2, length: 2)
        input.setSelectedRange(caret)
        func verifyUntouched() throws {
            let text = view.input.currentEditor()?.string ?? view.input.stringValue
            try require(text.utf8.elementsEqual(preserved.utf8) && picker.indexOfSelectedItem == initialChoice &&
                        !application.isActive && sample()?["counter"] as? Int == before &&
                        sample()?["cardReadCount"] as? Int == read - 1 && QuickActionCodexRunner.requests == 0,
                        "search crossed into command processing")
        }
        func tell(_ command: String) throws {
            let tag = UUID().uuidString
            try JSONSerialization.data(withJSONObject: ["runID": args[5], "id": tag, "operation": command])
                .write(to: directory.appendingPathComponent("command.json"), options: .atomic)
            try wait("fixture did not acknowledge " + command) { sample()?["lastCommand"] as? String == tag }
        }
        func find(_ id: UInt32) throws -> QuickWindowSearch {
            try wait("no searchable window list") {
                guard let sheet = panel.attachedSheet as? QuickWindowSearch else { return false }
                return sheet.isKeyWindow && sheet.field.currentEditor() != nil && sheet.reload.isEnabled &&
                    sheet.table.numberOfRows > 0
            }
            guard let sheet = panel.attachedSheet as? QuickWindowSearch,
                  let editor = sheet.field.currentEditor() as? NSTextView
            else { throw Failure(description: "search editor missing") }
            let query = "#\(id)"
            editor.insertText(query, replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
            try wait("exact window number did not match") {
                sheet.use.isEnabled && sheet.table.numberOfRows == 1 && sheet.use.toolTip?.hasSuffix(query) == true
            }
            return sheet
        }
        guard let shortcut = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                  timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber, context: nil,
                  characters: "k", charactersIgnoringModifiers: "k", isARepeat: false, keyCode: 40),
              panel.performKeyEquivalent(with: shortcut), let other = windows.last
        else { throw Failure(description: "window search shortcut missing") }
        let cancelled = try find(other)
        try verifyUntouched()
        try require(cancelled.dismiss.sendAction(cancelled.dismiss.action, to: cancelled.dismiss.target), "cannot cancel")
        try wait("cancel did not dismiss the sheet", timeout: 3) { panel.attachedSheet == nil }
        try wait("cancel did not restore search", timeout: 3) { view.search.isEnabled && view.input.isEditable }
        try wait("cancel did not restore parent key window", timeout: 3) { panel.isKeyWindow }
        try verifyUntouched()
        try require((view.input.currentEditor() as? NSTextView)?.selectedRange() == caret, "cancel lost original selection")
        try press(view.search)
        func ownedBounds() -> [String: Double]? {
            guard let info = CGWindowListCopyWindowInfo(.optionIncludingWindow, window) as? [[String: Any]],
                  info.count == 1, let row = info.first, row[kCGWindowOwnerPID as String] as? Int32 == pid,
                  row[kCGWindowNumber as String] as? UInt32 == window else { return nil }
            return row[kCGWindowBounds as String] as? [String: Double]
        }
        let active = try find(window)
        guard let origin = ownedBounds() else { throw Failure(description: "sample bounds missing") }
        try tell("search-shift")
        try wait("WindowServer did not observe the movement", timeout: 3) {
            guard let shifted = ownedBounds() else { return false }
            return origin != shifted
        }
        try require(active.isKeyWindow && active.use.isEnabled && active.pending == nil, "sheet lost focus after movement")
        try require(active.use.sendAction(active.use.action, to: active.use.target), "missing use target")
        try require(active.pending?.id == window, "no verification requested after movement")
        try wait("movement verification did not finish", timeout: 5) { active.pending == nil }
        try require(panel.attachedSheet === active && active.accepted == nil, "stale target accepted")
        try require(active.notice.stringValue == L10n.t("quick.refreshNeeded"), "wrong move refusal notice")
        try require(active.reload.isEnabled && !active.use.isEnabled && active.table.numberOfRows == 0,
                    "stale controls after movement")
        try verifyUntouched()
        try tell("search-restore")
        try wait("WindowServer did not observe restoration", timeout: 3) { ownedBounds() == origin }
        try require((active.field.currentEditor()?.string ?? active.field.stringValue) == "#\(window)",
                    "refusal lost search text before reload")
        try require(active.reload.sendAction(active.reload.action, to: active.reload.target), "missing refresh")
        try require(!active.reload.isEnabled, "refresh did not start")
        try wait("refresh did not finish", timeout: 5) { active.reload.isEnabled }
        try wait("refresh result unavailable", timeout: 3) { !active.count.stringValue.isEmpty }
        try require((active.field.currentEditor()?.string ?? active.field.stringValue) == "#\(window)",
                    "refresh lost search text")
        try require(active.table.numberOfRows == 1, "restored target absent or ambiguous")
        try require(active.use.isEnabled && active.use.toolTip?.hasSuffix("#\(window)") == true,
                    "restored target not selected")
        guard let choose = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                  timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: active.windowNumber, context: nil,
                  characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)
        else { throw Failure(description: "search Return event unavailable") }
        active.sendEvent(choose)
        try wait("selection did not dismiss the sheet", timeout: 3) { panel.attachedSheet == nil }
        try wait("fresh selection not applied", timeout: 3) { picker.titleOfSelectedItem?.hasSuffix(suffix) == true }
        try wait("selection did not restore parent key window", timeout: 3) { panel.isKeyWindow }
        try require((view.input.currentEditor() as? NSTextView)?.selectedRange() == caret, "selection lost original caret")
        let after = view.input.currentEditor()?.string ?? view.input.stringValue
        try require(after.utf8.elementsEqual(preserved.utf8) && !application.isActive &&
                    sample()?["counter"] as? Int == before && sample()?["cardReadCount"] as? Int == read - 1 &&
                    QuickActionCodexRunner.requests == 0 && view.confirm.isHidden, "search submitted command or changed input")
        print("PASS: window search cancelled the decoy, refused movement and selected the refreshed original")
#else
        try selectFixture(codex: false)
#endif
        try require(!view.ocr.isHidden, "local window controls missing")
        try submit("点击「Fixture counter」")
        try wait("read did not start") { sample()?["cardReadCount"] as? Int == read }
        try require(sample()?["counter"] as? Int == before && !view.submit.isEnabled, "unexpected early dispatch")
        try press(view.stop)
        try Data().write(to: directory.appendingPathComponent("release-read-\(read)"), options: .withoutOverwriting)
        try require(view.confirm.isHidden && view.status.stringValue == L10n.t("quick.stopped"), "stop failed")
        palette.confirm()
        try submit("")
        try wait("no suggested buttons") { view.submit.isEnabled }
        try require(view.confirm.isHidden && view.status.stringValue == L10n.t("quick.choose"),
                    "discovery did not return previews: " + view.status.stringValue)
        guard let option = view.suggestions.first(where: { $0.title == "Fixture counter" && !$0.isHidden }) else {
            throw Failure(description: "fixture control missing from suggestions")
        }
        try press(option)
        try wait("no review") { view.submit.isEnabled }
        try require(!view.confirm.isHidden && view.ocr.state == .off, "review refused: " + view.status.stringValue)
        try require(!application.isTerminated && !application.isActive &&
                    application.bundleURL?.path == app.path && picker.titleOfSelectedItem?.hasSuffix(suffix) == true,
                    "fixture changed")
        try require(sample()?["counter"] as? Int == before, "preview changed count before confirmation")
        try press(view.confirm)
        palette.confirm()
        try wait("no dispatch receipt") { view.submit.isEnabled }
        try require(view.confirm.isHidden && view.status.stringValue == L10n.t("quick.sent"),
                    "unexpected receipt: " + view.status.stringValue)
        try wait("missing independent count") { sample()?["counter"] as? Int == before + 1 }
        try require(sample()?["lastCounterWindowID"] as? UInt32 == window, "wrong window")

        func ownedCount() throws -> Int {
            guard !application.isTerminated, !application.isActive, application.bundleURL?.path == app.path,
                  view.mode.selectedSegment == 1, picker.indexOfSelectedItem >= 2,
                  picker.titleOfSelectedItem?.hasSuffix(suffix) == true,
                  let state = sample(), state["windowIDs"] as? [UInt32] == windows,
                  state["lastCounterWindowID"] as? UInt32 == window,
                  state["slowPressStarted"] as? Bool == false, state["interruptedPressStarted"] as? Bool == false,
                  let count = state["counter"] as? Int else {
                throw Failure(description: "Codex fixture ownership or action changed")
            }
            return count
        }
        func checkedWindow() throws -> NSTextField {
            view.layoutSubtreeIfNeeded()
            let headers = view.taskCard.subviews.filter { $0.accessibilityIdentifier() == "quick.plan-window" }
            guard headers.count == 1, let header = headers.first, !header.isHiddenOrHasHiddenAncestor,
                  !header.bounds.isEmpty, header.visibleRect.contains(header.bounds),
                  let number = header.subviews.first(where: { $0.accessibilityIdentifier() == "quick.plan-id" }) as? NSTextField,
                  !number.isHidden, number.visibleRect.contains(number.bounds),
                  ceil(number.intrinsicContentSize.width) <= number.bounds.width,
                  number.baseWritingDirection == .leftToRight, number.stringValue == "#\(window)",
                  header.toolTip?.hasSuffix("\n#\(window)") == true else {
                throw Failure(description: "missing, clipped or wrong review target")
            }
            return number
        }
        func chooseProgress(at count: Int) throws -> NSButton {
            view.layoutSubtreeIfNeeded()
            _ = try checkedWindow()
            guard let choice = view.approvalProgress, let task = palette.stopTaskID, !view.confirm.isHidden,
                  view.confirm.isEnabled, palette.isVisible, !choice.isHidden, choice.isEnabled,
                  choice.action == nil, choice.state == .off, !view.wantsApprovalProgress,
                  view.panelPhrase.isHidden, !view.panelPhrase.isEnabled, view.fullPhrase.isHidden,
                  palette.onePhraseOffer == nil, view.itemize.isHidden, view.guidanceVoice.isHidden,
                  let window = choice.window, window === panel, palette.compactPanel == nil else {
                throw Failure(description: "missing separate progress choice")
            }
            let point = NSPoint(x: choice.bounds.midX, y: choice.bounds.midY)
            try require(view.hitTest(choice.convert(point, to: view.superview)) === choice, "progress checkbox hit")
            let confirmation = view.confirm
            choice.performClick(nil)
            try require(try view.wantsApprovalProgress && palette.isVisible && palette.compactPanel == nil &&
                        view.confirm === confirmation && !confirmation.isHidden && confirmation.isEnabled &&
                        view.status.stringValue == L10n.t("codex.review") && palette.stopTaskID == task &&
                        (try ownedCount()) == count, "checkbox changed the target or consumed approval")
            return choice
        }
        palette.setCodexMode(true)
#if XYZLCU_OFFLINE_PANEL
        let former = view.panelPhrase
        guard former.isEnabled, !former.isHidden, let formerAction = former.action, let owner = former.target else {
            throw Failure(description: "no built-in phrase action")
        }
#endif
        try selectFixture(codex: true)
        try require(try ownedCount() == 4 && view.ocr.state == .off && view.confirm.isHidden,
                    "unexpected state before planning")
#if XYZLCU_OFFLINE_PANEL
        try require(view.panelPhrase.isHidden && !view.panelPhrase.isEnabled && palette.onePhraseOffer == nil &&
                    NSApp.sendAction(formerAction, to: owner, from: former) &&
                    view.progress.stringValue.isEmpty && !palette.hasTask && QuickActionCodexRunner.requests == 0,
                    "old built-in phrase action accepted on an external window")
        try require(try ownedCount() == 4, "moved the original target counter")
        print("PASS: external target hid the panel phrase button and refused its previous action")
        // The stub below is compiled instead of the real process adapter.
        // Use actual menu state, the real editor and a real approved AX press.
        let center = NSWorkspace.shared.notificationCenter
        func post(_ name: Notification.Name) {
            center.post(name: name, object: NSWorkspace.shared)
        }
        palette.setAutomaticProgress(true)
        var latest: QuickTaskActivity?
        palette.onTaskChanged = { latest = $0 }
        palette.collapse()
        palette.summon()
        try require(view.status.stringValue == L10n.t("codex.windowHint") && view.progress.stringValue.isEmpty &&
                    view.input.stringValue.isEmpty && !view.showsExampleAction && !palette.hasTask &&
                    palette.onePhraseOffer == nil && view.panelPhrase.isHidden && !view.panelPhrase.isEnabled &&
                    QuickActionCodexRunner.requests == 0,
                    "external window armed or offered a shortcut on summon")
        func checkDocumentKeys() throws {
            try require(panel.isKeyWindow && view.windows.indexOfSelectedItem >= 2, "inactive panel or target")
            for (key, code) in [("n", UInt16(45)), ("s", 1), ("o", 31)] {
                guard let shortcut = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber, context: nil,
                          characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: code)
                else { throw Failure(description: "document key fixture") }
                _ = panel.performKeyEquivalent(with: shortcut)
                try require(panel.attachedSheet == nil && view.windows.indexOfSelectedItem >= 2 &&
                            view.attach.isHidden && view.newTask.isHidden && view.save.isHidden &&
                            picker.titleOfSelectedItem?.hasSuffix(suffix) == true, "document key changed target")
            }
        }
        try checkDocumentKeys()
        let syntheticURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        palette.openSourceFile(syntheticURL)
        try require(view.attach.isHidden && !palette.hasTask && panel.attachedSheet == nil &&
                    view.status.stringValue == L10n.t("codex.windowHint") && QuickActionCodexRunner.requests == 0,
                    "external target started an image read")
        palette.submit()
        try require(view.status.stringValue == L10n.t("codex.invalid") && view.input.stringValue.isEmpty &&
                    !palette.hasTask && QuickActionCodexRunner.requests == 0, "empty external request")
        print("PASS: blank external Codex input never inserted or planned an example")
        try require(try ownedCount() == 4, "summon altered the external sample")
        try press(view.spoken)
        guard let editor = view.input.currentEditor() as? NSTextView, panel.isKeyWindow else {
            throw Failure(description: "spoken test requires the active field editor")
        }
        view.layoutSubtreeIfNeeded()
        try require(view.status.stringValue == L10n.f("codex.armed", L10n.t("codex.phrase")) &&
                    !view.showsAutomaticProgressHint && palette.compactPanel == nil, "external arm state")
        let writingCommand = L10n.t("codex.itemize") + "，写一份邀请和清单，" + L10n.t("codex.phrase")
        editor.insertText(writingCommand, replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
        try require(view.status.stringValue == L10n.t("codex.stepScope") && view.itemize.isHidden,
                    "external window accepted voice writing")
        let afterGrace = ContinuousClock.now + .milliseconds(2150)
        try wait("blocked step request", timeout: 4) {
            try require(!palette.hasTask && QuickActionCodexRunner.requests == 0 && view.confirm.isHidden,
                        "external writing triggered work")
            return ContinuousClock.now >= afterGrace
        }
        palette.submit()
        try require(try ownedCount() == 4 && !palette.hasTask && QuickActionCodexRunner.requests == 0 &&
                    view.status.stringValue == L10n.t("codex.stepScope") && editor.string == writingCommand,
                    "external manual submission triggered work")
        print("PASS: external target refused a step phrase and manual submission with no request")
        let spoken = "请点击「Fixture counter」两次，" + L10n.t("codex.phrase")
        editor.insertText(spoken, replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
        try require(editor.string == spoken && !palette.hasTask, "voice submitted before settling")
        post(NSWorkspace.willSleepNotification)
        let disarmed = ContinuousClock.now + .seconds(1)
        try wait("delayed voice", timeout: 4) {
            try require(!palette.hasTask && QuickActionCodexRunner.requests == 0, "voice sent after sleep")
            return ContinuousClock.now >= disarmed
        }
        try require(editor.string == spoken && view.status.stringValue == L10n.t("codex.windowHint"),
                    "disarm lost unsent text or prompt")

        editor.insertText("", replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
        try press(view.spoken)
        view.layoutSubtreeIfNeeded()
        try require(editor.string.isEmpty && !view.showsAutomaticProgressHint &&
                    view.status.stringValue == L10n.f("codex.armed", L10n.t("codex.phrase")), "external rearm")
        editor.insertText(spoken, replacementRange: NSRange(location: 0, length: 0))
        try wait("offline review") {
            try require(palette.isVisible && palette.compactPanel == nil, "external transition to compact")
            return !view.confirm.isHidden
        }
        view.layoutSubtreeIfNeeded()
        try require(try ownedCount() == 4 && view.confirm.isEnabled && palette.hasTask &&
                    palette.onePhraseOffer == nil && QuickActionCodexRunner.requests == 1, "missing offline review")
        try checkDocumentKeys()
        palette.openSourceFile(syntheticURL)
        try require(view.attach.isHidden && palette.hasTask && panel.attachedSheet == nil &&
                    view.status.stringValue == L10n.t("codex.review") && !view.confirm.isHidden &&
                    view.confirm.isEnabled && QuickActionCodexRunner.requests == 1 && (try ownedCount()) == 4,
                    "image source displaced external consent")
        print("PASS: draft keys stayed local to writing, external target and proposal unchanged")
        print("PASS: image intake unavailable on external target and during review")
        print("PASS: one phrase unavailable at empty external input and at review")
        print("PASS: automatic progress never hides an external approval")
        try checkCodexReview(view.taskCard)
        let oldChoice = try chooseProgress(at: 4)
        let oldApproval = view.confirm
        let oldStop = view.stop
        guard let approval = oldApproval.action, let stop = oldStop.action,
              oldApproval.target === palette, oldStop.target === palette else {
            throw Failure(description: "initial proposal controls")
        }
        func rejectOldActions(_ requests: Int) throws {
            let live = view.confirm
            let cancel = view.stop
            // Require detachment before routing. Never send a test event
            // against an original control that has been reused.
            try require(live !== oldApproval && cancel !== oldStop && oldApproval.superview == nil &&
                        oldStop.superview == nil && !oldStop.isEnabled && !oldApproval.isEnabled,
                        "panel retained an old proposal control")
            try require(NSApp.sendAction(stop, to: palette, from: oldStop) &&
                        NSApp.sendAction(approval, to: palette, from: oldApproval), "no event delivery")
            try require(try palette.hasTask && view.confirm === live && !live.isHidden && live.isEnabled &&
                        view.stop === cancel && !cancel.isHidden && cancel.isEnabled &&
                        view.status.stringValue == L10n.t("codex.review") && QuickActionCodexRunner.requests == requests &&
                        ownedCount() == 4, "old buttons consumed, stopped or replaced approval")
        }
        palette.collapse()
        palette.summon()
        oldChoice.performClick(nil)
        try require(oldChoice.superview == nil && !oldChoice.isEnabled && view.approvalProgress !== oldChoice &&
                    view.approvalProgress?.state == .off && !view.wantsApprovalProgress, "reused display choice")
        try rejectOldActions(1)
        print("PASS: the checkbox never approved a plan and reopening reset the detached choice")
        try require(palette.hasTask && !view.confirm.isHidden && view.status.stringValue == L10n.t("codex.review") &&
                    QuickActionCodexRunner.requests == 1, "summon replaced a pending approval")
        try require(try ownedCount() == 4, "summon approved an external press")
        print("PASS: summon leaves an empty external window and pending approval untouched")
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        try press(view.compact)
        guard let initialReview = palette.compactPanel, initialReview.isVisible, !initialReview.isKeyWindow,
              let reviewOwner = palette.stopTaskID, let hideReview = initialReview.onHide,
              let oldReviewStop = initialReview.onStop else { throw Failure(description: "initial review strip") }
        hideReview()
        guard let restoreReview = palette.progressOfferID, palette.compactPanel == nil, !palette.isVisible
        else { throw Failure(description: "hidden review offer") }
        palette.restoreProgress(id: UUID())
        try require(palette.compactPanel == nil && palette.hasTask, "unrelated restore token")
        palette.restoreProgress(id: restoreReview)
        oldReviewStop()
        hideReview()
        guard let reviewStrip = palette.compactPanel, reviewStrip !== initialReview,
              palette.stopTaskID == reviewOwner, reviewStrip.isVisible, !reviewStrip.isKeyWindow,
              !palette.isVisible, reviewStrip.strip.stage.stringValue == L10n.t("codex.compactReview"),
              reviewStrip.strip.stop.isEnabled, reviewStrip.strip.pause == nil,
              palette.writingPauseID == nil else { throw Failure(description: "floating review") }
        palette.confirm()
        try require(try ownedCount() == 4 && palette.hasTask && !view.confirm.isHidden,
                    "a minimized review authorized a press")
        try require(NSWorkspace.shared.frontmostApplication?.processIdentifier == front,
                    "progress took foreground")
        post(NSWorkspace.sessionDidResignActiveNotification)
        try require(!palette.hasTask && latest == .expired && reviewStrip.strip.stop.isHidden &&
                    reviewStrip.strip.stage.stringValue == L10n.t("codex.compactExpired"),
                    "hidden proposal was not revoked")
        palette.show()
        try require(!reviewStrip.isVisible && palette.compactPanel == nil, "orphaned review progress")
        palette.confirm()
        try require(view.confirm.isHidden && view.status.stringValue == L10n.t("quick.expired"),
                    "expired plan offered again")
        palette.restoreProgress(id: restoreReview)
        try require(try ownedCount() == 4 && palette.compactPanel == nil && palette.progressOfferID == nil &&
                    QuickActionCodexRunner.requests == 1, "unexpected click or stale progress on expired plan")
        print("PASS: restoring a review never confirmed it, revoked progress could not reopen after expiration")

        palette.buttonPreview = .extended
        try submit("请按三次名为「Fixture counter」的按钮")
        try wait("offline approved plan") { !view.confirm.isHidden || !palette.hasTask }
        view.layoutSubtreeIfNeeded()
        try checkCodexReview(view.taskCard, count: 3)
        try require(try ownedCount() == 4, "unexpected preapproval click")
        try rejectOldActions(2)
        print("PASS: old panel controls rejected on reopen and replacement, count remained 4 until fresh approval")
        palette.buttonPreview = .standard
        let choice = try chooseProgress(at: 4)
        let previewStart = ContinuousClock.now
        try press(view.confirm)
        try require(try view.approvalProgress == nil && choice.superview == nil && !choice.isEnabled &&
                    palette.compactPanel?.strip.stop.isEnabled == true &&
                    !palette.isVisible && (try ownedCount()) == 4, "approval progress did not precede dispatch")
        print("PASS: explicit approval opened progress before any click and kept Stop available")
        guard let initialExecution = palette.compactPanel, initialExecution.isVisible,
              let oldExecutionStop = initialExecution.onStop, let owner = palette.stopTaskID
        else { throw Failure(description: "initial execution strip") }
        initialExecution.onHide?()
        guard let restoreExecution = palette.progressOfferID else { throw Failure(description: "lost execution offer") }
        palette.restoreProgress(id: restoreReview)
        try require(palette.compactPanel == nil && palette.stopTaskID == owner, "first proposal owned later progress")
        palette.restoreProgress(id: restoreExecution)
        oldExecutionStop()
        guard let activeStrip = palette.compactPanel, activeStrip !== initialExecution,
              activeStrip.isVisible, !activeStrip.isKeyWindow, palette.stopTaskID == owner,
              NSWorkspace.shared.frontmostApplication?.processIdentifier == front
        else { throw Failure(description: "missing floating execution progress") }
        try wait("observed first of three") {
            let count = try ownedCount()
            try require(!palette.isVisible && palette.hasTask && count <= 5, "plan ended early or out of order")
            if count == 5 {
                try require(previewStart.duration(to: .now) >= .milliseconds(1550), "preview shortened by preference")
            }
            return count == 5 && latest == .previewing(2, 3) &&
                view.status.stringValue == L10n.f("codex.stepPreview", 2, 3)
        }
        activeStrip.strip.layoutSubtreeIfNeeded()
        try require(activeStrip.strip.detail.stringValue.contains("2/3") && activeStrip.strip.stop.isEnabled &&
                    activeStrip.strip.stage.stringValue == L10n.t("codex.compactPreview") &&
                    activeStrip.strip.pause == nil && palette.writingPauseID == nil &&
                    activeStrip.strip.expand.toolTip?.contains("Fixture counter") == false, "wrong floating progress")
        post(NSWorkspace.screensDidSleepNotification)
        post(NSWorkspace.willSleepNotification)
        try require(activeStrip.strip.stop.isHidden && activeStrip.onStop == nil &&
                    activeStrip.strip.stage.stringValue == L10n.t("codex.compactStopped") &&
                    activeStrip.strip.expand.toolTip?.contains(L10n.f("codex.sent", 1)) == true,
                    "missing external dispatch notice")
        try require(!palette.hasTask && latest == .stopped(1) && view.progress.stringValue == "1/3",
                    "interruption lost the independent first receipt")
        let limit = ContinuousClock.now + .seconds(2)
        try wait("no step after display sleep", timeout: 5) {
            try require(try ownedCount() == 5, "later click after workspace transition")
            return ContinuousClock.now >= limit
        }
        palette.show()
        palette.confirm()
        try require(!palette.hasTask && view.confirm.isHidden && latest == nil &&
                    view.progress.stringValue == "1/3" && QuickActionCodexRunner.requests == 2,
                    "stopped plan restarted")
        palette.restoreProgress(id: restoreExecution)
        try require(palette.compactPanel == nil && !activeStrip.isVisible && palette.progressOfferID == nil,
                    "orphaned progress on reopen")
        print("PASS: restored execution kept its original timing and task with one receipt after stop")
        print("PASS: compact panel kept approval and dispatch uncertainty separate")
        print("PASS: external preview survived preference change, first press after at least 1550 ms, second interrupted")
        print("PASS: workspace interrupted voice, pending review and hidden plan at 1/3")

        try submit("请标出「Fixture counter」按钮")
        try wait("one highlighted control") { !palette.hasTask }
        let follow = L10n.t("codex.followCommand")
        try require(view.status.stringValue == L10n.f("codex.followHint", follow) &&
                    view.confirm.isHidden && view.input.stringValue.isEmpty &&
                    QuickActionCodexRunner.requests == 3, "no follow-up after one highlight")
        try require(try ownedCount() == 5, "highlight changed the counter")
        try submit(follow)
        try wait("new follow-up review") { !view.confirm.isHidden || !palette.hasTask }
        view.layoutSubtreeIfNeeded()
        try checkCodexReview(view.taskCard, count: 1)
        try require(view.confirm.isEnabled && !view.confirm.isHidden && !view.submit.isEnabled &&
                    view.approvalProgress?.state == .off && !view.wantsApprovalProgress &&
                    QuickActionCodexRunner.requests == 3, "missing review or unexpected planner request")
        try require(try ownedCount() == 5, "follow-up pressed before confirmation")
        try press(view.confirm)
        try require(palette.isVisible && palette.compactPanel == nil, "unchecked plan hid the panel")
        palette.confirm()
        try wait("one fresh press") {
            let count = try ownedCount()
            try require(count <= 6, "duplicate follow-up click")
            return !palette.hasTask && count == 6
        }
        try require(view.status.stringValue == L10n.f("codex.sent", 1) && view.confirm.isHidden,
                    "missing receipt for local follow-up")
        palette.submit()
        try require(!palette.hasTask && view.status.stringValue == L10n.t("codex.followMissing") &&
                    QuickActionCodexRunner.requests == 3, "replayed the previous highlight")
        try require(try ownedCount() == 6, "unexpected extra press")
        print("PASS: one highlight, local reference, new approval, exactly one press on original window")

        // Separate, explicitly reviewed proposals. Never retry an uncertain
        // press. Both tests require the independent counter to stay at six.
        palette.buttonPreview = .extended
        try submit("请点击「Fixture counter」两次")
        try wait("review before change") { !view.confirm.isHidden || !palette.hasTask }
        view.layoutSubtreeIfNeeded()
        try checkCodexReview(view.taskCard, count: 2)
        try press(view.confirm)
        try wait("first preview before plan change") { latest == .previewing(1, 2) }
        view.taskCard.setSteps(["Changed", "Changed"], completed: 0, active: 0, dispatched: true)
        try wait("declined changed plan") { !palette.hasTask }
        try require(view.status.stringValue == L10n.t("quick.changed") &&
                    view.confirm.isHidden && QuickActionCodexRunner.requests == 4 && (try ownedCount()) == 6,
                    "stale plan dispatched")
        print("PASS: replacing the displayed plan during an approved external preview prevented the first press")

        try submit("请按三次名为「Fixture counter」的按钮")
        try wait("review before expiry") { !view.confirm.isHidden || !palette.hasTask }
        view.layoutSubtreeIfNeeded()
        try checkCodexReview(view.taskCard, count: 3)
        let lateApproval = ContinuousClock.now + .seconds(19)
        try wait("held approval", timeout: 22) {
            try require(palette.hasTask && !view.confirm.isHidden && view.confirm.isEnabled, "premature expiry")
            return ContinuousClock.now >= lateApproval
        }
        try require(try ownedCount() == 6, "unapproved change")
        try press(view.confirm)
        try wait("preview near deadline") { latest == .previewing(1, 3) }
        try wait("expired during preview") { !palette.hasTask }
        try require(view.status.stringValue == L10n.t("quick.expired") &&
                    view.confirm.isHidden && QuickActionCodexRunner.requests == 5 && (try ownedCount()) == 6,
                    "late preview bypassed approval deadline")
        print("PASS: real 19-second approval wait plus extended preview expired before external dispatch")

        // Two distinct offline proposals on our disposable windows. Only
        // alter the local review label, never change the actual binding.
        guard let other = windows.last, other != window else { throw Failure(description: "no decoy") }
        for afterApproval in [false, true] {
            try submit("请点击「Fixture counter」两次")
            try wait("review before target change") { !view.confirm.isHidden || !palette.hasTask }
            _ = try checkedWindow()
            try checkCodexReview(view.taskCard)
            if afterApproval {
                try press(view.confirm)
                try wait("preview before target change") { latest == .previewing(1, 2) }
            }
            let field = try checkedWindow()
            field.stringValue = "#\(other)"
            if !afterApproval { try press(view.confirm) }
            try wait("declined changed window label") { !palette.hasTask }
            try require(view.status.stringValue == L10n.t("quick.changed") && view.confirm.isHidden &&
                        !view.taskCard.subviews.contains(where: { $0.accessibilityIdentifier() == "quick.plan-window" }) &&
                        QuickActionCodexRunner.requests == (afterApproval ? 7 : 6) && (try ownedCount()) == 6,
                        "window mismatch not refused")
        }
        print("PASS: changed window numbers refused before approval and during preview, counter 6")

        // Stop synchronously during publication of the checked progress
        // strip. There is no new planner request after this approval.
        try submit("请点击「Fixture counter」两次")
        try wait("stop at progress handoff") { !view.confirm.isHidden || !palette.hasTask }
        view.layoutSubtreeIfNeeded()
        try checkCodexReview(view.taskCard)
        let stopChoice = try chooseProgress(at: 6)
        var stoppedAtHandoff = false
        palette.onTaskChanged = { [weak palette] activity in
            guard let palette, let bar = palette.compactPanel, !stoppedAtHandoff, activity?.active == true,
                  !palette.isVisible, bar.strip.stop.isEnabled else { return }
            stoppedAtHandoff = true
            bar.onStop?()
        }
        try press(view.confirm)
        try require(stoppedAtHandoff && !palette.hasTask && stopChoice.superview == nil &&
                    view.approvalProgress == nil && QuickActionCodexRunner.requests == 8,
                    "handoff did not honor immediate Stop")
        let afterStop = ContinuousClock.now + .milliseconds(2100)
        try wait("no click after immediate stop", timeout: 5) {
            try require(try ownedCount() == 6 && !palette.hasTask, "sent a step after stop")
            return ContinuousClock.now >= afterStop
        }
        print("PASS: synchronous Stop during progress publication prevented all dispatch, counter 6")
#else
        // Only this explicit opt-in may send the synthetic goal and owned button labels to Codex.
#if XYZLCU_SAMPLE_PLAN
        guard ProcessInfo.processInfo.environment["XYZLCU_TEST_SAMPLE_PLAN"] == "1",
              ProcessInfo.processInfo.environment["XYZLCU_TEST_CODEX"] != "1" else {
            throw Failure(description: "missing isolated sample mode")
        }
#else
        guard ProcessInfo.processInfo.environment["XYZLCU_TEST_CODEX"] == "1",
              ProcessInfo.processInfo.environment["XYZLCU_TEST_SAMPLE_PLAN"] != "1" else { return }
#endif
        try require(view.approvalProgress == nil && panel.isKeyWindow && view.input.stringValue.isEmpty,
                    "unexpected external input before the cue")
        try press(view.spoken)
        guard let editor = view.input.currentEditor() as? NSTextView, editor.string.isEmpty,
              panel.firstResponder === editor, view.progress.stringValue == "1:30",
              !view.showsAutomaticProgressHint else { throw Failure(description: "external phrase prompt") }
        let goal = "请点击「Fixture counter」两次"
        editor.insertText(goal + "，" + L10n.t("codex.phrase"), replacementRange: NSRange(location: 0, length: 0))
        try require(!palette.hasTask, "premature external request")
        try wait("external cue admission", timeout: 5) { palette.hasTask }
        try require(view.submitted.text.string.utf8.elementsEqual(goal.utf8), "cue suffix reached the goal")
        try wait("no Codex review", timeout: 125) {
            try require(palette.isVisible && palette.compactPanel == nil, "external review automatically hidden")
            return (!view.confirm.isHidden && view.confirm.isEnabled) || view.submit.isEnabled
        }
        try require(!view.confirm.isHidden && view.confirm.isEnabled && !view.submit.isEnabled,
                    "Codex did not offer a complete review: " + view.status.stringValue)
        view.layoutSubtreeIfNeeded()
        try checkCodexReview(view.taskCard)
        try require(try ownedCount() == 4, "Codex preview changed the count before approval")
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let firstChoice = try chooseProgress(at: 4)
        try press(view.confirm)
        guard let mini = palette.compactPanel, mini.isVisible, !mini.isKeyWindow,
              mini.strip.stop.isEnabled, firstChoice.superview == nil, view.approvalProgress == nil,
              NSWorkspace.shared.frontmostApplication?.processIdentifier == front else {
            throw Failure(description: "first progress transfer")
        }
        let atCollapse = try ownedCount()
        try require(!palette.isVisible && palette.hasTask && atCollapse == 4,
                    "Codex task did not stay active in the background before dispatch")
        // Observe both independent state publications. Never repeat a press or a plan on a missing receipt.
        let receipt = L10n.f("codex.sent", 2)
        var observed = atCollapse
        try wait("missing Codex dispatch receipt or independent count", timeout: 45) {
            try require(!palette.isVisible, "panel reopened during background dispatch")
            let count = try ownedCount()
            try require(count >= observed && count <= observed + 1 && count <= 6, "unexpected Codex count")
            observed = count
            guard !palette.hasTask else { return false }
            try require(view.confirm.isHidden && view.status.stringValue == receipt,
                        "unexpected Codex receipt: " + view.status.stringValue)
            return observed == 6
        }
        try require(mini.strip.stop.isHidden && mini.strip.markers.progress == nil &&
                    mini.strip.stage.stringValue == L10n.f("codex.compactSent", 2) &&
                    NSWorkspace.shared.frontmostApplication?.processIdentifier == front,
                    "sent steps appeared as verified results or took focus")
        print("PASS: one external cue kept the full review visible, checkbox waited for confirmation and the strip showed a dispatch receipt")
        palette.show()
        try require(palette.isVisible && !palette.hasTask && view.confirm.isHidden && view.status.stringValue == receipt,
                    "reopening the panel lost the Codex receipt")
        try require(try ownedCount() == 6, "reopening the panel changed the counter")
#if XYZLCU_SAMPLE_PLAN
        try require(QuickActionCodexRunner.requests == 1, "unexpected sample requests before receipt")
        print("PASS: owned sample plan confirmed once, hidden counter 4 -> 5 -> 6, receipt restored")
#else
        print("PASS: owned Codex plan confirmed once, hidden counter 4 -> 5 -> 6, receipt restored")
#endif

        // A different request with its own review. Stop following the first
        // acknowledged press before issuing any of the two remaining ones.
        try submit("请按三次名为「Fixture counter」的按钮")
        try wait("no stop-test plan", timeout: 125) {
            (!view.confirm.isHidden && view.confirm.isEnabled) || view.submit.isEnabled
        }
        view.layoutSubtreeIfNeeded()
        try require(!view.confirm.isHidden && !view.submit.isEnabled,
                    "stop test did not reach review: " + view.status.stringValue)
        try checkCodexReview(view.taskCard, count: 3)
        try require(try ownedCount() == 6, "unexpected stop-test preview change")
        let secondChoice = try chooseProgress(at: 6)
        try require(firstChoice !== secondChoice, "plan reused a previous checkbox")
        try press(view.confirm)
        guard let current = palette.compactPanel, current !== mini, !palette.isVisible,
              current.isVisible, current.strip.stop.isEnabled, !current.isKeyWindow else {
            throw Failure(description: "missing Stop in fresh progress strip")
        }
        palette.confirm()
        try wait("first acknowledged step", timeout: 15) {
            let counter = try ownedCount()
            try require(palette.hasTask && counter <= 7, "stop-test plan ended early")
            return counter == 7 && view.status.stringValue == L10n.f("codex.doing", 2, 3)
        }
        current.strip.layoutSubtreeIfNeeded()
        let stop = current.strip.stop
        let point = stop.convert(.init(x: stop.bounds.midX, y: stop.bounds.midY), to: current.strip.superview)
        try require(current.strip.hitTest(point) === stop && current.strip.markers.progress?.markers ==
                    [.past, .current, .remaining] && current.strip.detail.stringValue.contains("2/3") &&
                    stop.sendAction(stop.action, to: stop.target), "cannot stop second step in the strip")
        try require(!palette.hasTask && current.strip.stop.isHidden && current.strip.markers.progress == nil &&
                    current.strip.stage.stringValue == L10n.t("codex.compactStopped") &&
                    NSWorkspace.shared.frontmostApplication?.processIdentifier == front,
                    "stale floating controls or lost uncertain receipt")
        print("PASS: floating Stop at the second step retained one dispatch and removed step markers")
        palette.show()
        palette.confirm()
        let expected = L10n.f("codex.sent", 1) + " " + L10n.t("quick.stopped")
        try require(!palette.hasTask && view.confirm.isHidden && view.stop.isHidden &&
                    view.progress.stringValue == "1/3" && view.status.stringValue == expected,
                    "no stopped partial receipt: " + view.status.stringValue)
        let until = ProcessInfo.processInfo.systemUptime + 2
        try wait("stop observation", timeout: 5) {
            try require(try ownedCount() == 7, "post-stop action observed")
            return ProcessInfo.processInfo.systemUptime >= until
        }
#if XYZLCU_SAMPLE_PLAN
        try require(QuickActionCodexRunner.requests == 2, "unexpected sample requests after stop")
#endif
        print("PASS: stopped after one of three, retained 1/3 receipt, counter stayed 7")
#endif
    }
}

#if XYZLCU_OFFLINE_PANEL || XYZLCU_SAMPLE_PLAN
/// Only compiled by the private panel fixture. The shipping CLI adapter is
/// absent here. Restrict these replies to the three fixed fixture questions.
@MainActor
enum QuickActionCodexRunner {
    enum Failure: Error { case unavailable, timeout, failed }
    static var requests = 0

    static func request(prompt: String, schema: Data,
                        progress: @Sendable (QuickCodexEvents.Event) -> Void) async throws -> Data {
        requests += 1
        guard let payload = prompt.split(separator: "\n").last,
              let request = try JSONValue.parse(Data(payload.utf8)).object,
              let buttons = request["buttons"]?.object,
              let goal = request["goal"]?.string else { throw Failure.failed }
        let choices = buttons.filter { $0.value.string == "Fixture counter" }
        guard choices.count == 1, let id = choices.first?.key else { throw Failure.failed }
        let count: Int, kind: String
        switch goal {
        case "请点击「Fixture counter」两次": count = 2; kind = "press"
        case "请按三次名为「Fixture counter」的按钮": count = 3; kind = "press"
        case "请标出「Fixture counter」按钮": count = 1; kind = "show"
        default: throw Failure.failed
        }
        let action = JSONValue.object(["kind": .string(kind), "target": .string(id)])
        return JSONValue.object(["outcome": .string("plan"),
                                 "steps": .array(Array(repeating: action, count: count))]).canonicalData()
    }
}
#endif
