import AppKit

/// Never use the label or its prefix to reconstruct a window ID. Even
/// identical titles get a separate, untruncated number in every row.
@MainActor
private final class QuickWindowCell: NSTableCellView {
    private let owner = NSTextField(labelWithString: "")
    private let caption = NSTextField(labelWithString: "")
    private let number = NSTextField(labelWithString: "")
    private let rtl = L10n.isRTL

    override init(frame: NSRect) {
        super.init(frame: frame)
        for label in [owner, caption, number] {
            label.usesSingleLineMode = true
            label.lineBreakMode = .byTruncatingMiddle
            label.alignment = rtl ? .right : .left
            addSubview(label)
        }
        owner.font = .systemFont(ofSize: 13, weight: .medium)
        caption.font = .systemFont(ofSize: 12)
        caption.textColor = .secondaryLabelColor
        number.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        number.alignment = rtl ? .left : .right
        number.baseWritingDirection = .leftToRight
    }

    required init?(coder: NSCoder) { nil }

    func show(_ row: QuickActionPolicy.WindowChoice) {
        owner.stringValue = row.owner
        caption.stringValue = row.title.isEmpty ? L10n.t("quick.noTitle") : row.title
        number.stringValue = "#\(row.window.id)"
        toolTip = [row.owner, caption.stringValue, number.stringValue].joined(separator: "\n")
        needsLayout = true
    }

    func prepareForReview() {
        setAccessibilityIdentifier("quick.plan-window")
        setAccessibilityLabel(L10n.t("quick.window"))
        owner.setAccessibilityIdentifier("quick.plan-owner")
        caption.setAccessibilityIdentifier("quick.plan-caption")
        number.setAccessibilityIdentifier("quick.plan-id")
        number.setAccessibilityLabel(L10n.t("quick.window"))
    }

    func matches(_ row: QuickActionPolicy.WindowChoice, visible: Bool) -> Bool {
        let title = row.title.isEmpty ? L10n.t("quick.noTitle") : row.title
        guard owner.stringValue.utf8.elementsEqual(row.owner.utf8),
              caption.stringValue.utf8.elementsEqual(title.utf8),
              number.stringValue == "#\(row.window.id)", number.baseWritingDirection == .leftToRight,
              !isHiddenOrHasHiddenAncestor, alphaValue == 1,
              [owner, caption, number].allSatisfy({ $0.superview === self && !$0.isHidden && $0.alphaValue == 1 })
        else { return false }
        // Only explicit approval requires visibility. A subsequent preview
        // may run while the original panel is ordered out.
        guard visible else { return true }
        guard !bounds.isEmpty, visibleRect.contains(bounds),
              !number.frame.intersects(owner.frame), !number.frame.intersects(caption.frame),
              ceil(number.intrinsicContentSize.width) <= number.bounds.width,
              ceil(number.intrinsicContentSize.height) <= number.bounds.height else { return false }
        return [owner, caption, number].allSatisfy {
            !$0.bounds.isEmpty && $0.visibleRect.contains($0.bounds) && bounds.contains($0.frame)
        }
    }

    override func layout() {
        super.layout()
        let width = bounds.width
        let idWidth = max(60, ceil(number.intrinsicContentSize.width) + 6)
        let x = rtl ? 20 + idWidth : 10
        let textWidth = max(0, width - 30 - idWidth)
        owner.frame = NSRect(x: x, y: 22, width: textWidth, height: 18)
        caption.frame = NSRect(x: x, y: 4, width: textWidth, height: 17)
        number.frame = NSRect(x: rtl ? 10 : width - idWidth - 10, y: 13, width: idWidth, height: 18)
    }
}

extension QuickActionTaskView {
    /// Use the same bounded text and separate numeric field as the chooser.
    /// Neither this view nor its tooltip supplies the target for an action.
    @MainActor
    struct PlanWindow {
        private let cell = QuickWindowCell(frame: .zero)
        private let window: QuickActionPolicy.Window
        var view: NSView { cell }

        init(_ row: QuickActionPolicy.WindowChoice) {
            window = row.window
            cell.prepareForReview()
            cell.show(row)
        }

