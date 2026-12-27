import AppKit

/// Only the sheet and its own field editor receive events. All rows are
/// fictional, with no lookup of another process, AX controls or screenshots.
extension QuickActionFlowFixture {
    static func runWindowSearch() async throws {
        typealias Choice = QuickActionPolicy.WindowChoice
        func row(_ n: UInt32, _ app: String, _ title: String?) throws -> Choice {
            guard let window = QuickActionPolicy.Window(pid: 700, id: n),
                  let choice = Choice(window: window, owner: app, title: title)
            else { throw Failure(reason: "invalid fixture choice") }
            return choice
        }
        var rows = try [row(30, "工作台", "周会"), row(80, "工作台", "周会"),
                        row(400, "Notes", "Résumé #30"), row(.max, "孤立应用", nil)]
        for i in 1...8 { rows.append(try row(UInt32(900 + i), "Editor", "Test \(i)")) }
        let list = Choice.List(rows)
        let panel = try make(0)
        defer { panel.hide() }
        guard let window = panel.view.window else { throw Failure(reason: "window missing") }
        window.center()
        window.makeKeyAndOrderFront(nil)
        try await wait("key window") { window.isKeyWindow }
        var offers = [QuickActionPolicy.Window]()
        var responses = [NSApplication.ModalResponse]()
        func attach() async throws -> QuickWindowSearch {
            let sheet = QuickWindowSearch(width: 430)
            window.beginSheet(sheet) { responses.append($0) }
            try await wait("search editor") { sheet.isKeyWindow && sheet.field.currentEditor() != nil }
            return sheet
        }
        let sheet = try await attach()
        func populate(_ input: Choice.List) {
            sheet.onChoose = { offers.append($0) }
            sheet.display(input)
        }
        func type(_ value: String) throws {
            guard sheet.makeFirstResponder(sheet.field), let editor = sheet.field.currentEditor() as? NSTextView
            else { throw Failure(reason: "search lost editor") }
            editor.insertText(value, replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
            try check(editor.string == value, "search field mutated input")
        }
        func key(_ ch: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = [], repeatKey: Bool = false) throws {
            guard let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                  timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: sheet.windowNumber, context: nil,
                  characters: ch, charactersIgnoringModifiers: ch, isARepeat: repeatKey, keyCode: code)
            else { throw Failure(reason: "key creation") }
            if !sheet.performKeyEquivalent(with: e) { sheet.sendEvent(e) }
        }
        func enabled(_ n: UInt32) -> Bool {
            sheet.use.isEnabled && sheet.use.toolTip?.hasSuffix("  #\(n)") == true
        }
        func expect(_ n: Int, total: Int = 12) async throws {
            try await wait("\(n)/\(total) visible results") {
                sheet.table.numberOfRows == n && sheet.count.stringValue == "\(n) / \(total)"
            }
        }
        try check(!sheet.use.isEnabled && !sheet.reload.isEnabled && sheet.field.recentsAutosaveName == nil &&
                  sheet.field.maximumRecents == 0 && !sheet.isRestorable, "history or startup controls")
        populate(list)
        try await expect(12)
        try check(!sheet.use.isEnabled && sheet.table.selectedRow < 0, "implicit selection without query")
        try key("\u{f700}", 126, [.function, .numericPad])
        try await wait("last row visible") {
            enabled(908) && sheet.table.visibleRect.intersects(sheet.table.rect(ofRow: 11))
        }
        try key("\u{f700}", 126, [.function, .numericPad])
        try check(enabled(907) && offers.isEmpty, "arrow changed target without Return")
        passed("empty search left the list unselected, Up scrolled to the last visible number")

        try type("周会")
        try await expect(2)
        try key("\r", 36)
        try check(!sheet.use.isEnabled && offers.isEmpty, "duplicate selected on Return")
        try key("\u{f701}", 125, [.function, .numericPad])
        try check(enabled(30), "first duplicate not selectable")
        try key("\u{f701}", 125, [.function, .numericPad])
        try check(enabled(80), "second duplicate not selectable")
        try key("\r", 36, repeatKey: true)
        try check(offers.isEmpty, "key repeat accepted")
        passed("same title needed a selection, arrow navigation and repeated Return stayed local")

        try type("Notes")
        try check(!sheet.use.isEnabled && sheet.table.numberOfRows == 0, "old result kept during filtering")
        try type("#80")
        try key("\r", 36)
        try type("rEsUmE ＮＯＴＥＳ")
        try await expect(1)
        try await settle(100)
        try check(enabled(400) && offers.isEmpty, "superseded filter or early Return accepted")
        try type("#30")
        try await expect(1)
        try check(enabled(30), "text inside a title supplied an id")
        passed("typing invalidated old selection synchronously, exact number ignored forged title")

        guard let editor = sheet.field.currentEditor() as? NSTextView else { throw Failure(reason: "IME editor") }
        editor.setMarkedText("周会", selectedRange: NSRange(location: 2, length: 0),
                             replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
        try check(editor.hasMarkedText(), "marked editor")
        sheet.cancelOperation(nil)
        _ = sheet.use.sendAction(sheet.use.action, to: sheet.use.target)
        try check(offers.isEmpty && sheet.sheetParent === window, "marked text changed selection")
        editor.unmarkText()
        try type("#000080")
        try await wait("invalid number") { sheet.notice.stringValue == L10n.t("quick.searchInvalid") }
        try type(String(repeating: "词", count: 100))
        try check(!sheet.use.isEnabled && sheet.notice.stringValue == L10n.t("quick.searchInvalid"), "oversize search")
        try type("missing")
        try await expect(0)
        try check(sheet.notice.stringValue == L10n.t("quick.searchNone"), "missing search message")
        passed("marked text, invalid numbers, oversized searches and no match could not accept")

        try type("#4294967295")
        try await expect(1)
        sheet.table.layoutSubtreeIfNeeded()
        guard let cell = sheet.table.view(atColumn: 0, row: 0, makeIfNecessary: true)
        else { throw Failure(reason: "missing result cell") }
        cell.layoutSubtreeIfNeeded()
        let labels = cell.subviews.compactMap { $0 as? NSTextField }
        guard let number = labels.first(where: { $0.stringValue == "#4294967295" })
        else { throw Failure(reason: "missing number") }
        try check(enabled(.max) && labels.contains(where: { $0.stringValue == L10n.t("quick.noTitle") }) &&
                  number.frame.width >= number.intrinsicContentSize.width && cell.bounds.contains(number.frame) &&
                  labels.allSatisfy { $0 === number || !$0.frame.intersects(number.frame) }, "number clipped")
        passed("title unavailable and largest window number used distinct visible labels")

        sheet.beginLoading()
        try check(!sheet.use.isEnabled && !sheet.reload.isEnabled && sheet.table.numberOfRows == 0, "reload state")
        populate(.init([]))
        try await expect(0, total: 0)
        try check(sheet.notice.stringValue == L10n.t("quick.noWindows"), "empty list")
        sheet.beginLoading()
        try type("Notes")
        populate(.init(rows, partial: true))
        try await expect(1)
        try check(!sheet.use.isEnabled && sheet.notice.stringValue == L10n.t("quick.searchPartial"), "partial implicit")
        try type("#400")
        try await expect(1)
        try check(enabled(400), "exact partial search")
        passed("incomplete text match required explicit selection, exact window number highlighted")

        try key("\r", 36)
        try await wait("one proposed target") { offers.count == 1 && sheet.pending == rows[2].window }
        sheet.accept(rows[1].window)
        _ = sheet.use.sendAction(sheet.use.action, to: sheet.use.target)
        try check(offers == [rows[2].window] && sheet.accepted == nil && responses.isEmpty &&
                  !sheet.use.isEnabled && !sheet.reload.isEnabled && !sheet.field.isEnabled, "duplicate or foreign receipt")
        // Exercise the native path where disabling an NSSearchField
        // discards uncommitted text before the failed verification returns.
        sheet.field.stringValue = ""
        sheet.showFailure("quick.windowReadFailed")
        try check((sheet.field.currentEditor()?.string ?? sheet.field.stringValue) == "#400" &&
                  sheet.use.toolTip == nil, "refusal lost query or retained selected identifier")
        try check(sheet.pending == nil && sheet.field.isEnabled && sheet.reload.isEnabled && !sheet.use.isEnabled &&
                  sheet.table.numberOfRows == 0, "failure kept stale controls")
        try key("\r", 36)
        try check(offers.count == 1, "failure replayed")
        passed("confirmation froze the list, unrelated or repeated replies and failure could not commit")

        var refreshes = 0
        sheet.onReload = { refreshes += 1 }
        try check(sheet.reload.sendAction(sheet.reload.action, to: sheet.reload.target) && refreshes == 1, "manual refresh")
        sheet.beginLoading()
        populate(list)
        try await expect(1)
        try check(enabled(400), "manual reload changed query")
        try key("\r", 36)
        try await wait("second independent selection") { offers.count == 2 && sheet.pending == rows[2].window }
        sheet.cancelSearch()
        sheet.accept(rows[2].window)
        sheet.display(list)
        try await wait("cancelled sheet completion") { responses == [.cancel] && window.attachedSheet == nil }
        try check(sheet.accepted == nil && sheet.table.numberOfRows == 0 && sheet.field.stringValue.isEmpty &&
                  sheet.field.recentSearches.isEmpty && sheet.onChoose == nil && sheet.onReload == nil, "late result survived")
        passed("manual refresh kept query, cancel during verification rejected late results and cleared local values")

        let fresh = try await attach()
        fresh.onChoose = { offers.append($0) }
        fresh.field.stringValue = "#80"
        fresh.display(list)
        try await wait("fresh independent match") { fresh.use.isEnabled && fresh.table.selectedRow == 0 }
        try check(fresh.use.sendAction(fresh.use.action, to: fresh.use.target), "fresh choose")
        fresh.accept(rows[1].window)
        fresh.cancelSearch()
        try await wait("confirmed sheet completion") { responses == [.cancel, .OK] }
        try check(fresh.accepted == rows[1].window && offers == [rows[2].window, rows[2].window, rows[1].window] &&
                  !panel.hasTask && Planner.requests == 0 && Planner.pending.isEmpty, "wrong selection or implicit request")
        passed("only an exact fresh reply can close successfully, no selection submitted a job")
        print("RESULT \(passed) window search scenarios, \(Planner.requests) synthetic requests, no AX target")
    }
}
