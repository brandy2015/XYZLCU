import AppKit

/// Only the dedicated target of a user drag is registered. Never poll or
/// open the general pasteboard and never follow a dropped URL or file promise.
@MainActor
final class QuickTextIntake: NSButton {
    static let rowHeight: CGFloat = 54
    var canReceive: (() -> Bool)?
    var receive: ((QuickActionTextImport.Outcome) -> Bool)?
    private struct Drag: Equatable {
        let sequence: Int
        let name: NSPasteboard.Name
        let generation: Int
    }
    private var activeDrag: Drag?

    override init(frame: NSRect) {
        super.init(frame: frame)
        isHidden = true
        isBordered = false
        setButtonType(.momentaryChange)
        title = L10n.t("codex.enterSource")
        image = NSImage(systemSymbolName: "text.badge.plus", accessibilityDescription: nil)
        imagePosition = .imageLeading
        imageHugsTitle = true
        font = .systemFont(ofSize: 13, weight: .medium)
        contentTintColor = .controlAccentColor
        toolTip = L10n.t("codex.enterHint")
        setAccessibilityLabel(title)
        setAccessibilityIdentifier("quick.text-intake")
        wantsLayer = true
        layer?.cornerRadius = 11
        layer?.cornerCurve = .continuous
        registerForDraggedTypes([.string])
        drawState()
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        drawState()
    }

    func resetDrag() {
        guard activeDrag != nil else { return }
        activeDrag = nil
        drawState()
    }

    private func drawState() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let active = activeDrag != nil
            layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(active ? 0.18 : 0.07).cgColor
            layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(active ? 0.95 : 0.24).cgColor
            layer?.borderWidth = active ? 2 : 1
        }
    }

    private var ready: Bool {
        !isHiddenOrHasHiddenAncestor && isEnabled && window?.isVisible == true && canReceive?() == true
    }

    private static func plainItem(_ board: NSPasteboard) -> NSPasteboardItem? {
        guard board.name != .general,
              let items = board.pasteboardItems, items.count == 1, let item = items.first else { return nil }
        let types = Set(item.types)
        guard types.contains(.string), types.isDisjoint(with: [.fileURL, .URL, .multipleTextSelection]),
              types.isDisjoint(with: NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) }) else { return nil }
        return item
    }

    private func identity(_ sender: NSDraggingInfo) -> Drag? {
        guard ready, sender.draggingDestinationWindow === window,
              sender.draggingSourceOperationMask.contains(.copy),
              bounds.contains(convert(sender.draggingLocation, from: nil)) else { return nil }
        let board = sender.draggingPasteboard
        return Drag(sequence: sender.draggingSequenceNumber, name: board.name, generation: board.changeCount)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        resetDrag()
        guard let drag = identity(sender), Self.plainItem(sender.draggingPasteboard) != nil else { return [] }
        activeDrag = drag
        drawState()
        return .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard let activeDrag, identity(sender) == activeDrag else { resetDrag(); return [] }
        return .copy
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        draggingUpdated(sender) == .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { resetDrag() }
    override func draggingEnded(_ sender: NSDraggingInfo) { resetDrag() }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        defer { resetDrag() }
        guard let drag = activeDrag, drag == identity(sender),
              let item = Self.plainItem(sender.draggingPasteboard) else { return false }
        // A provider may materialize the representation lazily. Read only on
        // drop and recheck both the task and the source after that call.
        let result: QuickActionTextImport.Outcome
        if let bytes = item.data(forType: .string) {
            do { result = .success(try QuickTextSource(bytes: bytes)) }
            catch let reason as QuickTextSource.Failure { result = .failure(reason) }
            catch { result = .failure(.invalidText) }
        } else { result = .failure(.invalidText) }
        guard activeDrag == drag, identity(sender) == drag else { return false }
        resetDrag()
        return receive?(result) == true
    }
}

/// Standard editing keys for this app's own first responder. A menu-bar
/// app does not necessarily have an Edit menu to route these operations.
/// Never ask the general pasteboard what it contains to validate a key.
@MainActor
enum QuickTextKey {
    case selectAll, copy, cut, paste, undo, redo