        func matches(_ row: QuickActionPolicy.WindowChoice, visible: Bool) -> Bool {
            window == row.window && cell.matches(row, visible: visible)
        }
    }
}

/// An explicit, local-only window chooser. The parent validates the exact
/// selection against fresh metadata. No search term goes to the task runner.
@MainActor
final class QuickWindowSearch: NSPanel, NSSearchFieldDelegate, NSTableViewDataSource, NSTableViewDelegate {
    typealias Choice = QuickActionPolicy.WindowChoice
    let field = NSSearchField()
    let table = NSTableView()
    let use = NSButton()
    let reload = NSButton()
    let dismiss = NSButton()
    let notice = NSTextField(wrappingLabelWithString: "")
    let count = NSTextField(labelWithString: "")
    private let scroll = NSScrollView()
    private var list: Choice.List?
    private var results: [Choice] = []
    private var matchedText: String?
    private var filtering: Task<Void, Never>?
    private var closed = false
    var onReload: (() -> Void)?
    var onChoose: ((QuickActionPolicy.Window) -> Void)?
    private(set) var accepted: QuickActionPolicy.Window?
    private(set) var pending: QuickActionPolicy.Window?
    private(set) var returnKeyboard = false

    init(width: CGFloat) {
        let w = min(556, max(404, width - 32))
        let size = NSRect(x: 0, y: 0, width: w, height: 382)
        super.init(contentRect: size, styleMask: [.titled, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isRestorable = false
        hidesOnDeactivate = false
        sharingType = .none
        title = L10n.t("quick.searchWindows")
        let rtl = L10n.isRTL
        let body = NSVisualEffectView(frame: size)
        body.material = .windowBackground
        body.blendingMode = .withinWindow
        body.state = .active
        contentView = body
        body.userInterfaceLayoutDirection = L10n.layoutDirection
        for control in [field, scroll, reload, notice, count, use, dismiss] as [NSView] {
            control.userInterfaceLayoutDirection = L10n.layoutDirection
            body.addSubview(control)
        }
        field.frame = NSRect(x: rtl ? 58 : 16, y: 330, width: w - 74, height: 34)
        field.controlSize = .large
        field.font = .systemFont(ofSize: 15)
        field.recentsAutosaveName = nil
        field.maximumRecents = 0
        field.recentSearches = []
        field.isAutomaticTextCompletionEnabled = false
        field.placeholderString = L10n.t("quick.searchHint")
        field.setAccessibilityLabel(field.placeholderString)
        field.setAccessibilityIdentifier("quick.window-search")
        field.delegate = self
        reload.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: nil)
        reload.isBordered = false
        reload.imagePosition = .imageOnly
        reload.frame = NSRect(x: rtl ? 14 : w - 48, y: 330, width: 34, height: 34)
        reload.toolTip = L10n.t("quick.refresh")
        reload.setAccessibilityLabel(reload.toolTip)
        reload.setAccessibilityIdentifier("quick.search-reload")
        reload.target = self
        reload.action = #selector(refreshList)

        scroll.frame = NSRect(x: 16, y: 98, width: w - 32, height: 222)
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .bezelBorder
        table.frame = NSRect(origin: .zero, size: scroll.contentSize)
        table.style = .plain
        table.headerView = nil
        table.allowsMultipleSelection = false
        table.allowsEmptySelection = true
        table.allowsTypeSelect = false
        table.rowHeight = 44
        table.intercellSpacing = .zero
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        let column = NSTableColumn(identifier: .init("quick.window"))
        column.width = scroll.contentSize.width
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        table.setAccessibilityLabel(L10n.t("quick.window"))
        table.setAccessibilityIdentifier("quick.window-results")
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.doubleAction = #selector(openRow)
        scroll.documentView = table
        notice.frame = NSRect(x: 18, y: 55, width: w - 36, height: 37)
        notice.maximumNumberOfLines = 2
        notice.font = .systemFont(ofSize: 12)
        notice.alignment = rtl ? .right : .left
        count.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        count.alignment = rtl ? .right : .left
        count.textColor = .secondaryLabelColor
        var edge = w - 12
        for (button, key, action) in [(use, "quick.useWindow", #selector(selectTarget)),
                                      (dismiss, "readiness.alert.register.cancel", #selector(dismissFromKeyboardOrButton))] {
            button.title = L10n.t(key)
            button.bezelStyle = .rounded
            button.controlSize = .large
            button.target = self
            button.action = action
            button.setAccessibilityIdentifier(key)
            let width = max(84, button.fittingSize.width)
            edge -= width
            button.frame = NSRect(x: rtl ? w - edge - width : edge, y: 11, width: width, height: 38)
            edge -= 4
        }
        count.frame = NSRect(x: rtl ? w - edge : 18, y: 21, width: max(0, edge - 18), height: 18)
        use.bezelColor = .controlAccentColor
        use.keyEquivalent = "\r"
        initialFirstResponder = field
        beginLoading()
    }

    required init?(coder: NSCoder) { nil }
    deinit { filtering?.cancel() }

    private var input: String { field.currentEditor()?.string ?? field.stringValue }
    private var composing: Bool { (field.currentEditor() as? NSTextView)?.hasMarkedText() == true }
    private var interactive: Bool { !closed && pending == nil && isVisible && sheetParent != nil }

    func beginLoading() {
        guard !closed else { return }
        resetList()
        reload.isEnabled = false
        field.isEnabled = true
        show("quick.loadingWindows")
    }

    func display(_ snapshot: Choice.List) {
        guard !closed, pending == nil else { return }
        list = snapshot
        reload.isEnabled = true
        updateRows()
    }

    func showFailure(_ key: String) {
        guard !closed else { return }
        // Disabling a search field can tear down its editor and discard
        // uncommitted input. Retain only the exact bounded query that
        // produced the pending choice, never a stale selection or target.
        let query = pending != nil ? matchedText : nil
        resetList()
        field.isEnabled = true
        reload.isEnabled = true
        if let query { field.stringValue = query }
        show(key, warning: true)
        if isVisible && isKeyWindow { makeFirstResponder(field) }
        if let query, let editor = field.currentEditor() as? NSTextView, !editor.hasMarkedText() {
            editor.string = query
            editor.setSelectedRange(NSRange(location: query.utf16.count, length: 0))
        }
    }

    private func show(_ key: String, warning: Bool = false) {
        notice.stringValue = L10n.t(key)
        notice.toolTip = notice.stringValue
        notice.textColor = warning ? .systemOrange : .secondaryLabelColor
    }

    private func clearRows() {
        filtering?.cancel()
        filtering = nil
        matchedText = nil
        use.isEnabled = false
        use.toolTip = nil
        results.removeAll()
        table.deselectAll(nil)
        table.reloadData()
        count.stringValue = ""
    }

    private func resetList() {
        list = nil
        pending = nil
        table.isEnabled = true
        onChoose = nil
        clearRows()
    }

    func controlTextDidChange(_ notification: Notification) {
        guard notification.object as? NSSearchField === field, pending == nil, !closed else { return }
        updateRows()
    }

    private func updateRows() {
        clearRows()
        guard let list else { return }
        show("quick.searchHelp")
        guard !composing else { return }
        let query = input
        guard query.utf8.prefix(Choice.Query.maximumBytes + 1).count <= Choice.Query.maximumBytes
        else { show("quick.searchInvalid", warning: true); return }
        filtering = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .milliseconds(55)) } catch { return }
            let task = Task.detached(priority: .userInitiated) { list.filter(query) }
            let result = await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
            guard let self, !Task.isCancelled, !self.closed, self.pending == nil, !self.composing,
                  self.input.utf8.elementsEqual(query.utf8) else { return }
            self.filtering = nil
            guard let result else { self.show("quick.searchInvalid", warning: true); return }
            self.results = result.rows
            self.matchedText = query
            self.count.stringValue = "\(result.rows.count) / \(list.choices.count)"
            self.table.reloadData()
            if let first = result.highlight { self.select(first) }
            else if !result.rows.isEmpty { self.table.scrollRowToVisible(0) }
            if list.partial { self.show("quick.searchPartial", warning: true) }
            else if list.choices.isEmpty { self.show("quick.noWindows") }
            else if result.rows.isEmpty { self.show("quick.searchNone") }
            self.updateUse()
        }
    }

