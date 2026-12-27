import AppKit

/// A local, per-document preference. No network or planner runs here.
@MainActor
final class QuickWritingStylePanel: NSPanel, NSTextFieldDelegate {
    typealias Style = QuickCodexDraft.WritingStyle
    enum Choice { case use(Style), remove }

    let heading = NSTextField(labelWithString: "")
    let notice = NSTextField(wrappingLabelWithString: "")
    let field = NSTextField()
    let count = NSTextField(labelWithString: "")
    let remove = NSButton()
    let cancel = NSButton()
    let apply = NSButton()
    private(set) var choice: Choice?
    private let original: Style?
    private var closed = false

    init(width: CGFloat, original: Style?) {
        self.original = original
        let w = min(556, max(404, width - 32))
        let rect = NSRect(x: 0, y: 0, width: w, height: 235)
        super.init(contentRect: rect, styleMask: [.titled, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isRestorable = false
        hidesOnDeactivate = false
        sharingType = .none
        title = L10n.t("codex.style")
        let body = NSVisualEffectView(frame: rect)
        body.material = .windowBackground
        body.blendingMode = .withinWindow
        body.state = .active
        body.userInterfaceLayoutDirection = L10n.layoutDirection
        contentView = body
        let rtl = L10n.isRTL
        for control in [heading, notice, field, count, remove, cancel, apply] as [NSView] {
            control.userInterfaceLayoutDirection = L10n.layoutDirection
            body.addSubview(control)
        }
        for label in [heading, notice, count, field] { label.alignment = rtl ? .right : .left }
        heading.stringValue = title
        heading.font = .systemFont(ofSize: 17, weight: .semibold)
        heading.frame = .init(x: 20, y: 192, width: w - 40, height: 25)
        notice.stringValue = L10n.t("codex.styleScope")
        notice.font = .systemFont(ofSize: 13)
        notice.textColor = .secondaryLabelColor
        notice.frame = .init(x: 20, y: 133, width: w - 40, height: 56)
        field.controlSize = .large
        field.bezelStyle = .roundedBezel
        field.font = .systemFont(ofSize: 15)
        field.frame = .init(x: 17, y: 94, width: w - 34, height: 34)
        field.usesSingleLineMode = true
        field.isAutomaticTextCompletionEnabled = false
        field.placeholderString = L10n.t("codex.styleExample")
        field.stringValue = original?.text ?? ""
        field.setAccessibilityLabel(title)
        field.setAccessibilityHelp(notice.stringValue)
        field.setAccessibilityIdentifier("quick.style.field")
        field.delegate = self
        count.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        count.frame = .init(x: 20, y: 69, width: w - 40, height: 18)
        let actions = [(apply, "codex.styleApply", #selector(useStyle)),
                       (cancel, "readiness.alert.register.cancel", #selector(cancelEdit)),
                       (remove, "codex.styleRemove", #selector(clearStyle))]
        var trailing = w - 16
        for (button, key, selector) in actions {
            button.title = L10n.t(key)
            button.bezelStyle = .rounded
            button.controlSize = .large
            button.target = self
            button.action = selector
            let length = max(80, ceil(button.fittingSize.width) + 6)
            let x = button === remove ? 16 : trailing - length
            button.frame = .init(x: rtl ? w - x - length : x, y: 15, width: length, height: 38)
            trailing = x - 6
        }
        apply.keyEquivalent = "\r"
        remove.isEnabled = original != nil
        initialFirstResponder = field
        refresh()
    }

    private var editor: NSTextView? { field.currentEditor() as? NSTextView }
    private var composing: Bool { editor?.hasMarkedText() == true }
    private var value: String { editor?.string ?? field.stringValue }
    private var interactive: Bool { !closed && sheetParent != nil && isVisible && isKeyWindow }

    private func refresh() {
        let text = value
        let used = text.utf8.prefix(Style.limit + 1).count
        let invalid: Bool
        do {
            let candidate = try Style(text)
            invalid = false
            apply.isEnabled = candidate != original && !composing && !closed
        } catch {
            invalid = !text.isEmpty && !composing
            apply.isEnabled = false
        }
        remove.isEnabled = !closed && original != nil && !composing
        count.stringValue = invalid ? L10n.t("codex.styleInvalid") : "\(used) / \(Style.limit) UTF-8"
        count.textColor = invalid ? .systemOrange : .secondaryLabelColor
    }

    func controlTextDidChange(_ notification: Notification) {
        if notification.object as? NSTextField === field && !closed { refresh() }
    }

    @objc private func useStyle() {
        guard interactive, !composing else { return }
        do {
            let candidate = try Style(value)
            guard candidate != original else { return }
            finish(.use(candidate))
        } catch { refresh() }
    }

    @objc private func clearStyle() {
        guard interactive, !composing, original != nil else { return }
        finish(.remove)
    }

    @objc private func cancelEdit() {
        guard !closed else { return }
        finish(nil)
    }

    private func finish(_ result: Choice?) {
        guard !closed, let owner = sheetParent else { return }
        closed = true
        choice = result
        apply.isEnabled = false
        remove.isEnabled = false
        owner.endSheet(self, returnCode: result == nil ? .cancel : .OK)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard control === field, interactive, !textView.hasMarkedText() else { return false }
        if selector == #selector(NSResponder.cancelOperation(_:)) { cancelEdit(); return true }
        if selector == #selector(NSResponder.insertNewline(_:)) { useStyle(); return true }
        return false
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.type == .keyDown, event.window === self, interactive {
            if event.charactersIgnoringModifiers == "\r" && event.isARepeat { return true }
            if let editor, firstResponder === editor {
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
        if interactive && !composing { cancelEdit() }
    }
}
