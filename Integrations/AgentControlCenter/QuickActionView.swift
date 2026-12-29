import AppKit

extension QuickPanel {
    static func preferredWidth(on visible: NSRect) -> CGFloat {
        min(588, max(430, visible.width - 24))
    }

    /// Use the same width as a newly opened palette. Keep the user's top
    /// edge and midpoint when moving from a wide display to a narrow one.
    static func recoveryFrame(_ frame: NSRect, on visible: NSRect) -> NSRect? {
        guard !frame.isEmpty, frame.width.isFinite, frame.height.isFinite else { return nil }
        let width = preferredWidth(on: visible)
        let desired = NSRect(x: frame.midX - width / 2, y: frame.minY, width: width, height: frame.height)
        return reachableFrame(desired, on: visible)
    }

    /// Preserve a reachable top edge on short displays. If the screen is
    /// narrower than the supported minimum, keep the centre grip available.
    static func reachableFrame(_ frame: NSRect, on visible: NSRect) -> NSRect? {
        guard [frame.minX, frame.maxY, frame.width, frame.height, visible.minX, visible.maxX,
               visible.minY, visible.maxY, visible.width, visible.height].allSatisfy(\.isFinite),
              !frame.isEmpty, !visible.isEmpty else { return nil }
        let x = frame.width > visible.width ? visible.midX - frame.width / 2 :
            min(max(frame.minX, visible.minX), visible.maxX - frame.width)
        let top = min(visible.maxY, max(frame.maxY, visible.minY + frame.height))
        return NSRect(x: x, y: top - frame.height, width: frame.width, height: frame.height)
    }
}

@MainActor
final class QuickPanel: NSPanel {
    lazy var docking = QuickWindowDock(self)
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    var onEscape: (() -> Void)?
    var onEditingShortcut: (() -> Void)?
    override func cancelOperation(_ sender: Any?) { onEscape?() }

    // Read the event being delivered. NSApp.currentEvent alone can refer to
    // a different event, including while the field editor finishes editing.
    override func sendEvent(_ event: NSEvent) {
        if ignoresRepeatedSubmit(event) { return }
        docking.observe(event)
        super.sendEvent(event)
    }

    override func orderOut(_ sender: Any?) {
        docking.cancel()
        super.orderOut(sender)
    }

    func ignoresRepeatedSubmit(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown || event.type == .leftMouseDown,
              event.window === self, isKeyWindow, attachedSheet == nil, NSApp.modalWindow == nil,
              let ui = contentView as? QuickActionView, ui.mode.selectedSegment == 1 else { return false }
        if event.type == .leftMouseDown {
            guard event.clickCount > 1, ui.submit.isEnabled, !ui.submit.isHiddenOrHasHiddenAncestor,
                  let parent = ui.superview else { return false }
            return ui.hitTest(parent.convert(event.locationInWindow, from: nil)) === ui.submit
        }
        guard event.isARepeat, event.keyCode == 36 || event.keyCode == 76,
              let editor = firstResponder as? NSTextView, !editor.hasMarkedText() else { return false }
        return ui.input.currentEditor() === editor || ui.guidance.currentEditor() === editor
    }

    /// A local key equivalent, never a system-wide registration. Use the
    /// actual visible button so a key cannot bypass its task or sheet guards.
    private func draftButton(for event: NSEvent) -> NSButton? {
        guard event.type == .keyDown, event.window === self, isVisible, isKeyWindow,
              attachedSheet == nil, NSApp.modalWindow == nil,
              let ui = contentView as? QuickActionView, ui.mode.selectedSegment == 1,
              ui.windows.indexOfSelectedItem == 0 else { return nil }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting(.capsLock)
        if flags == [.command, .shift],
           let editor = firstResponder as? NSTextView, ui.taskCard.ownsVisibleText(editor) {
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "n": return ui.excerpt
            case "d": return ui.excerptVoice
            default: return nil
            }
        }
        guard flags == [.command] else { return nil }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "o": return ui.attach
        case "s": return ui.save
        case "n": return ui.newTask
        default: return nil
        }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if let button = draftButton(for: event), !button.isHiddenOrHasHiddenAncestor {
            guard button.isEnabled, !event.isARepeat,
                  (firstResponder as? NSTextView)?.hasMarkedText() != true else { return true }
            return button.sendAction(button.action, to: button.target)
        }
        if isKeyWindow, event.window === self, attachedSheet == nil, NSApp.modalWindow == nil,
           let ui = contentView as? QuickActionView, let editor = firstResponder as? NSTextView,
           editor.window === self, !editor.hasMarkedText(), let key = QuickTextKey(event) {
            let field = [ui.input, ui.guidance].first {
                !$0.isHiddenOrHasHiddenAncestor && $0.isEnabled && $0.isEditable && $0.currentEditor() === editor
            }
            let reading = ui.taskCard.ownsVisibleText(editor) ||
                (ui.submitted.text === editor && !editor.isHiddenOrHasHiddenAncestor)
            if field != nil || reading {
                if field != nil && !event.isARepeat { onEditingShortcut?() }
                key.perform(on: editor, readOnly: reading, repeated: event.isARepeat)
                return true
            }
        }
        if event.type == .keyDown, event.charactersIgnoringModifiers?.lowercased() == "k",
           event.modifierFlags.intersection([.shift, .option, .control, .command]) == [.command],
           isKeyWindow, event.window === self, attachedSheet == nil, NSApp.modalWindow == nil,
           let button = (contentView as? QuickActionView)?.search, !button.isHiddenOrHasHiddenAncestor {
            guard button.isEnabled, !event.isARepeat,
                  (firstResponder as? NSTextView)?.hasMarkedText() != true else { return true }
            return button.sendAction(button.action, to: button.target)
        }
        // This shortcut belongs to the active palette only. Never capture
        // another app's Cmd-D or interrupt marked input or a modal sheet.
        if event.type == .keyDown, event.charactersIgnoringModifiers?.lowercased() == "d",
           event.modifierFlags.intersection([.shift, .option, .control, .command]) == [.command],
           isKeyWindow, event.window === self, attachedSheet == nil, NSApp.modalWindow == nil,
           let ui = contentView as? QuickActionView {
            let button = ui.guidance.isHidden ? ui.spoken : ui.guidanceVoice
            guard !button.isHiddenOrHasHiddenAncestor else { return super.performKeyEquivalent(with: event) }
            guard button.isEnabled, !event.isARepeat,
                  (firstResponder as? NSTextView)?.hasMarkedText() != true else { return true }
            return button.sendAction(button.action, to: button.target)
        }
        if event.type == .keyDown, event.charactersIgnoringModifiers == "\r",
           event.modifierFlags.intersection([.shift, .option, .control, .command]) == [.command] {
            if (firstResponder as? NSTextView)?.hasMarkedText() == true { return false }
            if event.isARepeat { return true }
        }
        return super.performKeyEquivalent(with: event)
    }
}

/// The submitted text stays selectable without re-opening its field editor.
/// Preserve the scroll position during progress updates and clear on teardown.
@MainActor
final class QuickRequestView: NSView {
    let text = NSTextView(frame: NSRect(x: 0, y: 0, width: 372, height: 44))
    private let scroll = NSScrollView()

    override init(frame: NSRect) {
        super.init(frame: frame)
        isHidden = true
        wantsLayer = true
        layer?.cornerRadius = 13
        layer?.borderWidth = 1
        scroll.hasVerticalScroller = true
        // A visible thumb is the only overflow cue inside the two-line box.
        scroll.scrollerStyle = .legacy
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        text.isEditable = false
        text.isSelectable = true
        text.isRichText = false
        text.importsGraphics = false
        text.allowsUndo = false
        text.isAutomaticDataDetectionEnabled = false
        text.isAutomaticLinkDetectionEnabled = false
        text.drawsBackground = false
        text.font = .systemFont(ofSize: 16)
        text.textColor = .labelColor
        text.isHorizontallyResizable = false
        text.isVerticallyResizable = true
        text.maxSize = .init(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        text.autoresizingMask = [.width]
        text.textContainer?.widthTracksTextView = true
        text.textContainerInset = .init(width: 2, height: 1)
        text.setAccessibilityIdentifier("quick.submittedRequest")
        text.setAccessibilityLabel(L10n.t("codex.submitted"))
        scroll.documentView = text
        addSubview(scroll)
    }

    required init?(coder: NSCoder) { nil }

    func display(_ value: String?) {
        let content = value ?? ""
        isHidden = content.isEmpty
        guard !text.string.utf8.elementsEqual(content.utf8) else { return }
        text.string = content
        text.setSelectedRange(NSRange(location: 0, length: 0))
        text.scrollToBeginningOfDocument(nil)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        guard bounds.width > 20, bounds.height > 10, !isHidden else { return }
        scroll.frame = bounds.insetBy(dx: 9, dy: 8)
        let size = scroll.contentSize
        guard size.width > 0, size.height > 0 else { return }
        text.minSize = .init(width: 0, height: size.height)
        let single = (text.string as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 16)]).width
        let inset: CGFloat = ceil(single) + 17 <= size.width ? 9 : 0
        if text.textContainerInset.height != inset { text.textContainerInset = .init(width: 2, height: inset) }
    }
}