    func numberOfRows(in tableView: NSTableView) -> Int { results.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard results.indices.contains(row) else { return nil }
        let id = NSUserInterfaceItemIdentifier("quick.window-choice")
        let cell = tableView.makeView(withIdentifier: id, owner: self) as? QuickWindowCell ??
            QuickWindowCell(frame: .zero)
        cell.identifier = id
        cell.show(results[row])
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) { updateUse() }

    private var selected: Choice? {
        let index = table.selectedRow
        guard !closed, pending == nil, !composing, results.indices.contains(index),
              table.numberOfSelectedRows == 1, let matchedText, input.utf8.elementsEqual(matchedText.utf8)
        else { return nil }
        return results[index]
    }

    private func updateUse() {
        let item = selected
        use.isEnabled = item != nil
        use.toolTip = item.map { L10n.t("quick.useWindow") + "  #\($0.window.id)" }
    }

    private func select(_ index: Int) {
        guard results.indices.contains(index) else { return }
        table.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
        table.scrollRowToVisible(index)
        updateUse()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
        guard control === field, interactive, !textView.hasMarkedText() else { return false }
        if command == #selector(NSResponder.cancelOperation(_:)) { dismissFromKeyboardOrButton(); return true }
        if command == #selector(NSResponder.insertNewline(_:)) { selectTarget(); return true }
        let up = command == #selector(NSResponder.moveUp(_:))
        guard up || command == #selector(NSResponder.moveDown(_:)) else { return false }
        let current = table.selectedRow
        select(current < 0 ? (up ? results.count - 1 : 0) : current + (up ? -1 : 1))
        return true
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.type == .keyDown, event.window === self, isKeyWindow, !closed {
            if event.charactersIgnoringModifiers == "\r" && (event.isARepeat || pending != nil) { return true }
            if let editor = field.currentEditor() as? NSTextView, firstResponder === editor {
                if editor.hasMarkedText() { return false }
                if let key = QuickTextKey(event) {
                    key.perform(on: editor, readOnly: false, repeated: event.isARepeat)
                    return true
                }
            }
        }
        return super.performKeyEquivalent(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        if !composing { dismissFromKeyboardOrButton() }
    }

    @objc private func openRow() {
        guard table.clickedRow >= 0, table.clickedRow == table.selectedRow else { return }
        selectTarget()
    }

    @objc private func selectTarget() {
        guard interactive, isKeyWindow, use.isEnabled, let choice = selected, let onChoose else { return }
        if let event = NSApp.currentEvent, event.type == .keyDown, event.isARepeat { return }
        pending = choice.window
        use.isEnabled = false
        reload.isEnabled = false
        field.isEnabled = false
        table.isEnabled = false
        show("quick.checkWindow")
        onChoose(choice.window)
    }

    @objc private func refreshList() {
        guard interactive, reload.isEnabled, !composing else { return }
        onReload?()
    }

    func accept(_ window: QuickActionPolicy.Window) {
        guard !closed, pending == window, let parent = sheetParent, parent.attachedSheet === self else { return }
        accepted = window
        returnKeyboard = isKeyWindow
        invalidate()
        parent.endSheet(self, returnCode: .OK)
    }

    @objc private func dismissFromKeyboardOrButton() {
        guard !closed else { return }
        returnKeyboard = isKeyWindow
        cancelSearch()
    }

    // Controller teardown or a workspace interruption must not take focus.
    func cancelSearch() {
        guard !closed, let parent = sheetParent else { return }
        invalidate()
        parent.endSheet(self, returnCode: .cancel)
    }

    func invalidate() {
        closed = true
        onReload = nil
        resetList()
        field.stringValue = ""
        field.recentSearches = []
        reload.isEnabled = false
    }
}