    init?(_ event: NSEvent) {
        guard event.type == .keyDown, let key = event.charactersIgnoringModifiers?.lowercased() else { return nil }
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if flags == [.command, .shift], key == "z" { self = .redo; return }
        guard flags == [.command] else { return nil }
        switch key {
        case "a": self = .selectAll
        case "c": self = .copy
        case "x": self = .cut
        case "v": self = .paste
        case "z": self = .undo
        default: return nil
        }
    }

    func perform(on editor: NSTextView, readOnly: Bool, repeated: Bool) {
        guard editor.isSelectable, !editor.hasMarkedText(), !repeated else { return }
        switch self {
        case .selectAll: editor.selectAll(nil)
        case .copy:
            if editor.selectedRange().length > 0 { editor.copy(nil) }
        case .cut, .paste, .undo, .redo:
            guard !readOnly, editor.isEditable else { return }
            switch self {
            case .cut: if editor.selectedRange().length > 0 { editor.cut(nil) }
            case .paste: editor.pasteAsPlainText(nil)
            case .undo: if let manager = editor.undoManager, manager.canUndo { manager.undo() }
            case .redo: if let manager = editor.undoManager, manager.canRedo { manager.redo() }
            default: break
            }
        }
    }
}

/// This is an ordinary AppKit editor. Paste is initiated by the user through
/// the text system. No model call, file access, or clipboard polling here.
@MainActor
final class QuickTextEntry: NSPanel, NSTextViewDelegate {
    let editor = NSTextView(frame: .zero)
    let preview = NSButton()
    let dismiss = NSButton()
    let notice = NSTextField(wrappingLabelWithString: "")
    let count = NSTextField(labelWithString: "")
    private(set) var accepted: QuickTextSource?
    private var closing = false
    let reviewingImage: Bool