/// Only the two decorative header views opt in. AppKit tracks the drag,
/// including the first press while another application is active.
@MainActor
private final class QuickPanelHandle: NSImageView {
    override var mouseDownCanMoveWindow: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .openHand)
    }
}

/// Compact command palette using native controls so the field retains the
/// user's keyboard input source, marked text, Dictation and accessibility.
@MainActor
final class QuickActionView: NSVisualEffectView {
    let mode = NSSegmentedControl(labels: [L10n.t("codex.local"), "Codex"], trackingMode: .selectOne,
                                  target: nil, action: nil)
    let taskCard = QuickActionTaskView(frame: .zero)
    let submitted = QuickRequestView(frame: .zero)
    let save = NSButton()
    let copyVersion = NSButton()
    let excerpt = NSButton()
    private(set) var compare = NSButton()
    private(set) var panelPhrase = NSButton()
    private(set) var fullPhrase = NSButton()
    private var fullPhraseAvailable = false
    private var fullProgressHint: (current: String, previous: String)?
    var fullTextSelectionChanged: (() -> Void)?
    private var reviewRevision: UUID?
    private var reviewVersion: Int?
    private(set) var excerptVoice = NSButton()
    private var excerptVoiceRange: NSRange?
    private var excerptVoiceWidth: CGFloat = 0
    private var copyFeedback: Task<Void, Never>?
    let newTask = NSButton()
    let documents = NSButton()
    private(set) var draftMenu: NSMenu?
    enum WritingControls { case hidden, available, pausing, paused }
    // Each positive offer owns its actual AppKit control. Reusing a
    // hidden button could retarget a tracked mouse-up to a later task.
    struct TaskControls: Equatable {
        struct Step: Equatable {
            let request: UUID
            let index: Int
            let review: TimeInterval?
        }
        var stop: UUID?
        var confirm: Step?
        var next: Step?
        var pause: UUID?
        var resume: UUID?
    }
    private(set) var taskControls = TaskControls()
    private(set) var approvalProgress: NSButton?
    @MainActor private struct Buttons {
        var stop = NSButton()
        var confirm = NSButton()
        var next = NSButton()
        var pause = NSButton()
        var resume = NSButton()
    }
    private var buttons = Buttons()
    var pauseWriting: NSButton { buttons.pause }
    var resumeWriting: NSButton { buttons.resume }
    let guidance = NSTextField()
    let guidanceVoice = NSButton()
    let itemize = NSButton(checkboxWithTitle: L10n.t("codex.itemize"), target: nil, action: nil)
    let windows = NSPopUpButton(frame: .zero, pullsDown: false)
    let versions = NSPopUpButton(frame: .zero, pullsDown: false)
    static let versionNoticeHeight: CGFloat = 24
    let versionNotice = NSTextField(labelWithString: "")
    let styleButton = NSButton()
    let styleSummary = NSTextField(labelWithString: "")
    let refresh = NSButton()
    let search = NSButton()
    let compact = NSButton()
    let close = NSButton()
    let ocr = NSButton(checkboxWithTitle: "OCR", target: nil, action: nil)
    let input = NSTextField()
    let submit = NSButton()
    let attach = NSButton()
    let textIntake = QuickTextIntake(frame: .zero)
    let spoken = NSButton()
    var stop: NSButton { buttons.stop }
    var confirm: NSButton { buttons.confirm }
    var next: NSButton { buttons.next }
    let add = NSButton()
    let reset = NSButton()
    let count = NSTextField(labelWithString: "0")
    let suggestions = [NSButton(), NSButton()]
    let more = NSPopUpButton(frame: .zero, pullsDown: true)
    private let choices = NSView()
    let status = NSTextField(wrappingLabelWithString: "")
    let progress = NSTextField(labelWithString: "")
    let spinner = NSProgressIndicator()
    private let brand = QuickPanelHandle()
    private let grip = QuickPanelHandle()

