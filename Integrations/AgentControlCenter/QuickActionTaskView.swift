import AppKit

/// The review card and the plain-text draft share one slot in the palette.
@MainActor
final class QuickActionTaskView: NSView {
    private static let rowHeight: CGFloat = 36
    private static let inset: CGFloat = 6
    private static let labelLeading: CGFloat = 42
    private static let labelTrailing: CGFloat = 38

    private enum State {
        case pending, active, sent, done

        var symbol: String {
            switch self {
            case .pending: "circle"
            case .active: "play.circle.fill"
            case .sent: "paperplane.fill"
            case .done: "checkmark.circle.fill"
            }
        }

        var color: NSColor {
            switch self {
            case .pending: .tertiaryLabelColor
            case .active: .controlAccentColor
            case .sent: .systemBlue
            case .done: .systemGreen
            }
        }
    }

    @MainActor
    private final class Row {
        let number = NSTextField(labelWithString: "")
        let title = NSTextField(labelWithString: "")
        let icon = NSImageView()
        var state = State.pending

        init(index: Int) {
            number.stringValue = String(index + 1)
            number.font = .monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
            number.alignment = .center
            number.setAccessibilityElement(false)
            title.font = .systemFont(ofSize: 13, weight: .medium)
            title.usesSingleLineMode = true
            title.lineBreakMode = .byTruncatingTail
            title.setAccessibilityIdentifier("quick.step.\(index)")
            icon.setAccessibilityElement(false)
            icon.symbolConfiguration = .init(pointSize: 15, weight: .medium)
        }
    }

    private let rows = (0..<6).map { Row(index: $0) }
    private let scroll = NSScrollView()
    private let document = NSTextView(frame: NSRect(x: 0, y: 0, width: 398, height: 212))
    private var count = 0
    private var planWindow: PlanWindow?
    private var planWindowHeight: CGFloat { planWindow == nil ? 0 : 46 }
    var onDocumentSelectionChange: (() -> Void)?
    override var isFlipped: Bool { true }

    var preferredHeight: CGFloat {
        if count == 0 { return scroll.isHidden ? 0 : 224 }
        return planWindowHeight + Self.inset * 2 + Self.rowHeight * CGFloat(count) + (scroll.isHidden ? 0 : 168)
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        for row in rows {
            addSubview(row.number)
            addSubview(row.title)
            addSubview(row.icon)
        }
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        document.delegate = self
        document.isEditable = false
        document.isSelectable = true
        document.isRichText = false
        document.importsGraphics = false
        document.isAutomaticDataDetectionEnabled = false
        document.isAutomaticLinkDetectionEnabled = false
        document.drawsBackground = false
        document.font = .systemFont(ofSize: 14)
        document.textColor = .textColor
        document.textContainerInset = NSSize(width: 6, height: 7)
        document.isHorizontallyResizable = false
        document.isVerticallyResizable = true
        document.autoresizingMask = [.width]
        document.textContainer?.widthTracksTextView = true
        document.setAccessibilityIdentifier("quick.document")
        scroll.documentView = document
        addSubview(scroll)
        clear()
    }

    required init?(coder: NSCoder) { nil }

    /// Measure with the same single-line control and margins used in layout.
    /// A clipped title cannot be used for approval, even if it has a tooltip.
    func fits(_ lines: [String], width: CGFloat) -> Bool {
        guard width.isFinite, !lines.isEmpty, lines.count <= rows.count else { return false }
        let available = floor(width) - Self.labelLeading - Self.labelTrailing
        let probe = Row(index: 0).title
        return lines.allSatisfy { line in
            guard !line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  line.rangeOfCharacter(from: .newlines) == nil else { return false }
            probe.stringValue = line
            let size = probe.intrinsicContentSize
            return ceil(size.width) + 2 <= available && ceil(size.height) <= Self.rowHeight - 4
        }
    }

    func showPlanWindow(_ row: QuickActionPolicy.WindowChoice) {
        guard count > 0, scroll.isHidden, planWindow == nil else { return }
        let target = PlanWindow(row)
        planWindow = target
        addSubview(target.view)
        needsLayout = true
        needsDisplay = true
    }

    func matchesPlanWindow(_ row: QuickActionPolicy.WindowChoice, visible: Bool) -> Bool {
        guard count > 0, scroll.isHidden, let target = planWindow, target.view.superview === self,
              target.matches(row, visible: visible) else { return false }
        guard visible else { return true }
        return bounds.contains(target.view.frame) && rows.prefix(count).allSatisfy {
            $0.title.frame.minY >= target.view.frame.maxY
        }
    }