    init(width: CGFloat, recognized: QuickTextSource? = nil) {
        reviewingImage = recognized != nil
        let w = min(556, max(404, width - 32))
        super.init(contentRect: NSRect(x: 0, y: 0, width: w, height: 318), styleMask: [.titled],
                   backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isRestorable = false
        hidesOnDeactivate = false
        sharingType = .none
        title = L10n.t(reviewingImage ? "codex.imageTitle" : "codex.enterTitle")
        let rtl = L10n.isRTL
        let body = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: w, height: 318))
        body.material = .windowBackground
        body.blendingMode = .withinWindow
        body.state = .active
        contentView = body
        body.userInterfaceLayoutDirection = L10n.layoutDirection
        notice.frame = NSRect(x: 20, y: 268, width: w - 40, height: 38)
        notice.maximumNumberOfLines = 2
        notice.font = .systemFont(ofSize: 13)
        notice.alignment = rtl ? .right : .left
        let scroll = NSScrollView(frame: NSRect(x: 20, y: 66, width: w - 40, height: 195))
        scroll.borderType = .bezelBorder
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        editor.frame = NSRect(origin: .zero, size: scroll.contentSize)
        editor.minSize = NSSize(width: 0, height: scroll.contentSize.height)
        editor.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        editor.isRichText = false
        editor.importsGraphics = false
        editor.isHorizontallyResizable = false
        editor.isVerticallyResizable = true
        editor.autoresizingMask = [.width]
        editor.textContainer?.widthTracksTextView = true
        editor.textContainerInset = .init(width: 7, height: 9)
        editor.font = .systemFont(ofSize: 15)
        editor.allowsUndo = true
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.isAutomaticSpellingCorrectionEnabled = false
        editor.isAutomaticLinkDetectionEnabled = false
        editor.isContinuousSpellCheckingEnabled = false
        editor.isGrammarCheckingEnabled = false
        editor.isAutomaticDataDetectionEnabled = false
        editor.setAccessibilityLabel(title)
        editor.setAccessibilityIdentifier("quick.source-editor")
        if let recognized {
            editor.string = recognized.text
            editor.setSelectedRange(NSRange(location: 0, length: 0))
        }
        editor.delegate = self
        scroll.documentView = editor
        body.addSubview(scroll)
        body.addSubview(notice)
        count.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        count.alignment = rtl ? .right : .left
        count.textColor = .secondaryLabelColor
        body.addSubview(count)
        var edge = w - 14
        for (button, key, action) in [(preview, "codex.previewSource", #selector(acceptText)),
                                      (dismiss, "readiness.alert.register.cancel", #selector(cancelText))] {
            button.title = L10n.t(key)
            button.bezelStyle = .rounded
            button.controlSize = .large
            button.target = self
            button.action = action
            button.setAccessibilityIdentifier(key)
            let size = max(84, button.fittingSize.width)
            edge -= size
            button.frame = NSRect(x: rtl ? w - edge - size : edge, y: 13, width: size, height: 38)
            body.addSubview(button)
            edge -= 4
        }
        count.frame = NSRect(x: rtl ? w - edge : 20, y: 25, width: max(0, edge - 20), height: 16)
        preview.bezelColor = .controlAccentColor
        preview.toolTip = preview.title + "  ⌘↩"
        preview.keyEquivalent = "\r"
        preview.keyEquivalentModifierMask = [.command]
        initialFirstResponder = editor
        refresh()
    }

    required init?(coder: NSCoder) { nil }

    private func refresh(error: String? = nil) {
        let bytes = editor.string.utf8.prefix(QuickTextSource.maximumBytes + 1).count
        count.stringValue = "\(bytes) / \(QuickTextSource.maximumBytes) B"
        let issue: String?
        if let error { issue = error }
        else if bytes == 0 || editor.hasMarkedText() { issue = nil }
        else if bytes > QuickTextSource.maximumBytes { issue = "codex.enterLarge" }
        else if (try? QuickTextSource(text: editor.string)) == nil { issue = "codex.enterInvalid" }
        else { issue = nil }
        preview.isEnabled = bytes > 0 && issue == nil && !editor.hasMarkedText() && !closing
        notice.stringValue = L10n.t(issue ?? (reviewingImage ? "codex.imageHint" : "codex.enterHint"))
        notice.textColor = issue == nil ? .secondaryLabelColor : .systemOrange
    }

    func textDidChange(_ notification: Notification) { refresh() }

    func textView(_ textView: NSTextView, shouldChangeTextIn affectedCharRange: NSRange,
                  replacementString: String?) -> Bool {
        guard !closing else { return false }
        guard let replacementString else { return true }
        let text = editor.string as NSString
        guard affectedCharRange.location >= 0, affectedCharRange.length >= 0,
              affectedCharRange.location <= text.length,
              affectedCharRange.length <= text.length - affectedCharRange.location else { return false }
        let maximum = QuickTextSource.maximumBytes
        guard replacementString.utf8.prefix(maximum + 1).count <= maximum,
              text.replacingCharacters(in: affectedCharRange, with: replacementString).utf8.count <= maximum else {
            refresh(error: "codex.enterLarge")
            return false
        }
        return true
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.type == .keyDown, event.window === self, isKeyWindow, firstResponder === editor, !closing,
           attachedSheet == nil, NSApp.modalWindow == nil || NSApp.modalWindow === self {
            if event.modifierFlags.intersection([.command, .option, .control, .shift]) == [.command],
               event.charactersIgnoringModifiers == "\r" {
                if !event.isARepeat && !editor.hasMarkedText() { acceptText() }
                return true
            }
            if let key = QuickTextKey(event), !editor.hasMarkedText() {
                key.perform(on: editor, readOnly: false, repeated: event.isARepeat)
                return true
            }
        }
        return super.performKeyEquivalent(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        if !editor.hasMarkedText() { cancelText() }
    }

    @objc private func acceptText() {
        guard !closing, preview.isEnabled, !editor.hasMarkedText(), let parent = sheetParent else { return }
        do { accepted = try QuickTextSource(text: editor.string) }
        catch { refresh(); return }
        closing = true
        parent.endSheet(self, returnCode: .OK)
    }

    @objc private func cancelText() {
        guard !closing, let parent = sheetParent else { return }
        closing = true
        parent.endSheet(self, returnCode: .cancel)
    }
}
