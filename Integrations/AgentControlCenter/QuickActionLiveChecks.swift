import AppKit

/// Opt-in checks in XYZLCU with background services isolated. Only explicit
/// --selftest-codex* arguments authorize a live, built-in test request.
/// Insert synthetic text into our own field editor. No global events, user
/// targets, microphone recording, system Dictation activation or TCC requests.
@MainActor
struct QuickActionLiveChecks {
    struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ message: String) { description = message }
    }

    let palette: QuickActionController
    let menu: NSMenu
    let status: NSStatusBarButton
    private var view: QuickActionView { palette.view }
    private var activity: NSMenuItem? {
        menu.items.first { $0.identifier?.rawValue == "quick.activity" }
    }
    private func taskSettings() throws -> NSMenu {
        guard let settings = menu.items.first(where: { $0.identifier?.rawValue == "quick.settings" })?.submenu
        else { throw Failure("missing task settings") }
        return settings
    }

    private var stopIndex: Int { menu.indexOfItem(withTitle: L10n.t("codex.stopMenu")) }

    private func check(_ condition: Bool, _ point: String) throws {
        if !condition { throw Failure(point + " / " + view.status.stringValue) }
    }

    private func wait(_ point: String, seconds: Int = 115, for condition: () -> Bool) async throws {
        let end = ContinuousClock.now + .seconds(seconds)
        while !condition() {
            try check(ContinuousClock.now < end, point)
            try await Task.sleep(for: .milliseconds(40))
        }
    }

    private func press(_ button: NSButton) throws {
        view.layoutSubtreeIfNeeded()
        let point = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: view.superview)
        try check(!button.isHidden && button.isEnabled && view.hitTest(point) === button, "button hit test")
        try check(button.sendAction(button.action, to: button.target), "local button action")
    }

    private func fill(_ text: String, submit: Bool) throws {
        guard let window = view.window, window.makeFirstResponder(view.input),
              let editor = view.input.currentEditor() as? NSTextView,
              let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)
        else { throw Failure("no field editor") }
        editor.insertText(text, replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
        try check(editor.string == text && !palette.hasTask, "text insertion")
        if submit {
            window.sendEvent(event)
            try check(palette.hasTask && !view.submit.isEnabled, "Return")
        }
    }

    private func select(_ index: Int) throws {
        let picker = view.windows
        try check(picker.isEnabled && (0...1).contains(index), "only built-in tasks")
        picker.selectItem(at: index)
        try check(picker.sendAction(picker.action, to: picker.target), "picker")
        try check(view.mode.selectedSegment == 1 && picker.indexOfSelectedItem == index, "Codex mode")
    }

    private func show() throws {
        let first = menu.indexOfItem(withTitle: L10n.t("menu.codex.tasks"))
        try check(first >= 0, "menu command")
        menu.performActionForItem(at: first)
        try check(palette.isVisible, "show from menu")
    }

    /// One live call to show a built-in practice control. Follow with a
    /// simulated one-shot phrase. No access to an external window.
    func runFollowUp() async throws {
        try select(1)
        let goal = "「" + view.add.title + "」按钮在哪里？请标出位置。"
        try fill(goal, submit: true)
        try await wait("single highlight") { !palette.hasTask }
        let phrase = L10n.t("codex.followCommand")
        try check(view.status.stringValue == L10n.f("codex.followHint", phrase) &&
                  view.count.stringValue == "0" && view.input.stringValue.isEmpty &&
                  view.displayedPlaceholder == L10n.t("codex.followPlaceholder") && view.confirm.isHidden, "expected highlight only")
        print("PASS live single highlight with unchanged practice counter")
        guard let window = view.window,
              let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                                           timestamp: ProcessInfo.processInfo.systemUptime,
                                           windowNumber: window.windowNumber, context: nil,
                                           characters: "d", charactersIgnoringModifiers: "d",
                                           isARepeat: false, keyCode: 2),
              window.performKeyEquivalent(with: event)
        else { throw Failure("panel Command-D") }
        try check(view.status.stringValue == L10n.f("codex.armed", L10n.t("codex.phrase")), "follow-up arm")
        try fill(phrase + "，" + L10n.t("codex.phrase"), submit: false)
        try await wait("follow-up accepted", seconds: 4) { palette.hasTask }
        try press(view.close)
        try check(!palette.isVisible && stopIndex >= 0, "hidden local follow-up")
        try await wait("local follow-up", seconds: 5) { !palette.hasTask }
        try check(status.title.contains("✓") && view.count.stringValue == "1" && stopIndex < 0, "follow-up receipt")
        try show()
        palette.submit()
        try check(!palette.hasTask && view.count.stringValue == "1" &&
                  view.status.stringValue == L10n.t("codex.followMissing"), "reference consumed only once")
        print("PASS Command-D and synthetic suffix, hidden follow-up 0 to 1, duplicate refused")
    }

    /// A single fixed request to the signed-in CLI. The target is the
    /// app's in-memory counter. No global shortcut is registered.
    func runSummon() async throws {
        try select(1)
        let settings = try taskSettings()
        guard let preference = settings.items.first(where: { $0.identifier?.rawValue == "quick.phraseOnSummon" }),
              preference.state == .off, view.count.stringValue == "0" else { throw Failure("initial opt-in") }
        settings.performActionForItem(at: settings.index(of: preference))
        defer {
            if preference.state == .on { settings.performActionForItem(at: settings.index(of: preference)) }
        }
        try check(preference.state == .on && view.status.stringValue == L10n.t("codex.practiceHint"), "opt-in alone")
        try press(view.close)
        try show()
        let suffix = L10n.t("codex.phrase")
        try check(view.status.stringValue == L10n.f("codex.armed", suffix) &&
                  view.input.stringValue.isEmpty && !palette.hasTask, "empty practice summon")
        print("PASS explicit menu summon waits for one phrase in empty Practice")
        let goal = "请先清零，再帮我加三次"
        try fill(goal + "，" + suffix + "。", submit: false)
        try check(view.status.stringValue == L10n.t("codex.phrasePending"), "pending cue")
        try await wait("automatic submission", seconds: 4) { palette.hasTask }
        try check(view.input.stringValue == goal && view.submitted.text.string == goal, "clean request")
        try press(view.close)
        try check(!palette.isVisible && stopIndex >= 0 && activity?.title == L10n.t("codex.planning"),
                  "hidden planning and stop")
        print("PASS synthetic ordered phrase submitted once without Return or button and hidden planning shows Stop")
        var observed = [Int]()
        try await wait("live Practice plan") {
            if let current = (1...4).first(where: { activity?.title == QuickTaskActivity.running($0, 4).title }),
               status.title.contains("\(current)/4"), !palette.isVisible, stopIndex >= 0, observed.last != current {
                observed.append(current)
            }
            return !palette.hasTask
        }
        try check(observed == [1, 2, 3, 4] && !palette.isVisible && view.count.stringValue == "3" &&
                  status.title.contains("✓") && activity?.title == QuickTaskActivity.done(4).title && stopIndex < 0,
                  "background steps, counter and hidden receipt \(observed)")
        print("PASS live Codex plan, menu steps 1/4 through 4/4 while hidden, counter 3 and completion receipt")
        guard let receipt = menu.items.firstIndex(where: { $0.identifier?.rawValue == "quick.activity" })
        else { throw Failure("activity entry") }
        menu.performActionForItem(at: receipt)
        try check(palette.isVisible && !palette.hasTask && activity == nil && status.title.isEmpty &&
                  view.status.stringValue == QuickTaskActivity.done(4).title, "receipt reopened")
        settings.performActionForItem(at: settings.index(of: preference))
        try check(preference.state == .off && view.count.stringValue == "3", "opt-out")
        print("PASS reopening the receipt preserved the result, cleared the badge and did not rearm")
    }

    private func tap(_ button: NSButton, in mini: QuickProgressPanel) throws {
        mini.strip.layoutSubtreeIfNeeded()
        let center = NSPoint(x: button.bounds.midX, y: button.bounds.midY)
        let point = button.convert(center, to: mini.strip.superview)
        try check(mini.isVisible && mini.occlusionState.contains(.visible) && !mini.isKeyWindow &&
                  button.isEnabled && !button.isHidden && mini.strip.hitTest(point) === button, "progress hit test")
        try check(button.sendAction(button.action, to: button.target), "progress action")
    }

    /// Only the built-in counter. Observe our own NSPanel's visibility,
    /// then stop after the reset and first increment of the live plan.
    func runCompact() async throws {
        try await runCompact(automatic: false)
    }

    func runCompact(automatic: Bool, once: Bool = false, longer: Bool = false) async throws {
        try await runCompact(automatic: automatic, once: once, longer: longer, menuStop: false)
    }

    func runCompact(automatic: Bool, once: Bool, longer: Bool, menuStop: Bool, panelPhrase: Bool = false) async throws {
        try select(1)
        try check(view.count.stringValue == "0" && palette.compactPanel == nil, "initial counter")
        let settings = try taskSettings()
        let preview = settings.items.first { $0.identifier?.rawValue == "quick.buttonPreview" }
        if longer {
            guard let preview, preview.state == .off, palette.buttonPreview == .standard else {
                throw Failure("button preview default")
            }
            settings.performActionForItem(at: settings.index(of: preview))
            try check(preview.state == .on && palette.buttonPreview == .extended && !palette.hasTask, "preview opt-in")
        }
        let goal = "请先清零，再帮我加三次"
        let options = ["quick.phraseOnSummon", "quick.compactOnPhrase"].compactMap { id in
            settings.items.first { $0.identifier?.rawValue == id }
        }
        defer {
            if longer, let preview, preview.menu === settings, preview.state == .on {
                settings.performActionForItem(at: settings.index(of: preview))
            }
            if automatic && !once {
                for option in options.reversed() where option.state == .on {
                    settings.performActionForItem(at: settings.index(of: option))
                }
            }
        }
        if automatic {
            try check(options.count == 2 && options.allSatisfy { $0.state == .off }, "opt-in defaults")
            if panelPhrase {
                let offer = view.panelPhrase
                guard let action = offer.action, let target = offer.target else { throw Failure("empty phrase button") }
                try press(offer)
                try check(view.progress.stringValue == "1:30" && offer !== view.panelPhrase &&
                          offer.superview == nil && offer.window == nil && !offer.isEnabled &&
                          offer.target == nil && offer.action == nil &&
                          view.panelPhrase.isHidden && !view.panelPhrase.isEnabled &&
                          palette.onePhraseOffer == nil && !palette.hasTask, "visible phrase entry")
                view.window?.cancelOperation(nil)
                let next = view.panelPhrase
                try check(offer !== next && offer.superview == nil && !next.isHidden && next.isEnabled &&
                          NSApp.sendAction(action, to: target, from: offer) && view.progress.stringValue.isEmpty &&
                          !palette.hasTask && palette.isVisible, "old panel button armed again")
                print("PASS pressing the visible phrase button then Escape replaced it and refused a delayed action")
                try press(next)
                try check(palette.isVisible && !palette.hasTask && !palette.automaticProgressEnabled &&
                          options.allSatisfy { $0.state == .off }, "visible button changed settings")
                print("PASS the new panel button armed empty Practice with both launch preferences off")
            } else if once {
                try press(view.close)
                menu.delegate?.menuNeedsUpdate?(menu)
                guard let item = menu.items.first(where: { $0.identifier?.rawValue == "quick.once" }),
                      item.isEnabled && item.representedObject != nil else { throw Failure("single invocation") }
                menu.performActionForItem(at: menu.index(of: item))
                try check(palette.isVisible && !palette.hasTask && item.representedObject == nil &&
                          !palette.automaticProgressEnabled && options.allSatisfy { $0.state == .off },
                          "single action changed settings")
                print("PASS one menu item armed empty Practice with both launch preferences off")
            } else {
                for option in options { settings.performActionForItem(at: settings.index(of: option)) }
                try check(options.allSatisfy { $0.state == .on } && palette.automaticProgressEnabled &&
                          !palette.hasTask && palette.compactPanel == nil, "automatic opt-in")
                try press(view.close)
                try show()
            }
            view.layoutSubtreeIfNeeded()
            try check(view.showsAutomaticProgressHint && view.input.stringValue.isEmpty &&
                      view.status.stringValue == L10n.f("codex.armed", L10n.t("codex.phrase")),
                      "automatic compact cue")
        }
        guard let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        else { throw Failure("no foreground identity") }
        if automatic {
            try fill(goal + "，" + L10n.t("codex.phrase") + "。", submit: false)
            try check(view.status.stringValue == L10n.t("codex.phrasePending") && palette.isVisible &&
                      palette.compactPanel == nil, "premature transition")
            try await wait("automatic transition", seconds: 5) { palette.hasTask }
            try check(view.input.stringValue == goal && view.submitted.text.string == goal &&
                      !palette.isVisible && palette.compactPanel != nil, "automatic compact submission")
            print("PASS armed empty Practice accepted a synthetic phrase and floated without Return or a compact click")
        } else {
            try fill(goal, submit: true)
            try press(view.compact)
        }
        guard let initialStrip = palette.compactPanel, !palette.isVisible, initialStrip.isVisible,
              !initialStrip.canBecomeKey, !initialStrip.canBecomeMain, !initialStrip.isKeyWindow, initialStrip.strip.stop.isEnabled,
              stopIndex >= 0, initialStrip.strip.stage.stringValue == L10n.t("codex.compactPlanning")
        else { throw Failure("planning panel") }
        try await wait("own progress panel on screen", seconds: 4) { initialStrip.occlusionState.contains(.visible) }
        try check(NSWorkspace.shared.frontmostApplication?.processIdentifier == front, "progress activation")
        print("PASS compact progress visible, full palette hidden and foreground unchanged")
        let mini: QuickProgressPanel
        if menuStop {
            let previous = view.stop
            guard let action = previous.action, previous.target === palette,
                  let owner = palette.stopTaskID, previous.isEnabled, !previous.isHidden else {
                throw Failure("no full-panel control")
            }
            try check(NSApp.sendAction(action, to: palette, from: previous) &&
                      palette.stopTaskID == owner && !palette.isVisible && initialStrip.isVisible,
                      "hidden panel control stopped this task")
            print("PASS hidden full-panel Stop refused while the progress strip owned the presentation")
            guard let initialScreen = initialStrip.screen else { throw Failure("missing progress screen") }
            let before = initialStrip.frame
            initialStrip.setFrameOrigin(.init(x: initialScreen.visibleFrame.minX + 22,
                                              y: initialScreen.visibleFrame.minY + 34))
            let moved = initialStrip.frame
            try check(moved != before && initialStrip.screen === initialScreen &&
                      QuickProgressPanel.placement(near: moved, on: initialScreen.visibleFrame) == moved,
                      "no distinct progress position")
            try tap(initialStrip.strip.expand, in: initialStrip)
            try check(palette.isVisible && !initialStrip.isVisible && palette.compactPanel == nil &&
                      previous.superview == nil && !previous.isEnabled && view.stop !== previous &&
                      NSApp.sendAction(action, to: palette, from: previous) && palette.stopTaskID == owner &&
                      view.stop.isEnabled && !view.stop.isHidden && stopIndex >= 0, "old panel stopped resumed view")
            try press(view.compact)
            guard let reopened = palette.compactPanel, reopened !== initialStrip,
                  reopened.isVisible, !palette.isVisible, palette.stopTaskID == owner else {
                throw Failure("progress strip did not return")
            }
            try await wait("reopened progress strip", seconds: 4) { reopened.occlusionState.contains(.visible) }
            try check(NSWorkspace.shared.frontmostApplication?.processIdentifier == front,
                      "return to strip changed foreground")
            print("PASS expanded and returned to progress, detached Stop refused, task identity and foreground unchanged")
            try check(reopened.screen === initialScreen && reopened.frame == moved, "details lost the last position")
            print("PASS the new progress strip returned to the moved position after viewing details")
            guard let screen = reopened.screen, let oldStop = reopened.onStop,
                  let prior = activity, let priorAction = prior.action, let current = prior.target else {
                throw Failure("missing progress context")
            }
            let origin = NSPoint(x: screen.visibleFrame.minX + 36, y: screen.visibleFrame.maxY - 104)
            reopened.setFrameOrigin(origin)
            let saved = reopened.frame
            try tap(reopened.strip.hide, in: reopened)
            menu.delegate?.menuNeedsUpdate?(menu)
            guard let restore = menu.items.first(where: { $0.identifier?.rawValue == "quick.restoreProgress" }),
                  restore.isEnabled, restore.title == L10n.t("codex.compact"),
                  let action = restore.action, let target = restore.target,
                  let copy = restore.copy() as? NSMenuItem, let duplicate = prior.copy() as? NSMenuItem else {
                throw Failure("missing progress menu")
            }
            try check(NSApp.sendAction(action, to: target, from: copy) &&
                      NSApp.sendAction(priorAction, to: current, from: duplicate) &&
                      !palette.isVisible && palette.compactPanel == nil && palette.stopTaskID == owner,
                      "detached progress action reached the active job")
            print("PASS hiding the moved strip kept the task, copied summary and restore items were refused")
            menu.performActionForItem(at: menu.index(of: restore))
            guard let restored = palette.compactPanel, restored !== reopened else {
                throw Failure("progress menu did not create a new strip")
            }
            oldStop()
            try await wait("menu progress visibility", seconds: 4) { restored.occlusionState.contains(.visible) }
            menu.delegate?.menuNeedsUpdate?(menu)
            try check(!palette.isVisible && restored.isVisible && !restored.isKeyWindow && saved == restored.frame &&
                      palette.stopTaskID == owner && restored.strip.stop.isEnabled && stopIndex >= 0 &&
                      NSWorkspace.shared.frontmostApplication?.processIdentifier == front &&
                      restore.menu == nil && !menu.items.contains { $0.identifier?.rawValue == "quick.restoreProgress" },
                      "position, task or foreground changed while restoring")
            mini = restored
            print("PASS menu restored progress at its last position without expanding, activating or changing the active task")
        } else {
            mini = initialStrip
        }
        if longer {
            try await wait("first preview") { activity?.title == QuickTaskActivity.previewing(1, 4).title || !palette.hasTask }
            mini.strip.layoutSubtreeIfNeeded()
            try check(palette.hasTask && mini.strip.stage.stringValue == L10n.t("codex.compactPreview") &&
                      mini.strip.markers.progress?.markers == [.current, .remaining, .remaining, .remaining] &&
                      mini.strip.detail.stringValue.contains("1/4") && status.title.contains("1/4") && stopIndex >= 0,
                      "first button preview")
            print("PASS first action previewed at 1/4 with Stop available in the menu and the floating panel")
        }
        try await wait("first live increment") { view.count.stringValue == "1" || !palette.hasTask }
        if longer {
            try await Task.sleep(for: .milliseconds(900))
            try check(activity?.title == QuickTaskActivity.previewing(3, 4).title && mini.strip.stop.isEnabled,
                      "preview still interruptible after 900 ms")
            print("PASS button three still in preview after 900 ms with no second increment")
        }
        mini.strip.layoutSubtreeIfNeeded()
        try check(palette.hasTask && !palette.isVisible && view.count.stringValue == "1" &&
                  mini.strip.stage.stringValue == L10n.t(longer ? "codex.compactPreview" : "codex.compactRunning") &&
                  mini.strip.markers.progress?.markers == [.past, .past, .current, .remaining] &&
                  mini.strip.detail.stringValue.contains("3/4") && status.title.contains("3/4") &&
                  stopIndex >= 0, "compact running progress")
        print("PASS live plan at 3/4 on both surfaces after reset and one increment")
        if menuStop {
            guard let item = menu.item(at: stopIndex), item.menu === menu, item.isEnabled,
                  let id = item.representedObject as? UUID, palette.stopTaskID == id,
                  let copy = item.copy() as? NSMenuItem, copy !== item, copy.menu == nil,
                  let action = item.action, let target = item.target else { throw Failure("menu stop task") }
            // An AppKit action can reach a target after its sender is gone.
            // Even an identical detached item carrying the current ID is invalid.
            copy.representedObject = id
            try check(NSApp.sendAction(action, to: target, from: copy) && palette.stopTaskID == id &&
                      item.menu === menu && palette.hasTask && view.count.stringValue == "1",
                      "detached menu stopped live work")
            print("PASS a detached copy with the same task identity could not stop the current task")
            menu.performActionForItem(at: menu.index(of: item))
            try check(item.menu == nil && palette.stopTaskID == nil, "menu stop was not consumed")
        } else {
            try tap(mini.strip.stop, in: mini)
        }
        try await Task.sleep(for: .milliseconds(longer ? 2200 : 1600))
        mini.strip.layoutSubtreeIfNeeded()
        try check(!palette.hasTask && !palette.isVisible && mini.isVisible && !mini.isKeyWindow &&
                  mini.strip.stage.stringValue == L10n.t("codex.compactStopped") &&
                  mini.strip.markers.progress?.markers == [.past, .past, .remaining, .remaining] &&
                  mini.strip.detail.stringValue.contains("2/4") && mini.strip.stop.isHidden && mini.onStop == nil &&
                  view.count.stringValue == "1" && status.title.contains("■") && stopIndex < 0 &&
                  NSWorkspace.shared.frontmostApplication?.processIdentifier == front, "compact stop")
        if menuStop {
            print("PASS menu Stop kept 2/4 on the floating panel, counter 1, no later step or remaining stop action")
        } else {
            print("PASS local compact Stop kept 2/4, counter 1, no later step or remaining stop action")
        }
        try tap(mini.strip.expand, in: mini)
        try check(palette.isVisible && palette.compactPanel == nil && !mini.isVisible &&
                  view.count.stringValue == "1" && view.progress.stringValue == "2/4" &&
                  view.status.stringValue == L10n.t("quick.stopped") && status.title.isEmpty && activity == nil,
                  "compact receipt")
        print("PASS reopening the stopped task cleared the badge and kept its receipt")
        if once {
            try check(!palette.automaticProgressEnabled && options.allSatisfy { $0.state == .off } &&
                      !view.showsAutomaticProgressHint && !palette.hasTask, "one phrase state leaked")
        }
    }

    /// One fixed, text-only request. The distinctive opening appears only
    /// in the preference. No external selection, files, or pasteboard.
    func runWritingStyle() async throws {
        try select(0)
        let text = "青松组周五评审新原型，请提前准备演示稿。"
        let request = "整理成一则简短中文团队消息，保留组名和日期。"
        let preference = try QuickCodexDraft.WritingStyle("第一行以“会前提醒”四个字开头，只写一句。")
        let source = try QuickTextSource(text: text)
        try check(view.textIntake.receive?(.success(source)) == true && view.taskCard.showsDocument(text) &&
                  view.matchesWritingStyle(nil), "fixture preview")
        try fill(request, submit: false)
        print("PASS local sample and separate unsent request, no style yet")
        func edit() async throws -> QuickWritingStylePanel {
            try press(view.styleButton)
            try await wait("style editor", seconds: 5) {
                guard let editor = view.window?.attachedSheet as? QuickWritingStylePanel else { return false }
                return editor.isKeyWindow && editor.field.currentEditor() != nil
            }
            guard let editor = view.window?.attachedSheet as? QuickWritingStylePanel else { throw Failure("sheet") }
            return editor
        }
        func finish(_ button: NSButton) async throws {
            try check(button.isEnabled && button.window?.isKeyWindow == true, "local action unavailable")
            button.performClick(nil)
            try await wait("style response", seconds: 5) {
                view.window?.attachedSheet == nil && view.window?.isKeyWindow == true &&
                    view.styleButton.isEnabled && view.input.currentEditor() != nil
            }
        }
        let sheet = try await edit()
        guard let field = sheet.field.currentEditor() as? NSTextView, field.string.isEmpty, !sheet.remove.isEnabled
        else { throw Failure("initial style") }
        field.insertText(preference.text, replacementRange: .init(location: 0, length: 0))
        try await finish(sheet.apply)
        try check(!palette.hasTask && view.matchesWritingStyle(preference) && view.taskCard.showsDocument(text) &&
                  view.input.currentEditor()?.string == request, "preference changed source or request")
        print("PASS applied the visible preference without submitting or replacing the input")
        try press(view.submit)
        try check(palette.hasTask && view.matchesWritingStyle(preference) && !view.styleButton.isEnabled &&
                  view.submitted.text.string == request, "style task admission")
        try press(view.compact)
        try check(!palette.isVisible && palette.compactPanel?.isVisible == true && stopIndex >= 0, "compact task")
        print("PASS single live revision admitted with compact progress and Stop")
        try await wait("styled revision") { !palette.hasTask }
        try check(status.title.contains("✓") && stopIndex < 0, "revision receipt")
        try show()
        guard let body = view.taskCard.subviews.compactMap({ $0 as? NSScrollView }).first?.documentView as? NSTextView,
              view.versions.numberOfItems == 2, view.versions.indexOfSelectedItem == 1,
              view.matchesWritingStyle(preference), body.string.hasPrefix("会前提醒"),
              body.string.contains("青松"), body.string.contains("周五"), !body.string.contains(preference.text)
        else { throw Failure("result did not match the requested opening and source details") }
        let result = body.string
        try await Task.detached(priority: .utility) { try Self.checkExport(result) }.value
        print("PASS returned text has the style-only opening and original team and date, exact temporary export")
        view.versions.selectItem(at: 0)
        try check(view.versions.sendAction(view.versions.action, to: view.versions.target) &&
                  view.taskCard.showsDocument(text) && view.matchesWritingStyle(preference), "original version")
        let removal = try await edit()
        try check(removal.field.currentEditor()?.string == preference.text && !removal.apply.isEnabled, "reopen preference")
        try await finish(removal.remove)
        try check(!palette.hasTask && view.matchesWritingStyle(nil) && view.taskCard.showsDocument(text) &&
                  view.versions.numberOfItems == 2, "remove changed the document")
        print("PASS original unchanged, preference survives version switch, removal does not dispatch")
    }

    /// A single text-only revision of an excerpt. Every string is synthetic.
    /// Select inside our own preview and leave the first draft unsent.
    func runExcerpt() async throws {
        try await runExcerpt(voice: false)
    }

    func runExcerpt(voice: Bool) async throws {
        try select(0)
        let passage = "青松组周五评审新原型，请提前准备演示稿。"
        let source = "红枫项目会后记录\n\n" + passage + "\n\n白桦组下周回访。"
        let pending = "保留给原稿的本地任务"
        let text = try QuickTextSource(text: source)
        try check(view.textIntake.receive?(.success(text)) == true && view.taskCard.showsDocument(source),
                  "excerpt original")
        try fill(pending, submit: false)
        guard let window = view.window,
              let doc = view.taskCard.subviews.compactMap({ $0 as? NSScrollView }).first?.documentView as? NSTextView,
              view.excerpt.isHidden, window.makeFirstResponder(doc) else { throw Failure("excerpt preview") }
        let selected = (source as NSString).range(of: passage)
        doc.setSelectedRange(selected)
        try check(view.taskCard.selectedDocumentRange == selected && !palette.hasTask, "select middle paragraph")
        print("PASS selected the middle paragraph inside a fixed three-paragraph local sample")
        try press(voice ? view.excerptVoice : view.excerpt)
        try check(!palette.hasTask && view.taskCard.showsDocument(passage) && view.input.currentEditor()?.string == "" &&
                  view.matchesWritingStyle(nil) && view.excerpt.isHidden && view.save.isEnabled && !view.save.isHidden &&
                  view.versions.numberOfItems == 1 && view.draftMenu?.item(withTag: 2)?.state == .on,
                  "independent excerpt preview")
        print("PASS new unsaved draft contains only the exact selection with an empty instruction")
        if voice {
            view.layoutSubtreeIfNeeded()
            try check(view.progress.stringValue == "1:30" && view.showsAutomaticProgressHint &&
                      view.versionNotice.stringValue == L10n.t("codex.excerptNotice") &&
                      !palette.automaticProgressEnabled, "excerpt scope and float cue")
            print("PASS one button armed only the new draft with a visible scope and progress notice")
        } else {
            try press(view.spoken)
        }
        let start = ContinuousClock.now
        try fill("把原文写成一句简短会前提醒，保留组名和日期，" + L10n.t("codex.phrase"), submit: false)
        if voice {
            try check(view.progress.stringValue == "0:02" && palette.isVisible && !palette.hasTask, "early excerpt")
            try await Task.sleep(for: .milliseconds(1100))
            try check(view.progress.stringValue == "0:01" && palette.isVisible && !palette.hasTask, "preflight countdown")
        }
        try await wait("excerpt phrase", seconds: 4) { palette.hasTask }
        if voice {
            try check(start.duration(to: .now) >= .milliseconds(1950) && !palette.automaticProgressEnabled &&
                      view.versionNotice.stringValue == L10n.t("codex.sourceNotice"), "one-shot disclosure teardown")
            print("PASS countdown showed 2 and 1, then the app moved to the strip without a second action")
        } else {
            try press(view.compact)
        }
        try check(!palette.isVisible && palette.compactPanel?.isVisible == true && stopIndex >= 0, "excerpt progress")
        print("PASS one phrase submitted the excerpt for a live revision with compact progress and Stop")
        try await wait("excerpt result") { !palette.hasTask }
        try check(status.title.contains("✓") && stopIndex < 0, "excerpt receipt")
        try show()
        let result = doc.string
        try check(view.versions.numberOfItems == 2 && view.versions.indexOfSelectedItem == 1 &&
                  result.contains("青松") && result.contains("周五") && !result.contains("红枫") &&
                  !result.contains("白桦") && !result.contains(pending), "excerpt details")
        try await Task.detached(priority: .utility) { try Self.checkExport(result) }.value
        print("PASS the returned draft retains the selected team and date, excludes the two outer names, and exports exactly")
        func choose(_ number: Int) throws {
            guard let menu = view.draftMenu, let item = menu.item(withTag: number), item.isEnabled else {
                throw Failure("excerpt switch")
            }
            menu.performActionForItem(at: menu.index(of: item))
        }
        try choose(1)
        try check(view.taskCard.showsDocument(source) && view.versions.numberOfItems == 1 &&
                  view.input.currentEditor()?.string == pending, "original after excerpt")
        try choose(2)
        try check(view.taskCard.showsDocument(result) && view.versions.numberOfItems == 2 && !palette.hasTask,
                  "excerpt after return")
        print("PASS original preview and unsent task survived, the independent result is still available")
        guard voice else { return }
        guard result.last == "\n", let range = Range(selected, in: source) else {
            throw Failure("unexpected excerpt format")
        }
        let expected = source.replacingCharacters(in: range, with: result.dropLast())
        try check(!expected.utf8.elementsEqual(source.utf8), "unchanged revision")
        func review() async throws -> QuickExcerptReviewPanel {
            try press(view.compare)
            try await wait("merge comparison", seconds: 5) {
                (window.attachedSheet as? QuickExcerptReviewPanel)?.isKeyWindow == true
            }
            guard let sheet = window.attachedSheet as? QuickExcerptReviewPanel,
                  sheet.matchesPreview, sheet.before.string.utf8.elementsEqual(source.utf8),
                  sheet.after.string.utf8.elementsEqual(expected.utf8), !palette.hasTask else {
                throw Failure("unexpected merge bodies")
            }
            return sheet
        }
        let abandoned = try await review()
        abandoned.cancel.performClick(nil)
        try await wait("comparison cancelled", seconds: 5) {
            window.attachedSheet == nil && window.isKeyWindow && view.compare.isEnabled
        }
        try check(!abandoned.confirmed && view.taskCard.showsDocument(result) &&
                  view.draftMenu?.item(withTag: 2)?.state == .on, "cancellation lost the rewrite")
        print("PASS comparison showed both complete drafts, cancelling kept the passage revision")
        let approved = try await review()
        approved.apply.performClick(nil)
        try await wait("new parent version", seconds: 5) {
            window.attachedSheet == nil && window.isKeyWindow && view.styleButton.isEnabled
        }
        try check(approved.confirmed && !palette.hasTask && view.taskCard.showsDocument(expected) &&
                  view.input.currentEditor()?.string == pending && view.versions.indexOfSelectedItem == 1 &&
                  view.versions.numberOfItems == 2 && view.status.stringValue == L10n.t("codex.merged") &&
                  view.draftMenu?.item(withTag: 1)?.state == .on, "new parent version mismatch")
        try await Task.detached(priority: .utility) { try Self.checkExport(expected) }.value
        print("PASS current confirmation created one local version, exact export, outer paragraphs and pending request kept")
        view.versions.selectItem(at: 0)
        try check(view.versions.sendAction(view.versions.action, to: view.versions.target) &&
                  view.taskCard.showsDocument(source), "original unavailable after merge")
        try choose(2)
        try check(view.taskCard.showsDocument(result) && !palette.hasTask, "selection unavailable after merge")
        try press(view.compare)
        try check(window.attachedSheet == nil && view.status.stringValue == L10n.t("codex.mergeChanged") &&
                  !palette.hasTask, "repeat applied to new parent")
        print("PASS both originals remain selectable and a second merge into the changed parent was refused")
    }

    /// Self-contained live probe. Request the plan and just the first item.
    /// Only the fixed two-line example is included, with no external target.
    func runFullPhrase() async throws {
        try select(0)
        guard palette.isVisible, let window = view.window, window.isKeyWindow else { throw Failure("full phrase panel") }
        let source = "红枫组须在周五前提交原型。\n青松组须在周三前整理设计反馈。"
        let goal = "严格分成两项中文待办，第一项只写青松组周三的事项，第二项只写红枫组周五的事项。每项正文都保留该组名字和星期，只写一句"
        let suffix = L10n.t("codex.phrase")
        let sample = try QuickTextSource(text: source)
        try check(view.textIntake.receive?(.success(sample)) == true && view.taskCard.showsDocument(source) &&
                  !view.fullPhrase.isHidden && !palette.hasTask, "full phrase preview")
        let old = view.fullPhrase
        guard let action = old.action else { throw Failure("initial full phrase button") }
        try press(old)
        try check(view.showsAutomaticProgressHint && view.versionNotice.stringValue == L10n.t("codex.fullNotice") &&
                  view.progress.stringValue == "1:30", "initial full text notice")
        window.cancelOperation(nil)
        try check(view.progress.stringValue.isEmpty && !view.fullPhrase.isHidden && !palette.hasTask &&
                  view.versionNotice.stringValue == L10n.t("codex.sourceNotice"), "cancel full text")
        _ = old.sendAction(action, to: palette)
        try check(old !== view.fullPhrase && old.action == nil && !view.showsAutomaticProgressHint && !palette.hasTask,
                  "stale full text action")
        print("PASS two-line local preview, single revision notice, Escape, retained source and old action refused")
        view.itemize.state = .on
        try press(view.itemize)
        try press(view.fullPhrase)
        try check(view.showsAutomaticProgressHint && view.versionNotice.stringValue == L10n.t("codex.fullStepsNotice") &&
                  view.itemize.state == .on && view.taskCard.showsDocument(source) && !palette.automaticProgressEnabled,
                  "step disclosure")
        let started = ContinuousClock.now
        // Ending punctuation is part of the cue separator, not the goal.
        try fill(L10n.t("codex.itemize") + "，" + goal + "。，" + suffix, submit: false)
        try check(view.progress.stringValue == "0:02" && view.status.stringValue == L10n.t("codex.fullPending"),
                  "missing full-text warning")
        try await wait("automatic full text plan", seconds: 5) { palette.hasTask }
        try check(started.duration(to: .now) >= .milliseconds(1980), "full text submission too early")
        try check(view.submitted.text.string.utf8.elementsEqual(goal.utf8), "full text cue punctuation")
        try check(view.itemize.state == .off && view.itemize.isHidden, "full text step checkbox")
        guard let mini = palette.compactPanel, mini.isVisible, !mini.isKeyWindow, !palette.isVisible else {
            throw Failure("full text automatic progress")
        }
        try check(mini.strip.stop.isEnabled && stopIndex >= 0, "full text Stop")
        print("PASS one synthetic cue after explicit steps, clean goal, 2s delay, automatic floating progress with Stop")
        try await wait("full phrase plan") { status.title.contains("1/2") || !palette.hasTask }
        guard let pause = mini.strip.pause, activity?.title == QuickTaskActivity.running(1, 2).title,
              mini.strip.markers.progress?.markers == [.current, .remaining],
              palette.hasTask, stopIndex >= 0 else { throw Failure("expected two items") }
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        try tap(pause, in: mini)
        try check(activity?.title == QuickTaskActivity.pausing(1, 2).title && mini.strip.stop.isEnabled &&
                  NSWorkspace.shared.frontmostApplication?.processIdentifier == front, "pause during first item")
        print("PASS two planned tasks, requested pause while writing the first, no foreground change")
        try await wait("pause after first item") { activity?.title == QuickTaskActivity.paused(1, 2).title || !palette.hasTask }
        try await Task.sleep(for: .milliseconds(850))
        guard let text = view.taskCard.subviews.compactMap({ $0 as? NSScrollView }).first?.documentView as? NSTextView,
              palette.hasTask, stopIndex >= 0, view.progress.stringValue == "1/2", !palette.isVisible,
              text.string.contains("青松"), text.string.contains("周三"),
              mini.strip.stage.stringValue == L10n.t("codex.compactPaused"),
              mini.strip.markers.progress?.markers == [.past, .remaining],
              mini.strip.detail.stringValue.contains("1/2"), mini.strip.stop.isEnabled else {
            throw Failure("partial full-text draft")
        }
        let prefix = text.string
        print("PASS progress paused at 1/2 with the Wednesday team and Stop still available")
        let parked = try await checkCompactNote(mini)
        try tap(parked.strip.stop, in: parked)
        try await Task.sleep(for: .milliseconds(680))
        try check(!palette.hasTask && parked.strip.stop.isHidden && parked.onStop == nil &&
                  parked.onPause == nil && parked.onGuidance == nil && parked.strip.guidance == nil && stopIndex < 0, "partial task still has live controls")
        try check(parked.strip.stage.stringValue == L10n.t("codex.compactPartial") &&
                  parked.strip.detail.stringValue.contains("1/2") &&
                  parked.strip.markers.progress?.markers == [.past, .remaining] &&
                  activity?.title == QuickTaskActivity.partial(1, 2, stopped: true).title,
                  "retained 1/2 receipt")
        try tap(parked.strip.expand, in: parked)
        try check(view.taskCard.showsDocument(prefix) && view.versions.titleOfSelectedItem?.contains("1/2") == true &&
                  view.versions.numberOfItems == 2 && view.fullPhrase.isHidden && view.save.isEnabled, "stopped version")
        try await Task.detached(priority: .utility) { try Self.checkExport(prefix) }.value
        print("PASS floating Stop kept only the partial result as a separate version and exact temporary export")
        view.versions.selectItem(at: 0)
        try check(view.versions.sendAction(view.versions.action, to: view.versions.target) &&
                  view.taskCard.showsDocument(source) && !palette.automaticProgressEnabled && !palette.hasTask &&
                  !view.showsAutomaticProgressHint, "original document")
        print("PASS exact original remained selectable with no task, active phrase or changed preference")
    }

    private func checkCompactNote(_ mini: QuickProgressPanel) async throws -> QuickProgressPanel {
        guard let button = mini.strip.guidance, let action = button.action, let window = view.window,
              button.toolTip == L10n.t("codex.guidanceVoice"), mini.strip.pause == nil else {
            throw Failure("missing paused waveform")
        }
        try tap(button, in: mini)
        try await wait("guidance focus", seconds: 4) { view.guidance.currentEditor() != nil && window.isKeyWindow }
        guard let editor = view.guidance.currentEditor() as? NSTextView, editor.string.isEmpty,
              window.firstResponder === editor, mini.onGuidance == nil, button.target == nil,
              mini.strip.guidance == nil, !mini.isVisible, palette.isVisible, palette.compactPanel == nil,
              view.progress.stringValue == "1/2 · 1:30",
              view.status.stringValue == L10n.f("codex.guidanceArmed", L10n.t("codex.resumePhrase")),
              activity?.title == QuickTaskActivity.paused(1, 2).title, stopIndex >= 0 else {
            throw Failure("one-tap guidance")
        }
        print("PASS paused waveform opened a 90-second note at 1/2 with no resume or extra submission")
        let note = "只在本机核对日期"
        editor.insertText(note, replacementRange: NSRange(location: 0, length: 0))
        try press(view.guidanceVoice)
        try check(view.progress.stringValue == "1/2" && editor.string == note &&
                  view.status.stringValue == L10n.t("codex.paused"), "parked local guidance")
        try press(view.compact)
        try await wait("return to progress", seconds: 4) { palette.compactPanel?.occlusionState.contains(.visible) == true }
        _ = button.sendAction(action, to: mini)
        guard let current = palette.compactPanel, current !== mini, current.strip.guidance == nil,
              current.strip.pause == nil, current.strip.stop.isEnabled, !palette.isVisible,
              current.strip.markers.progress?.markers == [.past, .remaining],
              view.guidance.stringValue == note && view.progress.stringValue == "1/2" && stopIndex >= 0 else {
            throw Failure("stale guidance or unsent note")
        }
        print("PASS an unsent note stayed local, the old waveform detached and the new strip only offered Stop and expansion for the task")
        return current
    }

    /// Local previews of three fixed notes. Only the two explicitly
    /// checked texts enter the single Codex revision below.
    func runCollection() async throws {
        try select(0)
        guard let window = view.window, palette.isVisible, window.isKeyWindow else {
            throw Failure("missing collection window")
        }
        let first = "红枫组须在周五前提交原型。"
        let omitted = "白桦组的活动安排仅供本机查看。"
        let last = "青松组须在周三前整理设计反馈。"
        let note = "留在原稿的本机备忘"
        let combined = first + "\n\n---\n\n" + last
        func insert(_ text: String) throws {
            let snapshot = try QuickTextSource(text: text)
            try check(view.textIntake.receive?(.success(snapshot)) == true && view.taskCard.showsDocument(text) &&
                      !palette.hasTask, "local draft preview")
        }
        func choose(_ tag: Int) throws {
            guard view.documents.isEnabled, let menu = view.draftMenu,
                  let item = menu.item(withTag: tag), item.isEnabled else { throw Failure("no collection choice") }
            menu.performActionForItem(at: menu.index(of: item))
        }
        func prepare() async throws -> QuickCollectionPanel {
            try choose(-2)
            try await wait("collection opened", seconds: 4) {
                (window.attachedSheet as? QuickCollectionPanel)?.isKeyWindow == true
            }
            guard let sheet = window.attachedSheet as? QuickCollectionPanel,
                  sheet.choices.map(\.tag) == [1, 2, 3], sheet.choices.allSatisfy({ $0.state == .off }),
                  sheet.preview.string.isEmpty && !sheet.apply.isEnabled && !view.submit.isEnabled else {
                throw Failure("collection presented an unexpected selection")
            }
            for slot in [3, 1] {
                guard let row = sheet.choices.first(where: { $0.tag == slot }), row.isEnabled,
                      let body = sheet.contentView else { throw Failure("missing local choice") }
                let point = row.convert(NSPoint(x: row.bounds.midX, y: row.bounds.midY), to: body.superview)
                try check(body.hitTest(point) === row, "collection checkbox")
                row.performClick(nil)
                if slot == 3 { try check(!sheet.apply.isEnabled && sheet.preview.string == last, "single choice") }
            }
            try check(sheet.apply.isEnabled && sheet.matchesPreview &&
                      sheet.preview.string.utf8.elementsEqual(combined.utf8) && !palette.hasTask,
                      "local scope and order")
            return sheet
        }
        func closed() async throws {
            try await wait("collection closed", seconds: 4) {
                window.attachedSheet == nil && window.isKeyWindow && view.documents.isEnabled &&
                    view.input.currentEditor() != nil
            }
        }

        try insert(first)
        try fill(note, submit: false)
        try press(view.newTask)
        try insert(omitted)
        try press(view.newTask)
        try insert(last)
        print("PASS three fixed sources in separate drafts, unsent note kept with the first")
        let cancelled = try await prepare()
        cancelled.cancel.performClick(nil)
        try await closed()
        try check(!cancelled.confirmed && view.taskCard.showsDocument(last) &&
                  view.draftMenu?.item(withTag: 4) == nil && !palette.hasTask, "cancellation changed sources")
        print("PASS three initially unchecked rows, one preview only, two in number order, cancel stayed local")
        let accepted = try await prepare()
        accepted.apply.performClick(nil)
        try await closed()
        try check(accepted.confirmed && view.draftMenu?.item(withTag: 4)?.state == .on &&
                  view.taskCard.showsDocument(combined) && view.versions.numberOfItems == 1 &&
                  view.versionNotice.stringValue == L10n.t("codex.sourceNotice") &&
                  view.input.currentEditor()?.string == "" && view.matchesWritingStyle(nil) &&
                  !palette.hasTask && !view.save.isHidden && view.save.isEnabled, "collection preview after creation")
        print("PASS exact unsaved fourth draft contained only texts one and three, no task started")
        let goal = "将两份记录各写一条中文待办，按周内时间从早到晚排列。原样保留组名和星期，不添加事实。"
        try press(view.spoken)
        try fill(goal + "，" + L10n.t("codex.phrase"), submit: false)
        try await wait("submitted collection", seconds: 5) { palette.hasTask }
        try check(view.draftMenu == nil && !view.documents.isEnabled && palette.isVisible, "unlocked collection")
        try press(view.compact)
        try check(!palette.isVisible && palette.compactPanel?.isVisible == true && stopIndex >= 0,
                  "no visible collection progress")
        print("PASS one explicit synthetic phrase started a real revision with Stop in floating progress")
        try await wait("combined result") { !palette.hasTask }
        try check(status.title.contains("✓") && stopIndex < 0, "revision receipt")
        try show()
        guard let body = view.taskCard.subviews.compactMap({ $0 as? NSScrollView }).first?.documentView as? NSTextView,
              view.versions.numberOfItems == 2 && view.versions.indexOfSelectedItem == 1,
              body.string.contains("红枫") && body.string.contains("青松") &&
              !body.string.contains("白桦") && !body.string.contains(note),
              let earlier = body.string.range(of: "周三"), let later = body.string.range(of: "周五"),
              earlier.lowerBound < later.lowerBound else { throw Failure("incorrect combined revision") }
        let result = body.string
        try await Task.detached(priority: .utility) { try Self.checkExport(result) }.value
        print("PASS both chosen teams returned in date order, omitted name absent, exact temporary export")
        try choose(1)
        try check(view.taskCard.showsDocument(first) && view.input.currentEditor()?.string == note, "source one")
        try choose(2)
        try check(view.taskCard.showsDocument(omitted), "omitted draft")
        try choose(3)
        try check(view.taskCard.showsDocument(last), "source three")
        try choose(4)
        try check(view.taskCard.showsDocument(result) && view.versions.numberOfItems == 2 &&
                  !palette.hasTask && activity == nil, "collection not preserved")
        print("PASS three originals, pending input and fourth draft with both versions survived switching")
    }

    /// Two disposable text previews and one live revision of the second.
    /// The first draft and its unsent request must survive the round trip.
    func runDraftWorkspace() async throws {
        try select(0)
        func preview(_ text: String) throws {
            let snapshot = try QuickTextSource(text: text)
            try check(view.textIntake.receive?(.success(snapshot)) == true && view.taskCard.showsDocument(text),
                      "sample intake")
        }
        func choose(_ tag: Int) throws {
            guard view.documents.isEnabled, let menu = view.draftMenu,
                  let item = menu.item(withTag: tag), item.isEnabled else { throw Failure("no draft choice") }
            menu.performActionForItem(at: menu.index(of: item))
            try check(!palette.hasTask && view.draftMenu?.item(withTag: tag)?.state == .on, "draft choice")
        }
        let first = "橙色文件夹放在左边。"
        let note = "稍后再整理第一份"
        let second = "请周五来蓝鲸会议室开会。"
        try preview(first)
        try fill(note, submit: false)
        try press(view.newTask)
        try check(!palette.hasTask && view.input.currentEditor()?.string.isEmpty == true &&
                  view.versions.isHidden && !view.textIntake.isHidden && view.draftMenu?.item(withTag: 1) != nil,
                  "new task did not preserve original")
        print("PASS first source and pending instruction kept locally, new task is blank")
        try preview(second)
        try fill("把原文改写为一句礼貌的中文邀请，保留周五和蓝鲸会议室。", submit: true)
        try check(view.draftMenu == nil && !view.documents.isEnabled, "switch allowed while working")
        try press(view.compact)
        try check(!palette.isVisible && palette.compactPanel?.isVisible == true && stopIndex >= 0, "compact revision")
        try await wait("second document revision") { !palette.hasTask }
        try check(status.title.contains("✓") && stopIndex < 0, "revision receipt")
        try show()
        guard let text = view.taskCard.subviews.compactMap({ $0 as? NSScrollView }).first?.documentView as? NSTextView,
              view.versions.numberOfItems == 2 && view.versions.indexOfSelectedItem == 1,
              text.string.contains("周五") && text.string.contains("蓝鲸会议室") && !text.string.contains("橙色")
        else { throw Failure("second document result") }
        let revision = text.string
        print("PASS signed-in revision completed in compact mode, second draft has source and result")
        try choose(1)
        try check(view.taskCard.showsDocument(first) && view.input.currentEditor()?.string == note &&
                  view.versions.numberOfItems == 1 && view.versions.indexOfSelectedItem == 0 &&
                  !view.save.isHidden, "first draft and pending text")
        print("PASS original first draft and unsent instruction recovered without starting work")
        try choose(2)
        try check(view.taskCard.showsDocument(revision) && view.input.currentEditor()?.string == "" &&
                  view.versions.numberOfItems == 2 && view.versions.indexOfSelectedItem == 1 &&
                  !view.save.isHidden && activity == nil, "second history and result")
        print("PASS exact revision reselected, original still available, no automatic resubmission")
    }

    func run() async throws {
        try check(palette.isVisible && !palette.hasTask && view.mode.selectedSegment == 1 &&
                  view.windows.indexOfSelectedItem == 0 && view.input.currentEditor() != nil, "initial draft")
        try select(1)
        let goal = "请先清零，再帮我加三次"
        try fill(goal, submit: true)
        try await Task.sleep(for: .milliseconds(750))
        try press(view.close)
        try check(!palette.isVisible && stopIndex >= 0 && !status.title.isEmpty && palette.hasTask, "hidden planning")
        menu.performActionForItem(at: stopIndex)
        try check(!palette.hasTask && stopIndex < 0 && status.title.contains("■") &&
                  activity?.title == L10n.t("quick.stopped"), "menu stop")
        try await Task.sleep(for: .seconds(2))
        try show()
        try check(view.status.stringValue == L10n.t("quick.stopped") && view.count.stringValue == "0" &&
                  status.title.isEmpty && activity == nil, "late reply")
        print("PASS planning hidden, menu progress, stop, no counter change")

        try fill(goal, submit: true)
        try await wait("live plan") { view.count.stringValue == "1" || !palette.hasTask }
        try check(palette.hasTask && !view.stop.isHidden && view.count.stringValue == "1", "partial progress")
        try press(view.stop)
        try await Task.sleep(for: .seconds(2))
        try check(!palette.hasTask && view.count.stringValue == "1" &&
                  view.progress.stringValue == "2/4" && view.taskCard.preferredHeight > 0 &&
                  view.status.stringValue == L10n.t("quick.stopped"), "later steps after stop")
        print("PASS panel stop after first increment, no later steps")

        try select(1)
        try press(view.spoken)
        try fill(goal + "，" + L10n.t("codex.phrase"), submit: false)
        view.window?.cancelOperation(nil)
        try await Task.sleep(for: .milliseconds(950))
        try check(!palette.hasTask && view.count.stringValue == "1" && palette.isVisible, "disarmed suffix")
        try select(1)
        try press(view.spoken)
        try fill(goal, submit: false)
        try await Task.sleep(for: .milliseconds(950))
        try check(!palette.hasTask, "pause without submit phrase")
        try fill(goal + "，" + L10n.t("codex.phrase") + "。", submit: false)
        try await wait("phrase submit", seconds: 4) { palette.hasTask }
        try check(view.input.stringValue == goal, "phrase removed")
        try press(view.close)
        try await wait("background practice") { !palette.hasTask }
        try check(!palette.isVisible && view.count.stringValue == "3" &&
                  view.status.stringValue == L10n.f("codex.finished", 4), "automatic four-step practice")
        try check(status.title.contains("✓") && activity?.title == L10n.f("codex.finished", 4) &&
                  stopIndex < 0, "hidden practice receipt")
        let entry = menu.items.firstIndex { $0.identifier?.rawValue == "quick.activity" }
        guard let entry else { throw Failure("missing activity item") }
        menu.performActionForItem(at: entry)
        try check(palette.isVisible && activity == nil && status.title.isEmpty, "open and clear receipt")
        print("PASS simulated Dictation text, phrase submit once, four steps hidden, count 3")

        try select(0)
        try fill("请写一份简短的产品周会议程，包含进展、风险和三项会后任务，150字以内。", submit: true)
        try await wait("draft outline") { view.taskCard.preferredHeight > 0 || !palette.hasTask }
        try check(palette.hasTask && view.status.stringValue == L10n.t("codex.writing") &&
                  view.progress.stringValue.hasPrefix("2/2"), "outline stage")
        try press(view.close)
        try await wait("background writing") { !palette.hasTask }
        try check(status.title.contains("✓") && activity?.title == L10n.t("codex.ready") &&
                  stopIndex < 0, "hidden draft receipt")
        try show()
        guard let textView = view.taskCard.subviews.compactMap({ $0 as? NSScrollView }).first?.documentView as? NSTextView else {
            throw Failure("draft text missing")
        }
        let text = textView.string
        try check(!view.save.isHidden && view.save.isEnabled && !textView.isEditable &&
                  textView.isSelectable && text.count > 20 && view.status.stringValue == L10n.t("codex.ready"), "draft")
        view.window?.cancelOperation(nil)
        try check(!palette.isVisible, "idle Escape collapses")
        try show()
        try check(textView.string.utf8.elementsEqual(text.utf8), "preserved draft")
        try await Task.detached(priority: .utility) { try Self.checkExport(text) }.value
        print("PASS live outline and document, hide and Escape preserve text, exact UTF-8 new file, duplicate refused")

        try check(view.versions.numberOfItems == 1 && view.input.isEditable &&
                  view.input.stringValue.isEmpty && !view.versionNotice.isHidden, "follow-up input")
        try press(view.spoken)
        try fill("把原稿改成三条简明的会后行动清单，不要标题，保留原有事实。" + L10n.t("codex.phrase"), submit: false)
        try await wait("spoken revision", seconds: 4) { palette.hasTask }
        try check(textView.string.utf8.elementsEqual(text.utf8) && view.save.isHidden && !view.versions.isEnabled,
                  "original changed before revision")
        try press(view.close)
        try check(stopIndex >= 0 && activity?.title == L10n.t("codex.revising"), "revision menu state")
        try await wait("background revision") { !palette.hasTask }
        try check(status.title.contains("✓") && activity?.title == L10n.t("codex.ready") && stopIndex < 0,
                  "revision completion")
        try show()
        let revised = textView.string
        try check(revised.count > 8 && !revised.utf8.elementsEqual(text.utf8) &&
                  view.versions.numberOfItems == 2 && view.versions.isEnabled && view.versions.indexOfSelectedItem == 1,
                  "new version missing")
        for (index, expected) in [text, revised].enumerated() {
            view.versions.selectItem(at: index)
            try check(view.versions.sendAction(view.versions.action, to: view.versions.target) &&
                      textView.string.utf8.elementsEqual(expected.utf8) && !palette.hasTask, "version readback")
        }
        try await Task.detached(priority: .utility) { try Self.checkExport(revised) }.value
        print("PASS live background revision, simulated phrase, two exact versions and UTF-8 export")
    }

    /// --selftest-codex-items is a separate opt-in live check. Only a
    /// fictional writing goal enters the model. No tool actions or user files.
    func runItems() async throws {
        try await runItems(pausing: false)
    }

    /// The opt-in pause check supplies the second marker only after the
    /// first result is fully visible. Its goal is otherwise identical.
    func runItems(pausing: Bool) async throws {
        try await runItems(pausing: pausing, spokenSteps: false)
    }

    /// Only the explicit --selftest-codex-spoken-steps preview check.
    /// Use the same fixed writing task and receipts as the checkbox path.
    func runSpokenSteps() async throws {
        try await runItems(pausing: false, spokenSteps: true)
    }

    /// A private field editor plus the real signed-in CLI. No user material.
    func runCompactPause() async throws {
        try await runItems(pausing: true, spokenSteps: true, compactPause: true)
    }

    func runSpokenGuidance() async throws {
        try await runItems(pausing: true, spokenSteps: true, compactPause: true, spokenGuidance: true)
    }

    private func runItems(pausing: Bool, spokenSteps: Bool, compactPause: Bool = false,
                          spokenGuidance: Bool = false) async throws {
        try select(0)
        try check(!view.itemize.isHidden && view.itemize.state == .off, "itemized default")
        let suffix = L10n.t("codex.phrase")
        let marker = L10n.t("codex.itemize")
        let settings = try taskSettings()
        let preference = settings.items.first(where: { $0.identifier?.rawValue == "quick.phraseOnSummon" })
        let floating = settings.items.first { $0.identifier?.rawValue == "quick.compactOnPhrase" }
        defer {
            if compactPause, let floating, floating.state == .on {
                settings.performActionForItem(at: settings.index(of: floating))
            }
            if spokenSteps, let preference, preference.state == .on {
                settings.performActionForItem(at: settings.index(of: preference))
            }
        }
        if compactPause {
            guard let floating, floating.state == .off else { throw Failure("compact default") }
            settings.performActionForItem(at: settings.index(of: floating))
            try check(floating.state == .on && palette.automaticProgressEnabled, "floating progress opt-in")
        }
        if spokenSteps {
            guard let preference, preference.state == .off, view.input.stringValue.isEmpty else {
                throw Failure("empty draft and opt-in")
            }
            settings.performActionForItem(at: settings.index(of: preference))
            try press(view.close)
            try show()
            try check(preference.state == .on && view.status.stringValue == L10n.f("codex.armed", suffix) &&
                      view.displayedPlaceholder == QuickActionView.spokenStepExample &&
                      view.itemize.state == .off && !palette.hasTask, "step phrase example")
        } else {
            view.itemize.state = .on
            try press(view.itemize)
            try check(view.status.stringValue == L10n.t("codex.itemizeHint"), "request notice")
            try press(view.spoken)
        }
        let goal = "为周五项目评审写恰好两项独立材料，按顺序分别生成。第一项是一句邀请，正文中保留代号“青松”。第二项是两条会后检查事项" +
            (pausing ? "" : "，正文中保留代号“海棠”")
        let started = ContinuousClock.now
        try fill((spokenSteps ? marker + "，" : "") + goal + "，" + suffix, submit: false)
        if spokenSteps {
            try check(view.status.stringValue == L10n.t("codex.stepPending") && view.itemize.state == .off &&
                      view.progress.stringValue == "0:02", "step budget notice")
            try await Task.sleep(for: .milliseconds(1050))
            try check(!palette.hasTask && view.status.stringValue == L10n.t("codex.stepPending") &&
                      view.progress.stringValue == "0:01", "early submit or missing countdown")
        }
        try await wait("explicit itemized submit", seconds: 5) { palette.hasTask }
        if spokenSteps {
            try check(started.duration(to: .now) >= .milliseconds(1980) && view.submitted.text.string == goal,
                      "step marker not consumed")
            print("PASS one armed phrase with no checkbox or Return, cost notice, two-second delay and clean goal")
        }
        try check(view.itemize.state == .off && view.itemize.isHidden && view.input.stringValue == goal,
                  "one-shot item selection")
        if compactPause {
            guard let mini = palette.compactPanel, mini.strip.pause != nil, !mini.isKeyWindow,
                  mini.isVisible, mini.strip.stop.isEnabled else { throw Failure("compact planning offer") }
            try await wait("floating planning", seconds: 4) { mini.occlusionState.contains(.visible) }
            print("PASS automatic floating planner offered pause and Stop without a compact click")
        } else {
            try press(view.close)
        }
        try check(!palette.isVisible && stopIndex >= 0 && activity?.title == L10n.t("codex.planning"),
                  "hidden planning")
        try await wait("itemized plan") { status.title.contains("1/2") || !palette.hasTask }
        try check(palette.hasTask && activity?.title == QuickTaskActivity.running(1, 2).title &&
                  view.taskCard.preferredHeight > 0 && stopIndex >= 0, "two planned items")
        print("PASS hidden planning from a single synthetic phrase and first item in progress")
        var beforeAdjustment: String?
        if pausing {
            guard let pause = menu.items.firstIndex(where: { $0.identifier?.rawValue == "quick.pause" }) else {
                throw Failure("hidden menu pause")
            }
            if compactPause {
                guard let mini = palette.compactPanel, let button = mini.strip.pause else {
                    throw Failure("floating first item")
                }
                let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
                try tap(button, in: mini)
                try check(mini.strip.pause == nil && mini.strip.stop.isEnabled &&
                          mini.strip.stage.stringValue == L10n.t("codex.compactPausing") &&
                          NSWorkspace.shared.frontmostApplication?.processIdentifier == front,
                          "pause offer dismissal or activation")
            } else {
                menu.performActionForItem(at: pause)
            }
            try check(activity?.title == QuickTaskActivity.pausing(1, 2).title && !palette.isVisible &&
                      stopIndex >= 0 && palette.writingPauseID == nil, "waiting for the first item")
            try await wait("paused at 1/2") { activity?.title == QuickTaskActivity.paused(1, 2).title || !palette.hasTask }
            try await Task.sleep(for: .milliseconds(1200))
            guard let draft = view.taskCard.subviews.compactMap({ $0 as? NSScrollView }).first?.documentView as? NSTextView,
                  !palette.isVisible, palette.hasTask, stopIndex >= 0, view.progress.stringValue == "1/2",
                  activity?.title == QuickTaskActivity.paused(1, 2).title, draft.string.contains("青松"),
                  !draft.string.contains("海棠"), !view.resumeWriting.isHidden,
                  let summary = menu.items.firstIndex(where: { $0.identifier?.rawValue == "quick.activity" })
            else { throw Failure("paused prefix") }
            beforeAdjustment = draft.string
            var floatingFrame: NSRect?
            if compactPause {
                guard let mini = palette.compactPanel else { throw Failure("lost floating pause") }
                mini.strip.layoutSubtreeIfNeeded()
                try check(mini.strip.stage.stringValue == L10n.t("codex.compactPaused") &&
                          mini.strip.detail.stringValue.contains("1/2") && mini.strip.stop.isEnabled &&
                          mini.strip.pause == nil, "floating paused progress")
                if spokenGuidance {
                    guard let screen = mini.screen else { throw Failure("missing progress screen") }
                    mini.setFrameOrigin(.init(x: screen.visibleFrame.minX + 24, y: screen.visibleFrame.maxY - 102))
                    floatingFrame = mini.frame
                }
                try tap(mini.strip.expand, in: mini)
                try check(palette.isVisible && palette.compactPanel == nil && mini.onPause == nil,
                          "pause expansion")
                print("PASS floating pause kept 1/2 for 1.2 seconds with Stop available, then expanded for guidance")
            } else {
                print("PASS background menu pause at 1/2 with an intact first item and a live stop action")
                menu.performActionForItem(at: summary)
            }
            try await wait("reopen with guidance editor", seconds: 5) { view.guidance.currentEditor() != nil }
            guard let editor = view.guidance.currentEditor() as? NSTextView, editor.string.isEmpty,
                  view.window?.firstResponder === editor, view.input.stringValue == goal
            else { throw Failure("guidance selection") }
            let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
            let note = "第二项的正文中必须写出代号“海棠”"
            if spokenGuidance {
                guard let window = view.window, window.isKeyWindow,
                      let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                          context: nil, characters: "d", charactersIgnoringModifiers: "d", isARepeat: false, keyCode: 2),
                      window.performKeyEquivalent(with: event), view.progress.stringValue == "1/2 · 1:30",
                      view.status.stringValue == L10n.f("codex.guidanceArmed", L10n.t("codex.resumePhrase"))
                else { throw Failure("guidance shortcut") }
                let start = ContinuousClock.now
                editor.insertText(note + "，" + L10n.t("codex.resumePhrase") + "。",
                                  replacementRange: NSRange(location: 0, length: 0))
                try check(view.progress.stringValue == "1/2 · 0:02" && view.status.stringValue == L10n.t("codex.guidanceReturn"),
                          "pending guidance countdown")
                try await Task.sleep(for: .milliseconds(1120))
                try check(view.progress.stringValue == "1/2 · 0:01" && !view.guidance.isHidden &&
                          activity?.title == QuickTaskActivity.paused(1, 2).title && stopIndex >= 0,
                          "early resume or missing Stop")
                try await wait("spoken guidance", seconds: 4) { view.guidance.isHidden }
                try check(start.duration(to: .now) >= .milliseconds(1980) && view.input.stringValue == goal,
                          "original goal or countdown changed")
                print("PASS panel Command-D and a synthetic note resumed after two seconds without Return or a Resume click")
            } else {
                editor.insertText(note + "。", replacementRange: NSRange(location: 0, length: 0))
                try press(view.resumeWriting)
            }
            try check(view.guidance.isHidden && view.guidance.stringValue.isEmpty && palette.writingPauseID == nil,
                      "resume on last item")
            if compactPause {
                if spokenGuidance {
                    try await wait("automatic progress return", seconds: 5) { palette.compactPanel != nil || !palette.hasTask }
                    guard let restored = palette.compactPanel, restored.isVisible, restored.frame == floatingFrame,
                          NSWorkspace.shared.frontmostApplication?.processIdentifier == front
                    else { throw Failure("moved strip or foreground changed") }
                    print("PASS one note returned to the moved progress strip without a compact click or foreground change")
                } else {
                    try press(view.compact)
                }
                guard let mini = palette.compactPanel, mini.strip.pause == nil, mini.strip.stop.isEnabled,
                      !mini.isKeyWindow, !palette.isVisible else { throw Failure("last item compact actions") }
                print("PASS last item left Stop available without another pause")
            } else {
                try press(view.close)
            }
        }
        try await wait("second item") { status.title.contains("2/2") || !palette.hasTask }
        guard let document = view.taskCard.subviews.compactMap({ $0 as? NSScrollView }).first?.documentView as? NSTextView,
              palette.hasTask, activity?.title == QuickTaskActivity.running(2, 2).title,
              document.enclosingScrollView?.isHidden == false,
              document.string.contains("青松"), !view.stop.isHidden else { throw Failure("first written item") }
        let prefix = document.string
        if let beforeAdjustment {
            try check(prefix.utf8.elementsEqual(beforeAdjustment.utf8) && !palette.isVisible && stopIndex >= 0,
                      "unmodified prefix on resume")
        }
        print("PASS first completed item visible in the task card, second item in progress and stop available")
        try await wait("all items") { !palette.hasTask }
        try check(status.title.contains("✓") && stopIndex < 0 && activity?.title == L10n.t("codex.ready"),
                  "itemized completion")
        if compactPause {
            guard let mini = palette.compactPanel, mini.strip.stop.isHidden, mini.strip.pause == nil,
                  mini.onPause == nil, mini.onStop == nil else { throw Failure("final receipt") }
            try tap(mini.strip.expand, in: mini)
        } else {
            try show()
        }
        let text = document.string
        try check(text.utf8.starts(with: prefix.utf8) && text.dropFirst(prefix.count).contains("海棠") &&
                  view.versions.numberOfItems == 1 && view.versions.titleOfSelectedItem == L10n.f("codex.version", 1) &&
                  !view.save.isHidden && view.itemize.state == .off && !view.itemize.isHidden, "itemized document")
        try await Task.detached(priority: .utility) { try Self.checkExport(text) }.value
        print("PASS ordered item bodies preserved, one finished version and exact no-overwrite export")
        if pausing { print("PASS new marker appears only in the second item after explicit resume") }
    }

    /// Route a synthetic, private paste through the AppKit source sheet.
    /// --selftest-entry stops before the request. No general clipboard access.
    func runEntry(submit: Bool) async throws {
        let sample = "评审准备\n\n林舟 2027-03-12 前整理反馈。\n陈云 2027-03-14 前核对进度。"
        guard let window = view.window, view.windows.indexOfSelectedItem == 0, view.input.stringValue.isEmpty
        else { throw Failure("initial text panel") }
        try press(view.textIntake)
        try await wait("entry sheet", seconds: 4) { window.attachedSheet?.isKeyWindow == true }
        guard let sheet = window.attachedSheet as? QuickTextEntry,
              sheet.firstResponder === sheet.editor, !view.input.isEditable, !view.spoken.isEnabled,
              view.stop.isHidden, !palette.hasTask, stopIndex < 0 else { throw Failure("entry editor") }
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        try check(board.setString(sample, forType: .string) &&
                  sheet.editor.readSelection(from: board, type: .string) &&
                  sheet.editor.string.utf8.elementsEqual(sample.utf8) && sheet.preview.isEnabled,
                  "synthetic private paste")
        try check(sheet.preview.sendAction(sheet.preview.action, to: sheet.preview.target), "preview action")
        try await wait("preview only", seconds: 5) { window.attachedSheet == nil && !view.versions.isHidden }
        guard let document = view.taskCard.subviews.compactMap({ $0 as? NSScrollView }).first?.documentView as? NSTextView,
              document.string.utf8.elementsEqual(sample.utf8), view.versions.numberOfItems == 1,
              view.versions.indexOfSelectedItem == 0, !view.save.isHidden, view.textIntake.isHidden,
              view.versionNotice.stringValue == L10n.t("codex.sourceNotice"), !palette.hasTask, stopIndex < 0
        else { throw Failure("source was not previewed") }
        print("PASS local text entry, private paste, exact preview and no active task")
        guard submit else { return }
        try press(view.spoken)
        try fill("请只输出两行，每行保留一个原文中的人名和对应的 YYYY-MM-DD 日期，保留原有顺序。不要标题。" +
                 L10n.t("codex.phrase"), submit: false)
        try await wait("explicit text submit", seconds: 4) { palette.hasTask }
        try press(view.close)
        try check(!palette.isVisible && activity?.title == L10n.t("codex.processingText") && stopIndex >= 0,
                  "hidden text activity")
        try await wait("background text result") { !palette.hasTask }
        try check(status.title.contains("✓") && activity?.title == L10n.t("codex.ready") && stopIndex < 0,
                  "text receipt")
        try show()
        let summary = document.string
        let lines = summary.split(whereSeparator: \.isNewline)
        try check(lines.count == 2 && lines[0].contains("林舟") && lines[0].contains("2027-03-12") &&
                  lines[1].contains("陈云") && lines[1].contains("2027-03-14") &&
                  view.versions.numberOfItems == 2 && view.versions.indexOfSelectedItem == 1, "names and dates")
        view.versions.selectItem(at: 0)
        try check(view.versions.sendAction(view.versions.action, to: view.versions.target) &&
                  document.string.utf8.elementsEqual(sample.utf8) && !view.save.isHidden, "entered version missing")
        try await Task.detached(priority: .utility) {
            try Self.checkExport(summary)
            try Self.checkExport(sample)
        }.value
        print("PASS live entered source, one background summary, both name and date pairs, original and new exports")
    }

    /// An explicit, independent one-turn check. No input path is accepted.
    /// Use the same post-selection method as the native picker. Do not open
    /// a user file or send any file chosen by someone during this check.
    func runSource() async throws {
        let sample = "# 测试周会\n\n林舟周三前整理反馈。陈云周五前核对进度。\n"
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let url = directory.appendingPathComponent("fixture.md")
        try await Task.detached(priority: .utility) {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                                    attributes: [.posixPermissions: 0o700])
            try Data(sample.utf8).write(to: url, options: .withoutOverwriting)
        }.value
        defer {
            // Only this process's synthetic file, never the selection of a user.
            do {
                try FileManager.default.removeItem(at: url)
                try FileManager.default.removeItem(at: directory)
            } catch { NSLog("XYZLCU source test cleanup was incomplete.") }
        }
        try check(palette.isVisible && !palette.hasTask && view.mode.selectedSegment == 1 &&
                  view.windows.indexOfSelectedItem == 0 && !view.attach.isHidden && view.attach.isEnabled &&
                  view.input.stringValue.isEmpty, "initial source state")
        palette.openSourceFile(url)
        try await wait("local preview", seconds: 8) { !palette.hasTask }
        guard let document = view.taskCard.subviews.compactMap({ $0 as? NSScrollView }).first?.documentView as? NSTextView,
              document.string.utf8.elementsEqual(sample.utf8), view.versions.numberOfItems == 1,
              view.versions.indexOfSelectedItem == 0, view.save.isHidden, view.attach.isHidden,
              !view.versionNotice.isHidden, view.versionNotice.stringValue == L10n.t("codex.sourceNotice")
        else { throw Failure("source preview did not match") }
        print("PASS local preview matched the disposable Markdown document before submission")
        try press(view.spoken)
        try fill("只列出两个人名和各自截止日，保留人名原字，不要标题。" + L10n.t("codex.phrase"), submit: false)
        try await wait("explicit spoken submit", seconds: 4) { palette.hasTask }
        try press(view.close)
        try check(activity?.title == L10n.t("codex.processingText") && stopIndex >= 0,
                  "hidden source activity")
        try await wait("background summary") { !palette.hasTask }
        try check(status.title.contains("✓") && activity?.title == L10n.t("codex.ready") && stopIndex < 0,
                  "source receipt")
        try show()
        let summary = document.string
        try check(summary.contains("林舟") && summary.contains("陈云") && !summary.contains("测试周会") &&
                  view.versions.numberOfItems == 2 && !view.save.isHidden && view.save.isEnabled, "source summary")
        view.versions.selectItem(at: 0)
        try check(view.versions.sendAction(view.versions.action, to: view.versions.target) &&
                  document.string.utf8.elementsEqual(sample.utf8) && view.save.isHidden && !palette.hasTask,
                  "source version was replaced")
        try await Task.detached(priority: .utility) {
            guard try Data(contentsOf: url) == Data(sample.utf8) else { throw Failure("source file changed") }
            try Self.checkExport(summary)
        }.value
        print("PASS live one-turn summary, hidden progress, original version and file unchanged, exact new export")
    }

    /// Only an internally rendered fixture can be sent by the explicit
    /// --selftest-codex-image check. No path or text argument is accepted.
    func runImage(submit: Bool) async throws {
        let fs = FileManager.default
        let directory = fs.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let url = directory.appendingPathComponent("exercise.png")
        let original = try await Task.detached(priority: .utility) {
            let image = try QuickImageSample.data()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                                    attributes: [.posixPermissions: 0o700])
            try image.write(to: url, options: .withoutOverwriting)
            return image
        }.value
        defer {
            do { try fs.removeItem(at: url); try fs.removeItem(at: directory) }
            catch { NSLog("XYZLCU image sample cleanup was incomplete.") }
        }
        try select(0)
        try check(!view.attach.isHidden && view.attach.isEnabled && view.input.stringValue.isEmpty &&
                  !palette.hasTask && view.versions.isHidden, "empty image preview")
        palette.openSourceFile(url)
        try check(palette.hasTask && activity?.title == L10n.t("codex.imageReading") && stopIndex >= 0 &&
                  !view.stop.isHidden && !view.input.isEditable, "local recognition activity")
        try press(view.close)
        try await wait("background recognition", seconds: 65) { !palette.hasTask }
        try check(!palette.isVisible && status.title.contains("✓") && activity?.title == L10n.t("codex.sourceReady") &&
                  view.window?.attachedSheet == nil && stopIndex < 0 && view.versions.isHidden, "hidden local result")
        print("PASS local PNG recognition had Stop, hid without opening a sheet and left a private receipt")
        try show()
        try await wait("review editor", seconds: 5) { (view.window?.attachedSheet as? QuickTextEntry)?.isKeyWindow == true }
        guard let sheet = view.window?.attachedSheet as? QuickTextEntry, sheet.reviewingImage,
              sheet.editor.string == QuickImageSample.lines.joined(separator: "\n"), sheet.accepted == nil else {
            throw Failure("expected bilingual text was not recognized")
        }
        print("PASS three generated lines matched in the editable bilingual review before any submission")
        let revised = "MANGO PROJECT\n周三评审\nPrepare the checklist"
        let range = (sheet.editor.string as NSString).range(of: "周五")
        try check(range.location != NSNotFound && range.length == 2, "source range")
        sheet.editor.insertText("周三", replacementRange: range)
        try check(sheet.editor.string == revised && sheet.preview.isEnabled, "corrected date")
        sheet.preview.performClick(nil)
        try await wait("reviewed original", seconds: 5) {
            view.window?.attachedSheet == nil && view.versions.numberOfItems == 1 && !view.versions.isHidden
        }
        try check(!palette.hasTask && !view.save.isHidden && view.taskCard.showsDocument(revised) &&
                  view.input.stringValue.isEmpty && view.versionNotice.stringValue == L10n.t("codex.sourceNotice") &&
                  !view.itemize.isHidden && view.itemize.state == .off, "unsaved reviewed text")
        try await Task.detached(priority: .utility) {
            guard try Data(contentsOf: url) == original else { throw Failure("changed fixture") }
            try Self.checkExport(revised)
        }.value
        print("PASS corrected Friday to Wednesday, exact UTF-8 preview and export, original PNG unchanged")
        guard submit else { return }

        try press(view.spoken)
        try check(view.taskCard.showsDocument(revised) && view.versions.indexOfSelectedItem == 0 &&
                  view.versions.numberOfItems == 1 && view.itemize.state == .off, "explicit reviewed version")
        let goal = "用一句中文写出项目大写代号、评审日期和准备事项。保留原文中的大写代号与星期写法。"
        try fill(goal + L10n.t("codex.phrase"), submit: false)
        try await wait("single edited source request", seconds: 5) { palette.hasTask }
        try press(view.compact)
        guard let mini = palette.compactPanel, mini.isVisible, !palette.isVisible, mini.strip.stop.isEnabled,
              stopIndex >= 0 && activity?.title == L10n.t("codex.processingText") else {
            throw Failure("compact processing status")
        }
        print("PASS the explicit synthetic phrase submitted the reviewed text, floating progress and menu both showed Stop")
        try await wait("received one summary") { !palette.hasTask }
        try check(mini.strip.stop.isHidden && !palette.isVisible && status.title.contains("✓") &&
                  activity?.title == L10n.t("codex.ready") && stopIndex < 0, "completed summary receipt")
        try tap(mini.strip.expand, in: mini)
        guard let document = view.taskCard.subviews.compactMap({ $0 as? NSScrollView }).first?.documentView as? NSTextView
        else { throw Failure("source result view") }
        let summary = document.string
        try check(summary.contains("MANGO") && summary.contains("周三") && !summary.contains("周五") &&
                  summary != revised && view.versions.numberOfItems == 2 && view.versions.indexOfSelectedItem == 1 &&
                  !view.save.isHidden && view.save.isEnabled, "summary did not reflect the reviewed version")
        view.versions.selectItem(at: 0)
        try check(view.versions.sendAction(view.versions.action, to: view.versions.target) &&
                  document.string == revised && !view.save.isHidden && !palette.hasTask, "corrected source changed")
        try await Task.detached(priority: .utility) {
            guard try Data(contentsOf: url) == original else { throw Failure("updated PNG") }
            try Self.checkExport(summary)
        }.value
        print("PASS signed-in summary used the reviewed project and Wednesday, both versions and original file survived")
    }

    nonisolated private static func checkExport(_ text: String) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        let url = directory.appendingPathComponent("preview.txt")
        try QuickActionController.writeDraftFile(text, to: url)
        do {
            try QuickActionController.writeDraftFile("must not replace", to: url)
            throw Failure("duplicate export allowed")
        } catch let error as CocoaError where error.code == .fileWriteFileExists {}
        guard try Data(contentsOf: url) == Data(text.utf8) else { throw Failure("export readback") }
        try FileManager.default.removeItem(at: url)
        try FileManager.default.removeItem(at: directory)
    }
}