    func showsCompletePlan(_ lines: [String]) -> Bool {
        guard !isHiddenOrHasHiddenAncestor, scroll.isHidden, count == lines.count,
              fits(lines, width: bounds.width), visibleRect.contains(bounds) else { return false }
        return lines.enumerated().allSatisfy { index, line in
            let field = rows[index].title
            return !field.isHidden && !field.bounds.isEmpty && field.visibleRect.contains(field.bounds)
                && field.stringValue.utf16.elementsEqual(line.utf16)
        }
    }

    /// Check the local content after the interruptible delay. Unlike initial
    /// approval, execution can continue while the panel is ordered out.
    func matchesActivePlan(_ lines: [String], index: Int) -> Bool {
        guard !isHiddenOrHasHiddenAncestor, scroll.isHidden, count == lines.count,
              lines.indices.contains(index) else { return false }
        return lines.enumerated().allSatisfy { offset, line in
            let row = rows[offset]
            return !row.title.isHidden && !row.number.isHidden && !row.icon.isHidden &&
                row.title.stringValue.utf8.elementsEqual(line.utf8) &&
                row.number.stringValue == String(offset + 1) &&
                (row.state == .active) == (offset == index)
        }
    }

    func setSteps(_ lines: [String], completed: Int, active: Int?, dispatched: Bool,
                  pressed: Set<Int>? = nil) {
        clear()
        guard !lines.isEmpty, lines.count <= rows.count else { return }
        count = lines.count
        for (index, line) in lines.enumerated() {
            let row = rows[index]
            let sent = dispatched && (pressed?.contains(index) ?? true)
            row.state = index < completed ? (sent ? .sent : .done) : (index == active ? .active : .pending)
            row.title.stringValue = line
            row.title.textColor = row.state == .pending ? .secondaryLabelColor : .labelColor
            row.number.textColor = row.state == .active ? .controlAccentColor : .labelColor
            row.icon.image = NSImage(systemSymbolName: row.state.symbol, accessibilityDescription: nil)
            row.icon.contentTintColor = row.state.color
            // Keep the title as the native AX value. Read the number and
            // system-localized symbol description once, alongside that value.
            let state = row.icon.image?.accessibilityDescription.map { " · " + $0 } ?? ""
            row.title.setAccessibilityLabel(row.number.stringValue + state)
            row.number.isHidden = false
            row.title.isHidden = false
            row.icon.isHidden = false
        }
    }

    /// Writing progress is never a review for an external action. Keep the
    /// pending headings above the already verified plain-text prefix.
    func showWritingRun(_ run: QuickCodexDraft.WritingRun) {
        showWritingRun(run, paused: false)
    }

    func showWritingRun(_ run: QuickCodexDraft.WritingRun, paused: Bool) {
        setSteps(run.titles, completed: run.completed, active: run.finished || paused ? nil : run.completed, dispatched: false)
        for (index, title) in run.titles.enumerated() { rows[index].title.toolTip = title }
        guard let text = run.document else { return }
        scroll.isHidden = false
        document.string = text
        document.setSelectedRange(NSRange(location: 0, length: 0))
        needsLayout = true
    }

    func ownsVisibleText(_ editor: NSTextView) -> Bool {
        editor === document && scroll.superview === self && scroll.documentView === document &&
            document.enclosingScrollView === scroll && !document.isHiddenOrHasHiddenAncestor && !document.string.isEmpty
    }

    func showsDocument(_ value: String) -> Bool {
        count == 0 && ownsVisibleText(document) && document.string.utf8.elementsEqual(value.utf8)
    }

    func revealChange(_ range: NSRange) {
        guard ownsVisibleText(document), Range(range, in: document.string) != nil else { return }
        document.scrollRangeToVisible(NSRange(location: range.location, length: 0))
    }

    func showDocument(_ text: String) {
        clear()
        guard !text.isEmpty else { return }
        scroll.isHidden = false
        document.string = text
        document.setSelectedRange(NSRange(location: 0, length: 0))
        document.scrollToBeginningOfDocument(nil)
    }