    func installDocking(_ docking: QuickWindowDock) {
        docking.attach(brand)
        docking.attach(grip)
    }
    private let title = NSTextField(labelWithString: "")
    private let icon = NSImageView()
    private let prompt = NSView()
    private let hint = NSTextField(labelWithString: "")
    private var waitingForPhrase = false
    private var automaticProgressHint = false
    private var excerptProgressHint = false
    private(set) var showsExampleAction = false
    private var showingStepExample = false
    private lazy var fullModeWidth = max(136, mode.intrinsicContentSize.width + 6)
    private let localIcon = NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: L10n.t("quick.title"))
    private var abbreviatedMode = false
    private let practice = NSView()
    private let targetRing = NSView()
    private weak var markedButton: NSButton?
    private let practiceTitle = NSTextField(labelWithString: "")
    private var sample = false
    private var accessibilityGranted: Bool?
    private let rtl = L10n.isRTL

    override init(frame: NSRect) {
        super.init(frame: frame)
        material = .popover
        blendingMode = .withinWindow
        state = .active
        wantsLayer = true
        layer?.cornerRadius = 21
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.borderWidth = 1
        userInterfaceLayoutDirection = L10n.layoutDirection

        for view in [brand, title, windows, versions, documents, versionNotice, styleSummary, refresh, search, compact, close, ocr, prompt, submitted, icon, status,
                     progress, spinner, hint, practice, choices, stop, confirm, next, mode, taskCard, textIntake, save, copyVersion, excerpt, excerptVoice, compare, panelPhrase, fullPhrase, newTask, itemize,
                     pauseWriting, resumeWriting, guidance, guidanceVoice] as [NSView] {
            view.userInterfaceLayoutDirection = L10n.layoutDirection
            addSubview(view)
        }
        brand.image = Bundle.main.image(forResource: "AppIcon") ?? NSApp.applicationIconImage
        brand.imageScaling = .scaleProportionallyUpOrDown
        grip.setAccessibilityElement(false)
        grip.imageScaling = .scaleNone
        grip.image = NSImage(size: NSSize(width: 40, height: 4), flipped: false) { rect in
            NSColor.tertiaryLabelColor.setFill()
            NSBezierPath(roundedRect: rect, xRadius: 2, yRadius: 2).fill()
            return true
        }
        addSubview(grip)
        title.stringValue = L10n.t("quick.title")
        title.font = .systemFont(ofSize: 14, weight: .semibold)
        title.lineBreakMode = .byTruncatingTail
        title.isHidden = true
        mode.selectedSegment = 0
        mode.segmentStyle = .rounded
        mode.setAccessibilityIdentifier("quick.mode")
        mode.setToolTip(L10n.t("quick.title"), forSegment: 0)
        mode.setToolTip(L10n.t("codex.draftHint"), forSegment: 1)
        save.isHidden = true
        save.toolTip = L10n.t("codex.save") + "  ⌘S"
        save.setAccessibilityHelp(save.toolTip)
        newTask.isHidden = true
        excerpt.isHidden = true
        excerpt.isEnabled = false
        excerpt.title = L10n.t("codex.excerpt")
        excerpt.bezelStyle = .rounded
        excerpt.controlSize = .small
        excerpt.imagePosition = .imageLeading
        excerpt.image = NSImage(systemSymbolName: "doc.badge.plus", accessibilityDescription: nil)
        excerpt.setAccessibilityIdentifier("quick.excerpt")
        excerpt.toolTip = L10n.t("codex.excerptHint") + "  ⇧⌘N"
        excerpt.setAccessibilityHelp(excerpt.toolTip)
        compare.isHidden = true
        compare.isEnabled = false
        panelPhrase.isHidden = true
        panelPhrase.isEnabled = false
        fullPhrase.isEnabled = false
        fullPhrase.isHidden = true
        excerptVoice.isHidden = true
        excerptVoice.isEnabled = false
        taskCard.onDocumentSelectionChange = { [weak self] in
            self?.updateExcerptAction()
            self?.fullTextSelectionChanged?()
        }
        newTask.toolTip = L10n.t("codex.keepAndNew") + "  ⌘N"
        newTask.setAccessibilityHelp(newTask.toolTip)
        documents.isHidden = true
        documents.isEnabled = false
        documents.bezelStyle = .rounded
        documents.imagePosition = .imageLeading
        documents.imageHugsTitle = true
        documents.image = NSImage(systemSymbolName: "square.stack", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 13, weight: .medium))
        documents.toolTip = L10n.t("codex.switchDraft")
        documents.setAccessibilityLabel(documents.toolTip)
        documents.setAccessibilityIdentifier("quick.documents")
        guidance.usesSingleLineMode = true
        guidance.isAutomaticTextCompletionEnabled = false
        guidance.alignment = rtl ? .right : .left
        guidance.bezelStyle = .roundedBezel
        guidance.controlSize = .large
        guidance.placeholderString = L10n.t("codex.guidance")
        guidance.setAccessibilityIdentifier("quick.guidance")
        guidance.setAccessibilityLabel(guidance.placeholderString)
        guidance.setAccessibilityHelp(L10n.t("codex.paused"))
        guidanceVoice.setAccessibilityIdentifier("codex.guidanceVoice")
        setGuidanceVoice(false)
        itemize.isHidden = true
        itemize.state = .off
        itemize.toolTip = L10n.t("codex.itemizeHint")
        itemize.setAccessibilityIdentifier("quick.itemize")
        itemize.setAccessibilityHelp(itemize.toolTip)
        versions.isHidden = true
        versions.cell?.lineBreakMode = .byTruncatingTail
        versionNotice.isHidden = true
        versionNotice.font = .systemFont(ofSize: 12, weight: .medium)
        versionNotice.textColor = .secondaryLabelColor
        versionNotice.alignment = rtl ? .right : .left
        versionNotice.setAccessibilityIdentifier("codex.versionNotice")
        styleSummary.isHidden = true
        styleSummary.font = .systemFont(ofSize: 12, weight: .medium)
        styleSummary.alignment = rtl ? .right : .left
        styleSummary.textColor = .controlAccentColor
        styleSummary.lineBreakMode = .byTruncatingTail
        styleSummary.setAccessibilityIdentifier("codex.style.summary")
        versions.setAccessibilityLabel(L10n.t("codex.draft"))
        versions.setAccessibilityIdentifier("codex.versions")
        windows.controlSize = .regular
        windows.cell?.lineBreakMode = .byTruncatingMiddle
        windows.setAccessibilityLabel(L10n.t("quick.window"))
        windows.setAccessibilityIdentifier("quick.window")
        ocr.toolTip = L10n.t("quick.ocr")
        ocr.setAccessibilityLabel(L10n.t("quick.ocr"))
        imageButton(refresh, "arrow.clockwise", "quick.refresh")
        imageButton(search, "magnifyingglass", "quick.searchWindows", size: 15)
        search.toolTip = L10n.t("quick.searchWindows") + "  ⌘K"
        search.setAccessibilityIdentifier("quick.search-open")
        imageButton(compact, "pip.enter", "codex.compact", size: 16)
        compact.setAccessibilityIdentifier("quick.compact")
        compact.isHidden = true
        compact.isEnabled = false
        imageButton(close, "xmark", "quick.close")
        copyVersion.setAccessibilityIdentifier("quick.copyVersion")
        setCopyAvailable(false)

        prompt.wantsLayer = true
        prompt.layer?.cornerRadius = 13
        prompt.layer?.borderWidth = 1
        prompt.addSubview(input)
        prompt.addSubview(submit)
        prompt.addSubview(attach)
        prompt.addSubview(styleButton)
        styleButton.isHidden = true
        styleButton.isEnabled = false
        styleButton.setAccessibilityIdentifier("codex.style")
        prompt.addSubview(spoken)
        imageButton(attach, "paperclip", "codex.openText", size: 19)
        attach.setAccessibilityIdentifier("codex.openText")
        attach.toolTip = L10n.t("codex.openText") + "  ⌘O"
        attach.setAccessibilityHelp(attach.toolTip)
        attach.isHidden = true
        imageButton(spoken, "waveform.circle", "codex.voice", size: 23)
        spoken.setAccessibilityIdentifier("codex.voice")
        spoken.toolTip = L10n.t("codex.voice") + "  ⌘D"
        spoken.isHidden = true
        input.isBezeled = false
        input.drawsBackground = false
        input.focusRingType = .none
        input.font = .systemFont(ofSize: 19, weight: .regular)
        input.usesSingleLineMode = true
        input.isAutomaticTextCompletionEnabled = false
        input.alignment = rtl ? .right : .left
        input.setAccessibilityLabel(L10n.t("quick.placeholder"))
        input.setAccessibilityIdentifier("quick.query")
        imageButton(submit, "arrow.up.circle.fill", "quick.find", size: 28)
        submit.contentTintColor = .controlAccentColor
        submit.setAccessibilityIdentifier("quick.find")

        status.font = .systemFont(ofSize: 13, weight: .medium)
        status.usesSingleLineMode = false
        status.maximumNumberOfLines = 2
        status.lineBreakMode = .byWordWrapping
        status.setAccessibilityIdentifier("quick.result")
        progress.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        progress.textColor = .secondaryLabelColor
        progress.alignment = rtl ? .left : .right
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        spinner.isIndeterminate = true
        hint.font = .systemFont(ofSize: 12)
        hint.textColor = .secondaryLabelColor
        hint.lineBreakMode = .byTruncatingTail
        hint.stringValue = L10n.t("quick.hint")
        hint.toolTip = hint.stringValue
        for field in [status, hint, title, practiceTitle] {
            field.alignment = rtl ? .right : .left
        }
        practice.wantsLayer = true
        practice.layer?.cornerRadius = 12
        targetRing.wantsLayer = true
        targetRing.layer?.cornerRadius = 18
        targetRing.layer?.borderWidth = 2
        targetRing.isHidden = true
        targetRing.setAccessibilityElement(false)
        practice.addSubview(targetRing)
        for view in [practiceTitle, count, add, reset] as [NSView] { practice.addSubview(view) }
        practiceTitle.stringValue = L10n.t("quick.practice")
        practiceTitle.font = .systemFont(ofSize: 13, weight: .medium)
        practiceTitle.textColor = .secondaryLabelColor
        practiceTitle.lineBreakMode = .byTruncatingTail
        count.font = .monospacedDigitSystemFont(ofSize: 23, weight: .semibold)
        count.alignment = .center
        count.setAccessibilityIdentifier("quick.count")
        choices.isHidden = true
        for (index, option) in suggestions.enumerated() {
            option.tag = index
            option.bezelStyle = .rounded
            option.controlSize = .large
            option.lineBreakMode = .byTruncatingTail
            option.setAccessibilityIdentifier("quick.suggestion.\(index)")
            choices.addSubview(option)
        }
        more.controlSize = .large
        more.setAccessibilityIdentifier("quick.more")
        more.setAccessibilityLabel(L10n.t("quick.more"))
        choices.addSubview(more)
        for (button, key) in [(add, "quick.add"), (reset, "quick.reset"), (stop, "quick.stop"),
                              (confirm, "quick.confirm"), (next, "quick.next"),
                              (pauseWriting, "codex.pauseWriting"), (resumeWriting, "codex.continueWriting"),
                              (save, "codex.save"), (newTask, "codex.clear")] {
            styleAction(button, key: key)
        }
        setWritingControls(.hidden)
        setSample(false)
        showStatus(L10n.t("quick.ready"))
        setActions(busy: false, review: false, hasNext: false, canStop: false)
        updateColors()
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    private func updateColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.borderColor = NSColor.separatorColor.cgColor
            for surface in [prompt, submitted] {
                surface.layer?.backgroundColor = NSColor.textBackgroundColor.withAlphaComponent(0.92).cgColor
                surface.layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.57).cgColor
            }
            practice.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.08).cgColor
            targetRing.layer?.borderColor = NSColor.systemTeal.cgColor
            targetRing.layer?.backgroundColor = NSColor.systemTeal.withAlphaComponent(0.17).cgColor
            for button in [confirm, next] {
                button.layer?.backgroundColor = NSColor(srgbRed: 0.04, green: 0.35, blue: 0.81, alpha: 1).cgColor
            }
        }
    }

    func markPracticeButton(_ button: NSButton?) {
        markedButton = button
        targetRing.isHidden = button == nil
        needsLayout = true
    }

    /// The sample counter is driven internally. During a plan its manual
    /// buttons must remain locked, with their original, distinct meanings.
    /// A collapsed window can still own this view hierarchy.
    func practiceControl(named label: String, marked: Bool) -> NSButton? {
        guard sample, mode.selectedSegment == 1, windows.indexOfSelectedItem == 1,
              !practice.isHiddenOrHasHiddenAncestor,
              add.title.utf8.elementsEqual(L10n.t("quick.add").utf8),
              reset.title.utf8.elementsEqual(L10n.t("quick.reset").utf8),
              [add, reset].allSatisfy({ $0.superview === practice && !$0.isHidden && !$0.isEnabled })
        else { return nil }
        let matches = [add, reset].filter { $0.title.utf8.elementsEqual(label.utf8) }
        guard matches.count == 1, let button = matches.first,
              !marked || (markedButton === button && !targetRing.isHidden && targetRing.superview === practice)
        else { return nil }
        return button
    }

    func setSuggestions(_ labels: [String]) {
        choices.isHidden = labels.isEmpty
        for (index, option) in suggestions.enumerated() {
            option.isHidden = index >= labels.count
            option.title = option.isHidden ? "" : labels[index]
            option.toolTip = option.isHidden ? nil : option.title
        }
        more.removeAllItems()
        more.isHidden = labels.count <= suggestions.count
        if !more.isHidden {
            more.addItem(withTitle: L10n.t("quick.more"))
            for index in suggestions.count..<labels.count {
                let item = NSMenuItem(title: labels[index], action: nil, keyEquivalent: "")
                item.tag = index
                more.menu?.addItem(item)
            }
        }
        needsLayout = true
    }

    private func imageButton(_ button: NSButton, _ symbol: String, _ key: String, size: CGFloat = 14) {
        let name = L10n.t(key)
        button.isBordered = false
        button.imagePosition = .imageOnly
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: name)?
            .withSymbolConfiguration(.init(pointSize: size, weight: .medium))
        button.toolTip = name
        button.setAccessibilityLabel(name)
        button.contentTintColor = .secondaryLabelColor
    }

    func setSample(_ enabled: Bool) {
        sample = enabled
        practice.isHidden = !enabled
        ocr.isHidden = enabled
        input.placeholderString = enabled ? L10n.t("quick.example") : L10n.t("quick.placeholder")
        needsLayout = true
    }

    // AppKit moves the placeholder to its attributed representation once
    // layout adjusts the font. Keep measuring the displayed text on resize.
    var displayedPlaceholder: String? {
        input.placeholderString ?? input.placeholderAttributedString?.string
    }

    /// Renew the physical button even when both built-in destinations
    /// have an empty field. A queued mouse-up belongs to the old target.
    func bindPanelPhrase(_ offered: Bool) {
        if offered {
            panelPhrase = replaceAction(panelPhrase, key: "codex.oncePanel")
            panelPhrase.controlSize = .small
            panelPhrase.imagePosition = .imageLeading
            panelPhrase.image = NSImage(systemSymbolName: "pip.enter", accessibilityDescription: nil)
            panelPhrase.setAccessibilityIdentifier("quick.oncePanel")
            panelPhrase.toolTip = L10n.f("codex.onceHint", L10n.t("codex.phrase"))
            panelPhrase.setAccessibilityHelp(panelPhrase.toolTip)
        }
        panelPhrase.isEnabled = offered
        panelPhrase.isHidden = !offered
        needsLayout = true
    }

    /// This offer belongs to one reviewed version. Changing a selection,
    /// even briefly, invalidates the old physical button.
    func bindFullPhrase(_ offered: Bool) {
        fullPhraseAvailable = offered
        updateFullPhrase(renew: offered)
    }

    private func updateFullPhrase(renew: Bool = false) {
        let show = fullPhraseAvailable && !waitingForPhrase && !versions.isHidden &&
            !copyVersion.isHidden && copyVersion.isEnabled && reviewRevision == nil &&
            taskCard.hasSingleDocumentCaret
        guard renew || fullPhrase.isHidden == show || fullPhrase.isEnabled != show else { return }
        if show {
            fullPhrase = replaceAction(fullPhrase, key: "codex.fullPhrase")
            fullPhrase.controlSize = .small
            fullPhrase.imagePosition = .imageLeading
            fullPhrase.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: nil)
            fullPhrase.setAccessibilityIdentifier("quick.fullPhrase")
            fullPhrase.setAccessibilityLabel(fullPhrase.title)
            fullPhrase.toolTip = L10n.t("codex.fullPhraseHint")
            fullPhrase.setAccessibilityHelp(fullPhrase.toolTip)
        }
        fullPhrase.isEnabled = show
        fullPhrase.isHidden = !show
        needsLayout = true
    }

    func offerFullProgress(itemized: Bool) {
        guard waitingForPhrase, !versions.isHidden, !versionNotice.isHiddenOrHasHiddenAncestor,
              !excerptProgressHint, fullProgressHint == nil,
              [L10n.t("codex.sourceNotice"), L10n.t("codex.reviseNotice")].contains(versionNotice.stringValue)
        else { return }
        let text = L10n.t(itemized ? "codex.fullStepsNotice" : "codex.fullNotice")
        fullProgressHint = (text, versionNotice.stringValue)
        versionNotice.stringValue = text
        versionNotice.toolTip = text
        submit.toolTip = text
        setAutomaticProgressHint(true)
    }

    func setExampleAction(_ enabled: Bool) {
        guard showsExampleAction != enabled else { return }
        showsExampleAction = enabled
        let codex = mode.selectedSegment == 1
        let key = enabled ? "codex.fillExample" : (codex ? "codex.start" : "quick.find")
        let symbol = enabled ? "text.badge.plus" : "arrow.up.circle.fill"
        imageButton(submit, symbol, key, size: enabled ? 22 : 28)
        submit.contentTintColor = .controlAccentColor
        if !enabled && codex {
            submit.toolTip = L10n.t(sample ? "codex.practiceHint" :
                (windows.indexOfSelectedItem == 0 ? "codex.draftHint" : "codex.windowHint"))
        }
        setAccessibilityStatus(accessibilityGranted)
        needsLayout = true
    }

    func configureTaskMode(codex: Bool, draft: Bool, practice: Bool) {
        setExampleAction(false)
        mode.selectedSegment = codex ? 1 : 0
        setSample(practice)
        if codex {
            ocr.isHidden = true
            input.placeholderString = L10n.t(draft ? "codex.draftExample" :
                                              (practice ? "codex.practiceExample" : "codex.windowExample"))
        }
        setAccessibilityStatus(nil)
        submit.toolTip = codex ? (draft ? L10n.t("codex.draftHint") :
            L10n.t(practice ? "codex.practiceHint" : "codex.windowHint")) : L10n.t("quick.find")
        submit.setAccessibilityLabel(L10n.t(codex ? "codex.start" : "quick.find"))
        input.setAccessibilityLabel(codex ? input.placeholderString : L10n.t("quick.placeholder"))
        spoken.isHidden = !codex
        attach.isHidden = !codex || !draft || !versions.isHidden
        close.toolTip = L10n.t(codex ? "codex.collapse" : "quick.close")
        close.setAccessibilityLabel(close.toolTip)
        let label = L10n.t(codex ? "codex.approve" : "quick.confirm")
        confirm.attributedTitle = NSAttributedString(string: label, attributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: NSColor.white
        ])
        confirm.toolTip = label + "  ⌘↩"
        needsLayout = true
    }

    func setAccessibilityStatus(_ granted: Bool?) {
        accessibilityGranted = granted
        guard stop.isHidden, windows.isEnabled else { return }
        let codex = mode.selectedSegment == 1
        if !sample, granted == false, windows.indexOfSelectedItem >= (codex ? 2 : 1) {
            hint.stringValue = L10n.t("readiness.perm.accessibility.title") + " · " + L10n.t("codex.notGranted")
            hint.toolTip = L10n.t("quick.permission")
        } else {
            hint.stringValue = codex ? L10n.t("codex.taskHint") + "   ·   ⌘D " + L10n.t("codex.voice") : L10n.t("quick.hint")
            hint.toolTip = hint.stringValue
        }
    }

    @discardableResult
    func showTextIntake(_ visible: Bool) -> Bool {
        guard textIntake.isHidden == visible else { return false }
        textIntake.resetDrag()
        textIntake.isHidden = !visible
        needsLayout = true
        return true
    }

    func showSourceSheetHint(enteringText: Bool, reviewingImage: Bool = false) {
        let title = reviewingImage ? "codex.imageTitle" : "codex.enterTitle"
        showLocalSheetHint(enteringText ? title : "codex.openText")
    }

    func showLocalSheetHint(_ key: String) {
        spinner.stopAnimation(nil)
        icon.isHidden = false
        stop.isHidden = true
        hint.stringValue = L10n.t(key)
        hint.toolTip = hint.stringValue
        needsLayout = true
    }

    func showDraftHint() {
        hint.stringValue = "Esc " + L10n.t("codex.collapse")
        hint.toolTip = hint.stringValue
    }

    private func bindReview(_ history: QuickCodexDraft.History, locked: Bool) {
        let token = history.canReviewExcerpt && !locked ? history.revision : nil
        let selection = token == nil ? nil : history.selection
        guard token != reviewRevision || selection != reviewVersion else { return }
        reviewRevision = token
        reviewVersion = selection
        if token != nil {
            let old = compare
            let button = NSButton(title: L10n.t("codex.compare"), target: old.target, action: old.action)
            button.userInterfaceLayoutDirection = userInterfaceLayoutDirection
            button.bezelStyle = .rounded
            button.controlSize = .small
            button.imagePosition = .imageLeading
            button.image = NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: nil)
            button.setAccessibilityIdentifier("quick.compare")
            button.toolTip = L10n.t("codex.compareScope")
            button.setAccessibilityHelp(button.toolTip)
            button.isHidden = true
            button.isEnabled = false
            old.target = nil
            old.action = nil
            old.isEnabled = false
            replaceSubview(old, with: button)
            compare = button
        }
        updateExcerptAction()
    }

    func offersComparison(_ history: QuickCodexDraft.History) -> Bool {
        reviewRevision == history.revision && reviewVersion == history.selection && history.canReviewExcerpt &&
            !compare.isHiddenOrHasHiddenAncestor && compare.isEnabled
    }

    private func updateExcerptAction() {
        defer { updateFullPhrase() }
        let available = !waitingForPhrase && !versions.isHidden && copyVersion.isEnabled &&
            !copyVersion.isHidden && taskCard.selectedDocumentRange != nil
        let showReview = reviewRevision != nil && !waitingForPhrase && !versions.isHidden &&
            copyVersion.isEnabled && !copyVersion.isHidden && taskCard.selectedDocumentRange == nil
        if compare.isHidden == showReview || compare.isEnabled != showReview {
            compare.isHidden = !showReview
            compare.isEnabled = showReview
            needsLayout = true
        }
        let range = available ? taskCard.selectedDocumentRange : nil
        if excerptVoiceRange != range {
            excerptVoiceRange = range
            if range != nil {
                // A mouse-up from another selection cannot arm this one.
                let prior = excerptVoice
                let button = NSButton(title: L10n.t("codex.excerptVoice"), target: excerpt.target, action: excerpt.action)
                button.userInterfaceLayoutDirection = userInterfaceLayoutDirection
                button.bezelStyle = .rounded
                button.controlSize = .small
                button.imagePosition = .imageLeading
                button.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: nil)
                button.setAccessibilityIdentifier("quick.excerptVoice")
                button.setAccessibilityLabel(L10n.t("codex.excerptVoice"))
                button.toolTip = L10n.t("codex.excerptVoiceHint") + "  ⇧⌘D"
                button.setAccessibilityHelp(button.toolTip)
                excerptVoiceWidth = ceil(button.fittingSize.width) + 8
                prior.isEnabled = false
                prior.target = nil
                prior.action = nil
                replaceSubview(prior, with: button)
                excerptVoice = button
            }
            excerptVoice.isEnabled = range != nil
            excerptVoice.isHidden = range == nil
            needsLayout = true
        }
        guard excerpt.isHidden == available || excerpt.isEnabled != available else { return }
        excerpt.isEnabled = available
        excerpt.isHidden = !available
        needsLayout = true
    }

    private func setCopyAvailable(_ available: Bool) {
        copyFeedback?.cancel()
        copyFeedback = nil
        copyVersion.isHidden = !available
        copyVersion.isEnabled = available
        updateExcerptAction()
        imageButton(copyVersion, "doc.on.doc", "codex.copyVersion", size: 15)
    }

    func showCopyFeedback(success: Bool) {
        copyFeedback?.cancel()
        let key = success ? "codex.copied" : "codex.copyFailed"
        imageButton(copyVersion, success ? "checkmark.circle.fill" : "exclamationmark.circle", key, size: 16)
        copyVersion.contentTintColor = success ? .systemGreen : .systemOrange
        copyFeedback = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .milliseconds(1500)) } catch { return }
            guard let self, !Task.isCancelled, !self.copyVersion.isHidden else { return }
            self.setCopyAvailable(true)
        }
    }

    func matchesWritingStyle(_ style: QuickCodexDraft.WritingStyle?) -> Bool {
        guard let style else { return styleSummary.isHidden && styleSummary.stringValue.isEmpty }
        let expected = L10n.f("codex.styleSummary", style.text)
        return !styleSummary.isHiddenOrHasHiddenAncestor && styleSummary.stringValue.utf8.elementsEqual(expected.utf8)
    }

    func setDraftHistory(_ history: QuickCodexDraft.History, locked: Bool) {
        let style = history.writingStyle
        styleButton.isHidden = history.selection == nil
        styleButton.isEnabled = !styleButton.isHidden && !locked
        imageButton(styleButton, style == nil ? "pin" : "pin.fill", "codex.style", size: 18)
        styleButton.contentTintColor = style == nil ? .secondaryLabelColor : .controlAccentColor
        styleButton.setAccessibilityHelp(L10n.t("codex.styleScope"))
        styleButton.setAccessibilityValue(style != nil)
        styleSummary.stringValue = style.map { L10n.f("codex.styleSummary", $0.text) } ?? ""
        styleSummary.toolTip = style == nil ? nil : styleSummary.stringValue
        styleSummary.isHidden = style == nil
        bindReview(history, locked: locked)
        setCopyAvailable(history.selection != nil && !locked)
        setWindowSearch(available: history.selection == nil && !locked, choosing: false)
        guard let selection = history.selection else {
            if !versions.isHidden {
                versions.removeAllItems()
                versions.isHidden = true
                windows.isHidden = false
                refresh.isHidden = false
                mode.isHidden = false
                title.isHidden = true
                title.stringValue = L10n.t("quick.title")
                versionNotice.isHidden = true
                versionNotice.stringValue = ""
                if mode.selectedSegment == 1 && windows.indexOfSelectedItem == 0 {
                    attach.isHidden = false
                    input.placeholderString = L10n.t("codex.draftExample")
                    input.setAccessibilityLabel(input.placeholderString)
                    submit.toolTip = L10n.t("codex.draftHint")
                }
            }
            return
        }

        let hasSource = history.versions.first?.source != nil
        let showingSource = history.showingOriginal
        let titles = history.versions.enumerated().map { index, version in
            if index == 0 && version.source != nil { return L10n.t("codex.source") }
            let progress = version.partialProgress.map { " · " + $0 } ?? ""
            return L10n.f("codex.version", hasSource ? index : index + 1) + progress + (version.saved ? "  ✓" : "")
        }
        if versions.itemTitles != titles {
            versions.removeAllItems()
            versions.addItems(withTitles: titles)
        }
        versions.selectItem(at: selection)
        versions.isHidden = false
        updateExcerptAction()
        attach.isHidden = true
        mode.isHidden = true
        title.stringValue = "Codex"
        title.isHidden = false
        versionNotice.isHidden = false
        let notice = showingSource ? "codex.sourceNotice" : "codex.reviseNotice"
        versionNotice.stringValue = L10n.t(history.hasRoom ? notice : "codex.versionLimit")
        versionNotice.toolTip = versionNotice.stringValue
        versions.isEnabled = !locked && titles.count > 1
        windows.isHidden = true
        refresh.isHidden = true
        let example = showingSource ? "codex.sourceExample" : "codex.reviseExample"
        input.placeholderString = L10n.t(history.hasRoom ? example : "codex.draft")
        input.setAccessibilityLabel(input.placeholderString)
        submit.toolTip = versionNotice.stringValue
        if !locked { showDraftHint() }
        needsLayout = true
    }

    /// The menu contains only slot numbers, counts and save state.
    /// A menu from a previous render must not address a different document.
    func setDraftSwitcher(slot: Int?, menu: NSMenu?) {
        draftMenu = menu
        documents.isHidden = slot == nil
        documents.isEnabled = menu != nil
        brand.isHidden = slot != nil
        title.isHidden = slot != nil || versions.isHidden
        if let slot {
            documents.title = " \(slot) ▾"
            documents.setAccessibilityValue(L10n.f("codex.slot", slot))
        } else {
            documents.title = ""
            documents.setAccessibilityValue(nil)
        }
        needsLayout = true
    }

    func setWindowSearch(available: Bool, choosing: Bool) {
        search.isEnabled = available
        search.isHidden = !available
        if choosing {
            spinner.stopAnimation(nil)
            stop.isHidden = true
            icon.isHidden = false
        }
        needsLayout = true
    }

    func setCompactAvailable(_ available: Bool) {
        compact.isHidden = !available
        compact.isEnabled = available
        refresh.isHidden = available || !versions.isHidden
        needsLayout = true
    }

    // A locale-aware formatter can inject Unicode direction isolates
    // around Arabic substitutions. Build only this trusted command sample
    // without those controls. User input always keeps the strict checks.
    static var spokenStepExample: String {
        String(format: L10n.t("codex.stepExample"), L10n.t("codex.itemize"), L10n.t("codex.phrase"))
    }

    func offerSpokenSteps() {
        guard waitingForPhrase, !itemize.isHidden, itemize.state == .off, versions.isHidden,
              mode.selectedSegment == 1, windows.indexOfSelectedItem == 0 else { return }
        showingStepExample = true
        let example = Self.spokenStepExample
        input.placeholderString = example
        input.setAccessibilityLabel(example)
        spoken.toolTip = example + "\n" + L10n.t("codex.itemizeHint") + "  ⌘D"
        needsLayout = true
    }

    var showsAutomaticProgressHint: Bool {
        guard waitingForPhrase, automaticProgressHint else { return false }
        if let fullProgressHint {
            return !versionNotice.isHiddenOrHasHiddenAncestor &&
                versionNotice.stringValue == fullProgressHint.current &&
                versionNotice.intrinsicContentSize.width <= versionNotice.frame.width + 1
        }
        if excerptProgressHint {
            return !versionNotice.isHiddenOrHasHiddenAncestor &&
                versionNotice.stringValue == L10n.t("codex.excerptNotice") &&
                versionNotice.intrinsicContentSize.width <= versionNotice.frame.width + 1
        }
        return !hint.isHiddenOrHasHiddenAncestor && hint.stringValue == L10n.t("codex.autoCompactCue") &&
            hint.intrinsicContentSize.width <= hint.frame.width + 1
    }

    /// Unsaved passages also show Save As, New Task and the step option.
    /// Give the upload scope and floating cue the full-width notice line.
    static var spokenExcerptExample: String {
        String(format: L10n.t("codex.excerptExample"), L10n.t("codex.phrase"))
    }

    func offerExcerptProgress() {
        guard waitingForPhrase, !versions.isHidden, !versionNotice.isHiddenOrHasHiddenAncestor,
              versionNotice.stringValue == L10n.t("codex.sourceNotice") else { return }
        excerptProgressHint = true
        input.placeholderString = Self.spokenExcerptExample
        input.setAccessibilityLabel(Self.spokenExcerptExample)
        versionNotice.stringValue = L10n.t("codex.excerptNotice")
        submit.toolTip = versionNotice.stringValue
        versionNotice.toolTip = versionNotice.stringValue
        setAutomaticProgressHint(true)
    }

    func setAutomaticProgressHint(_ enabled: Bool) {
        automaticProgressHint = waitingForPhrase && enabled
        if !automaticProgressHint, let notice = fullProgressHint {
            fullProgressHint = nil
            if versionNotice.stringValue == notice.current {
                versionNotice.stringValue = notice.previous
                versionNotice.toolTip = notice.previous
                submit.toolTip = notice.previous
            }
        }
        if !automaticProgressHint, excerptProgressHint {
            excerptProgressHint = false
            if displayedPlaceholder == Self.spokenExcerptExample {
                input.placeholderString = L10n.t("codex.sourceExample")
                input.setAccessibilityLabel(input.placeholderString)
            }
            if versionNotice.stringValue == L10n.t("codex.excerptNotice") {
                versionNotice.stringValue = L10n.t("codex.sourceNotice")
                submit.toolTip = versionNotice.stringValue
                versionNotice.toolTip = versionNotice.stringValue
            }
        }
        needsLayout = true
    }

    func setSpokenSubmission(_ active: Bool) {
        if active {
            setExampleAction(false)
            bindPanelPhrase(false)
        }
        waitingForPhrase = active
        updateExcerptAction()
        if !active { setAutomaticProgressHint(false) }
        if !active {
            if showingStepExample, mode.selectedSegment == 1, versions.isHidden, windows.indexOfSelectedItem == 0 {
                input.placeholderString = L10n.t("codex.draftExample")
                input.setAccessibilityLabel(input.placeholderString)
            }
            showingStepExample = false
            setAccessibilityStatus(accessibilityGranted)
        }
        needsLayout = true
        imageButton(spoken, active ? "waveform.circle.fill" : "waveform.circle", "codex.voice", size: 23)
        spoken.contentTintColor = active ? .controlAccentColor : .secondaryLabelColor
        spoken.setAccessibilityValue(active)
        spoken.toolTip = L10n.t("codex.voice") + "  ⌘D"
    }

    func showStatus(_ text: String, symbol: String = "scope", color: NSColor = .controlAccentColor) {
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        icon.contentTintColor = color
        status.stringValue = text
        status.toolTip = text
        status.setAccessibilityValue(text)
        needsLayout = true
    }

    func showSubmittedRequest(_ value: String?) {
        submitted.display(value)
        prompt.isHidden = !submitted.isHidden
        needsLayout = true
    }

    /// The same button survives progress and timer refreshes. Detach
    /// it on a new offer, including a new step of the same task.
    func bindTaskControls(_ current: TaskControls) {
        let prior = taskControls
        guard current != prior else { return }
        taskControls = current
        if prior.confirm != current.confirm {
            revokeApprovalProgress()
            if current.confirm?.review != nil, current.stop != nil, mode.selectedSegment == 1,
               windows.indexOfSelectedItem >= 2, !sample {
                let button = NSButton(checkboxWithTitle: L10n.t("codex.afterApproval"), target: nil, action: nil)
                button.userInterfaceLayoutDirection = userInterfaceLayoutDirection
                button.controlSize = .small
                button.font = .systemFont(ofSize: 12)
                button.state = .off
                button.toolTip = L10n.t("codex.afterApprovalHint")
                button.setAccessibilityHelp(button.toolTip)
                button.setAccessibilityIdentifier("quick.afterApproval")
                approvalProgress = button
                addSubview(button)
                needsLayout = true
            }
        }
        if current.stop != nil, prior.stop != current.stop {
            buttons.stop = replaceAction(stop, key: "quick.stop")
        }
        if current.confirm != nil, prior.confirm != current.confirm {
            buttons.confirm = replaceAction(confirm, key: "quick.confirm")
        }
        if current.next != nil, prior.next != current.next {
            buttons.next = replaceAction(next, key: "quick.next")
        }
        if current.pause != nil, prior.pause != current.pause {
            buttons.pause = replaceAction(pauseWriting, key: "codex.pauseWriting")
        }
        if current.resume != nil, prior.resume != current.resume {
            buttons.resume = replaceAction(resumeWriting, key: "codex.continueWriting")
        }
    }

    /// A presentation choice, never an action. A new review starts unchecked
    /// even if it has the same text and belongs to the same window.
    func revokeApprovalProgress() {
        guard let old = approvalProgress else { return }
        old.isEnabled = false
        old.state = .off
        old.removeFromSuperview()
        approvalProgress = nil
        needsLayout = true
    }

    var wantsApprovalProgress: Bool {
        guard let button = approvalProgress, button.superview === self, button.window === window,
              !button.isHiddenOrHasHiddenAncestor, button.isEnabled, button.state == .on,
              button.title == L10n.t("codex.afterApproval"), !button.bounds.isEmpty,
              button.visibleRect.contains(button.bounds), bounds.contains(button.frame),
              button.fittingSize.width <= button.bounds.width, !button.frame.intersects(confirm.frame),
              !button.frame.intersects(stop.frame), taskControls.confirm?.review != nil else { return false }
        return true
    }

    private func replaceAction(_ old: NSButton, key: String) -> NSButton {
        let button = NSButton(frame: old.frame)
        button.userInterfaceLayoutDirection = userInterfaceLayoutDirection
        button.target = old.target
        button.action = old.action
        button.isHidden = old.isHidden
        button.isEnabled = old.isEnabled
        styleAction(button, key: key)
        button.frame = old.frame
        old.isEnabled = false
        old.target = nil
        old.action = nil
        replaceSubview(old, with: button)
        needsLayout = true
        return button
    }

    private func styleAction(_ button: NSButton, key: String) {
        let label = L10n.t(key == "quick.confirm" && mode.selectedSegment == 1 ? "codex.approve" : key)
        button.title = label
        button.bezelStyle = .rounded
        button.controlSize = .large
        button.setAccessibilityIdentifier(key)
        button.sizeToFit()
        switch key {
        case "codex.pauseWriting":
            button.image = NSImage(systemSymbolName: "pause.fill", accessibilityDescription: nil)
            button.imagePosition = .imageLeading
            button.toolTip = L10n.t("codex.pausing")
            button.setAccessibilityHelp(button.toolTip)
        case "codex.continueWriting":
            button.toolTip = label + "  ↩"
            button.setAccessibilityHelp(L10n.t("codex.paused"))
        case "quick.stop":
            button.image = NSImage(systemSymbolName: "stop.fill", accessibilityDescription: nil)
            button.imagePosition = .imageLeading
            button.contentTintColor = .systemRed
        case "quick.confirm", "quick.next":
            button.isBordered = false
            button.wantsLayer = true
            button.layer?.cornerRadius = 15
            button.layer?.backgroundColor = NSColor(srgbRed: 0.04, green: 0.35, blue: 0.81, alpha: 1).cgColor
            button.attributedTitle = NSAttributedString(string: label, attributes: [
                .font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: NSColor.white
            ])
            if key == "quick.confirm" {
                button.keyEquivalent = "\r"
                button.keyEquivalentModifierMask = [.command]
                button.toolTip = label + "  ⌘↩"
            }
        default: break
        }
    }

    /// The optional instruction has its own field. The original request
    /// stays locked and remains the identity check for the running task.
    func setWritingControls(_ state: WritingControls) {
        let editing = state == .pausing || state == .paused
        pauseWriting.isHidden = state != .available
        pauseWriting.isEnabled = state == .available
        resumeWriting.isHidden = !editing
        resumeWriting.isEnabled = editing
        if !editing && !guidance.isHidden {
            guidance.abortEditing()
            guidance.stringValue = ""
        }
        guidance.isHidden = !editing
        guidance.isEditable = editing
        guidanceVoice.isHidden = state != .paused
        guidanceVoice.isEnabled = state == .paused
        hint.isHidden = editing
        if state == .paused {
            spinner.stopAnimation(nil)
            icon.isHidden = false
        }
        needsLayout = true
    }

    func setGuidanceVoice(_ armed: Bool) {
        imageButton(guidanceVoice, armed ? "waveform.circle.fill" : "waveform.circle",
                    "codex.guidanceVoice", size: 23)
        let tint: NSColor = armed ? .controlAccentColor : .secondaryLabelColor
        guidanceVoice.attributedTitle = NSAttributedString(string: "⌘D", attributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: tint, .baselineOffset: 3
        ])
        guidanceVoice.imagePosition = .imageLeading
        guidanceVoice.contentTintColor = tint
        guidanceVoice.setAccessibilityValue(armed)
        guidanceVoice.toolTip = L10n.t("codex.guidanceVoice") + "  ⌘D"
        guidanceVoice.setAccessibilityHelp(L10n.f("codex.guidanceArmed", L10n.t("codex.resumePhrase")))
    }

    func setActions(busy: Bool, review: Bool, hasNext: Bool, canStop: Bool) {
        setWindowSearch(available: !busy && !canStop && versions.isHidden, choosing: false)
        if mode.selectedSegment == 1 && busy {
            let approval = review ? "⌘↩ " + L10n.t("codex.approve") + "   ·   " : ""
            hint.stringValue = approval + "Esc " + L10n.t("quick.stop")
            hint.toolTip = hint.stringValue
        }
        if busy && !review { spinner.startAnimation(nil) } else { spinner.stopAnimation(nil) }
        icon.isHidden = busy && !review
        mode.isEnabled = !busy
        add.isEnabled = !busy
        reset.isEnabled = !busy
        spoken.isEnabled = !busy
        attach.isEnabled = !busy
        submit.isEnabled = !busy
        windows.isEnabled = !busy
        refresh.isEnabled = !busy
        ocr.isEnabled = !busy
        confirm.isHidden = !review
        confirm.isEnabled = review
        next.isHidden = !hasNext
        stop.isHidden = !canStop
        setAccessibilityStatus(accessibilityGranted)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let w = bounds.width
        func place(_ view: NSView, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) {
            let parent = view.superview?.bounds ?? bounds
            let left = rtl ? parent.width - x - width : x
            let top = view.superview?.isFlipped == true ? y : parent.height - y - height
            view.frame = CGRect(x: left, y: top, width: max(0, width), height: height).integral
        }
        // The document switcher replaces the icon and starts at y = 11.
        // Keep the grip reachable in both modes, above every control.
        place(grip, 28, 0, w - 56, 11)
        place(brand, 16, 14, 26, 26)
        let right = ocr.isHidden ? w - 78 : w - 147
        place(documents, 13, 11, 65, 32)
        let start: CGFloat = documents.isHidden ? 47 : 83
        let pickerRight = right - (search.isHidden ? 0 : 30)
        let label = (windows.titleOfSelectedItem ?? L10n.t("codex.draft")) as NSString
        let labelWidth = min(146, ceil(label.size(withAttributes: [.font: windows.font ?? NSFont.systemFont(ofSize: 13)]).width) + 52)
        let gap: CGFloat = documents.isHidden ? 8 : 5
        let full = fullModeWidth
        let abbreviate = versions.isHidden && localIcon != nil && full + labelWidth + gap > pickerRight - start
        if abbreviate != abbreviatedMode {
            abbreviatedMode = abbreviate
            mode.setLabel(abbreviate ? "" : L10n.t("codex.local"), forSegment: 0)
            mode.setImage(abbreviate ? localIcon : nil, forSegment: 0)
        }
        let compactWidth = min(110, max(88, pickerRight - start - labelWidth - gap))
        let modeWidth = min(pickerRight - start - 99, abbreviate ? compactWidth : full)
        place(mode, start, 13, modeWidth, 28)
        place(windows, start + gap + modeWidth, 14, pickerRight - start - gap - modeWidth, 27)
        place(search, pickerRight + 2, 14, 26, 26)
        place(title, 51, 17, 60, 22)
        let actionSlot = !copyVersion.isHidden || !compact.isHidden
        let versionStart: CGFloat = documents.isHidden ? 114 : 83
        place(versions, versionStart, 14, w - versionStart - (actionSlot ? 84 : 50), 27)
        place(compact, w - 76, 14, 28, 26)
        place(copyVersion, w - 76, 14, 28, 26)
        let offset = (versions.isHidden ? 0 : Self.versionNoticeHeight) + (styleSummary.isHidden ? 0 : Self.versionNoticeHeight)
        place(versionNotice, 20, 111, w - 40, 18)
        place(styleSummary, 20, 111 + Self.versionNoticeHeight, w - 40, 18)
        place(refresh, right + 2, 14, 24, 26)
        place(ocr, w - 113, 15, 66, 25)
        place(close, w - 42, 14, 28, 26)
        place(prompt, 16, 51, w - 32, 54)
        place(submitted, 16, 51, w - 32, 54)
        let accessories: CGFloat = spoken.isHidden ? 68 : (attach.isHidden && styleButton.isHidden ? 102 : 138)
        place(input, 15, 14, prompt.bounds.width - accessories, 27)
        place(attach, prompt.bounds.width - 117, 8, 34, 38)
        place(styleButton, prompt.bounds.width - 117, 8, 34, 38)
        place(spoken, prompt.bounds.width - 81, 8, 34, 38)
        if let text = displayedPlaceholder, !text.isEmpty {
            let font = NSFont.systemFont(ofSize: 19)
            let measure = (text as NSString).size(withAttributes: [.font: font]).width
            let pointSize = min(19, max(13, floor(19 * (input.bounds.width - 9) / max(1, measure))))
            let placeholder = input.placeholderAttributedString
            let placeholderSize = placeholder.flatMap { item -> CGFloat? in
                guard item.length > 0 else { return nil }
                return (item.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)?.pointSize
            }
            if placeholderSize != pointSize {
                input.placeholderAttributedString = NSAttributedString(string: text, attributes: [
                    .font: NSFont.systemFont(ofSize: pointSize), .foregroundColor: NSColor.placeholderTextColor
                ])
            }
        }
        place(submit, prompt.bounds.width - 47, 6, 42, 42)
        place(icon, 20, 122 + offset, 19, 19)
        place(spinner, 21, 123 + offset, 17, 17)
        let progressWidth: CGFloat = progress.stringValue.isEmpty ? 0 : min(112, max(60, ceil(progress.intrinsicContentSize.width) + 6))
        let excerptWidth: CGFloat = excerpt.isHidden ? 0 : ceil(excerpt.fittingSize.width) + 8
        let remaining = w - 69 - progressWidth - excerptWidth - 12 - 150
        let shortVoice = excerptVoiceWidth > remaining
        let voiceWidth = excerptVoice.isHidden ? 0 : (shortVoice ? 36 : excerptVoiceWidth)
        let position: NSControl.ImagePosition = shortVoice ? .imageOnly : .imageLeading
        if excerptVoice.imagePosition != position { excerptVoice.imagePosition = position }
        let extra = excerptWidth > 0 ? excerptWidth + 6 : 0
        let voiceExtra = voiceWidth > 0 ? voiceWidth + 6 : 0
        let compareWidth = compare.isHidden ? 0 : ceil(compare.fittingSize.width) + 8
        let compareExtra = compareWidth > 0 ? compareWidth + 6 : 0
        let phrase = fullPhrase.isHidden ? panelPhrase : fullPhrase
        let phraseWidth = phrase.isHidden ? 0 : ceil(phrase.fittingSize.width) + 8
        let phraseExtra = phraseWidth > 0 ? phraseWidth + 6 : 0
        let statusWidth = max(1, w - 69 - progressWidth - extra - voiceExtra - compareExtra - phraseExtra)
        place(phrase, w - 18 - progressWidth - phraseExtra, 117 + offset, phraseWidth, 28)
        place(compare, w - 18 - progressWidth - compareExtra, 117 + offset, compareWidth, 28)
        place(excerpt, w - 18 - progressWidth - extra - voiceExtra, 117 + offset, excerptWidth, 28)
        place(excerptVoice, w - 18 - progressWidth - voiceExtra, 117 + offset, voiceWidth, 28)
        // Keep the full explanation as the accessibility value and tooltip.
        // Fit the same scope and limits on two lines beside the new button.
        if status.toolTip == L10n.t("codex.itemizeHint") {
            let compact = !fullPhrase.isHidden && statusWidth < 352
            let notice = L10n.t(compact ? "codex.fullItemHint" : "codex.itemizeHint")
            if status.stringValue != notice { status.stringValue = notice }
        }
        let statusHeight = min(38, max(18, ceil(status.sizeThatFits(.init(width: statusWidth, height: 38)).height)))
        place(status, 47, 131 + offset - ceil(statusHeight / 2), statusWidth, statusHeight)
        place(progress, w - 20 - progressWidth, 123 + offset, progressWidth, 20)
        place(practice, 16, 158, w - 32, 59)
        place(choices, 16, 155, w - 32, 44)
        let moreWidth = more.isHidden ? 0 : min(154, max(90, more.fittingSize.width + 4))
        let visibleOptions = suggestions.filter { !$0.isHidden }
        let optionCount = CGFloat(max(1, visibleOptions.count))
        let optionWidth = floor((choices.bounds.width - moreWidth) / optionCount)
        for (i, option) in visibleOptions.enumerated() {
            place(option, CGFloat(i) * optionWidth, 2, optionWidth - 5, 38)
        }
        place(more, choices.bounds.width - moreWidth, 2, moreWidth, 38)
        let resetWidth = min(140, max(86, reset.fittingSize.width + 12))
        let addWidth = min(140, max(86, add.fittingSize.width + 12))
        // Share only the extra button padding with a longer localized
        // title. Keep space for the full four-digit counter.
        let needed = ceil(practiceTitle.cell?.cellSize.width ?? practiceTitle.intrinsicContentSize.width) + 2
        let available = practice.bounds.width - resetWidth - addWidth - 111
        let inset = min(12, max(0, ceil((needed - available) / 2)))
        let countX = practice.bounds.width - resetWidth - addWidth + 2 * inset - 95
        place(practiceTitle, 14, 20, countX - 16, 20)
        place(count, countX, 14, 74, 32)
        place(add, countX + 79, 11, addWidth - inset, 38)
        place(reset, countX + addWidth - inset + 84, 11, resetWidth - inset, 38)
        if let markedButton { targetRing.frame = markedButton.frame.insetBy(dx: -2, dy: 1) }
        place(textIntake, 16, 155, w - 32, 44)
        place(taskCard, 16, sample ? 222 : 155 + offset, w - 32, taskCard.preferredHeight)
        let footer = bounds.height - 50
        var trailing = w - 14
        for button in [confirm, next, save, newTask, stop, pauseWriting, resumeWriting] where !button.isHidden {
            let primary = button === confirm || button === next
            let size = min(190, max(85, button.fittingSize.width + (primary ? 24 : 10)))
            trailing -= size
            place(button, trailing, footer + (primary ? 4 : 0), size, primary ? 30 : 38)
            trailing -= 4
        }
        if !itemize.isHidden {
            let size = ceil(itemize.fittingSize.width) + 4
            trailing -= size + 5
            place(itemize, trailing, footer + 7, size, 25)
            trailing -= 5
        }
        var hintStart: CGFloat = 20
        if let button = approvalProgress {
            let size = ceil(button.fittingSize.width) + 4
            button.isHidden = confirm.isHidden || stop.isHidden || size > trailing - 22
            if !button.isHidden {
                place(button, hintStart, footer + 7, size, 25)
                hintStart += size + 8
            }
        }
        let hintWidth = max(0, trailing - hintStart - 2)
        if approvalProgress != nil && !confirm.isHidden {
            let full = "⌘↩ " + L10n.t("codex.approve") + "   ·   Esc " + L10n.t("quick.stop")
            let text = [full, "⌘↩  ·  Esc", "Esc"].first {
                ($0 as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 12)]).width + 6 <= hintWidth
            } ?? ""
            if hint.stringValue != text { hint.stringValue = text }
            hint.toolTip = full
        } else if waitingForPhrase {
            let cancel = "Esc " + L10n.t("codex.cancelPhrase")
            let label = automaticProgressHint && !excerptProgressHint && fullProgressHint == nil ? L10n.t("codex.autoCompactCue") : cancel
            let value = [label, cancel].first {
                ($0 as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 12)]).width + 4 <= hintWidth
            } ?? "Esc"
            if hint.stringValue != value { hint.stringValue = value }
            hint.toolTip = label
        } else if showsExampleAction || (!itemize.isHidden && versions.isHidden) {
            let short = L10n.t(showsExampleAction ? "codex.exampleShortcut" : "codex.taskHint") + "  ·  ⌘D"
            let full = short + " " + L10n.t("codex.voice")
            let fits = (full as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 12)]).width + 6 <= hintWidth
            let label = fits ? full : short
            if hint.stringValue != label { hint.stringValue = label }
            hint.toolTip = full
        } else if !versions.isHidden && stop.isHidden && styleButton.isEnabled {
            let text = "Esc " + L10n.t("codex.collapse")
            let fits = (text as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 12)]).width + 8 <= hintWidth
            let label = fits ? text : (hintWidth >= 30 ? "Esc" : "")
            if hint.stringValue != label { hint.stringValue = label }
        }
        place(hint, hintStart, footer + 10, hintWidth, 20)
        if !guidanceVoice.isHidden {
            let width = max(56, ceil(guidanceVoice.fittingSize.width) + 4)
            trailing -= width
            place(guidanceVoice, trailing, footer + 1, width, 36)
            trailing -= 3
        }
        place(guidance, 16, footer + 3, trailing - 22, 32)
    }
}