    func clear() {
        count = 0
        planWindow?.view.removeFromSuperview()
        planWindow = nil
        for row in rows {
            row.title.stringValue = ""
            row.title.setAccessibilityLabel(nil)
            row.title.toolTip = nil
            row.number.isHidden = true
            row.title.isHidden = true
            row.icon.isHidden = true
        }
        scroll.isHidden = true
        if !document.string.isEmpty { document.string = "" }
        onDocumentSelectionChange?()
        needsLayout = true
        needsDisplay = true
    }

    override func layout() {
        super.layout()
        if !scroll.isHidden {
            // AppKit can lay out the old, zero-height card while the panel
            // expands. Insetting that rect returns .null (infinite origin).
            let viewport = bounds.insetBy(dx: Self.inset, dy: Self.inset)
            let offset = CGFloat(count) * Self.rowHeight
            if viewport.isEmpty || !viewport.minX.isFinite || !viewport.minY.isFinite || viewport.height <= offset {
                scroll.frame = .zero
            } else {
                scroll.frame = NSRect(x: viewport.minX, y: viewport.minY + offset,
                                      width: viewport.width, height: viewport.height - offset)
                document.minSize = NSSize(width: 0, height: scroll.contentSize.height)
            }
            if count == 0 { return }
        }
        let rtl = userInterfaceLayoutDirection == .rightToLeft
        let w = floor(bounds.width)
        planWindow?.view.frame = NSRect(x: 4, y: 2, width: max(0, w - 8), height: planWindowHeight - 2)
        for index in 0..<count {
            let row = rows[index]
            let y = Self.inset + planWindowHeight + CGFloat(index) * Self.rowHeight
            func place(_ view: NSView, leading: CGFloat, width: CGFloat, height: CGFloat) {
                let x = rtl ? w - leading - width : leading
                view.frame = NSRect(x: x, y: y + floor((Self.rowHeight - height) / 2), width: width, height: height)
            }
            row.title.alignment = rtl ? .right : .left
            place(row.number, leading: 12, width: 22, height: ceil(row.number.intrinsicContentSize.height))
            place(row.title, leading: Self.labelLeading, width: max(0, w - Self.labelLeading - Self.labelTrailing),
                  height: ceil(row.title.intrinsicContentSize.height))
            place(row.icon, leading: w - 30, width: 18, height: 18)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard preferredHeight > 0 else { return }
        let card = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 13, yRadius: 13)
        NSColor.textBackgroundColor.withAlphaComponent(0.68).setFill()
        card.fill()
        NSColor.separatorColor.setStroke()
        card.stroke()
        if planWindow != nil {
            NSColor.separatorColor.setFill()
            NSRect(x: 12, y: planWindowHeight, width: max(0, bounds.width - 24), height: 1).fill()
        }
        for index in 0..<count {
            let row = rows[index]
            let y = Self.inset + planWindowHeight + CGFloat(index) * Self.rowHeight
            if row.state == .active {
                let rect = NSRect(x: Self.inset, y: y, width: bounds.width - 2 * Self.inset, height: Self.rowHeight)
                NSColor.controlAccentColor.withAlphaComponent(0.11).setFill()
                NSBezierPath(roundedRect: rect, xRadius: 9, yRadius: 9).fill()
            }
            let badge = NSRect(x: row.number.frame.minX, y: y + 7, width: 22, height: 22)
            let color: NSColor = row.state == .pending ? .secondaryLabelColor : row.state.color
            color.withAlphaComponent(0.14).setFill()
            NSBezierPath(ovalIn: badge).fill()
        }
    }
}

extension QuickActionTaskView: NSTextViewDelegate {
    /// Only the selectable idle document can supply a range. Never infer
    /// a contiguous passage from the bounds of a disjoint selection.
    var selectedDocumentRange: NSRange? {
        guard count == 0, ownsVisibleText(document), !document.hasMarkedText() else { return nil }
        let ranges = document.selectedRanges
        guard ranges.count == 1, let range = ranges.first?.rangeValue,
              range.location != NSNotFound, range.length > 0 else { return nil }
        return range
    }

    /// A missing contiguous selection can also mean several highlighted
    /// ranges or a detached view. Neither is permission to offer full text.
    var hasSingleDocumentCaret: Bool {
        guard count == 0, ownsVisibleText(document), !document.hasMarkedText() else { return false }
        let ranges = document.selectedRanges
        guard ranges.count == 1, let range = ranges.first?.rangeValue, range.length == 0,
              range.location >= 0, range.location <= document.string.utf16.count else { return false }
        return Range(range, in: document.string) != nil
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        if notification.object as? NSTextView === document { onDocumentSelectionChange?() }
    }
}
