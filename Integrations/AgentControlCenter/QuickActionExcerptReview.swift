import AppKit

/// One explicit, local review. The two immutable strings are shown in
/// context, including any other occurrences of the selected passage.
@MainActor
final class QuickExcerptReviewPanel: NSPanel {
    typealias Review = QuickCodexDraft.Workspace.ExcerptReview

    let heading = NSTextField(labelWithString: "")
    let notice = NSTextField(wrappingLabelWithString: "")
    let previous = NSTextField(labelWithString: "")
    let proposed = NSTextField(labelWithString: "")
    let before = NSTextView()
    let after = NSTextView()
    let apply = NSButton()
    let cancel = NSButton()
    private let oldScroll = NSScrollView()
    private let newScroll = NSScrollView()
    private let review: Review
    private let labels: [String]
    private var closed = false
    private(set) var confirmed = false
    private(set) var changed = false

    init(width: CGFloat, review: Review) {
        self.review = review
        func version(_ index: Int) -> String {
            if index == 0 && review.hasOriginal { return L10n.t("codex.source") }
            return L10n.f("codex.version", review.hasOriginal ? index : index + 1)
        }
        labels = [
            L10n.t("codex.compare") + "   ·   " + L10n.f("codex.slot", review.parentSlot),
            L10n.t("codex.compareScope"),
            L10n.t("codex.before") + "   ·   " + version(review.originalIndex),
            L10n.t("codex.after") + "   ·   " + version(review.nextIndex)
        ]
        let w = min(556, max(404, width - 32))
        let rect = NSRect(x: 0, y: 0, width: w, height: 444)
        super.init(contentRect: rect, styleMask: [.titled, .nonactivatingPanel], backing: .buffered, defer: false)
        isRestorable = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        sharingType = .none
        title = labels[0]
        let body = NSVisualEffectView(frame: rect)
        body.material = .windowBackground
        body.blendingMode = .withinWindow
        body.state = .active
        body.userInterfaceLayoutDirection = L10n.layoutDirection
        contentView = body

        for (i, label) in [heading, notice, previous, proposed].enumerated() {
            label.userInterfaceLayoutDirection = L10n.layoutDirection
            label.alignment = L10n.isRTL ? .right : .left
            label.stringValue = labels[i]
            label.font = .systemFont(ofSize: i == 0 ? 17 : 13, weight: i == 1 ? .regular : .semibold)
            body.addSubview(label)
        }
        heading.frame = NSRect(x: 20, y: 402, width: w - 40, height: 25)
        notice.frame = NSRect(x: 20, y: 351, width: w - 40, height: 49)
        notice.textColor = .secondaryLabelColor
        previous.frame = NSRect(x: 20, y: 326, width: w - 40, height: 20)
        proposed.frame = NSRect(x: 20, y: 181, width: w - 40, height: 20)
        func add(_ scroll: NSScrollView, _ text: NSTextView, _ value: String,
                 _ range: NSRange, _ tint: NSColor, _ label: String, _ id: String, y: CGFloat) {
            scroll.hasVerticalScroller = true
            scroll.autohidesScrollers = true
            scroll.drawsBackground = true
            scroll.backgroundColor = .textBackgroundColor
            scroll.frame = NSRect(x: 18, y: y, width: w - 36, height: 106)
            scroll.wantsLayer = true
            scroll.layer?.cornerRadius = 9
            scroll.layer?.masksToBounds = true
            text.frame = scroll.contentView.bounds
            text.isEditable = false
            text.isSelectable = true
            text.isRichText = false
            text.importsGraphics = false
            text.isAutomaticLinkDetectionEnabled = false
            text.isAutomaticDataDetectionEnabled = false
            text.isHorizontallyResizable = false
            text.isVerticallyResizable = true
            text.autoresizingMask = [.width]
            text.textContainer?.widthTracksTextView = true
            text.textContainerInset = NSSize(width: 7, height: 8)
            text.font = .systemFont(ofSize: 14)
            text.textColor = .textColor
            text.string = value
            text.textStorage?.addAttribute(.backgroundColor, value: tint.withAlphaComponent(0.22), range: range)
            text.setAccessibilityIdentifier("quick.compare." + id)
            text.setAccessibilityLabel(label)
            text.setSelectedRange(NSRange(location: range.location, length: 0))
            scroll.documentView = text
            body.addSubview(scroll)
            text.scrollRangeToVisible(NSRange(location: range.location, length: 1))
        }
        add(oldScroll, before, review.before, review.oldRange, .systemOrange, labels[2], "before", y: 216)
        add(newScroll, after, review.after, review.newRange, .systemGreen, labels[3], "after", y: 71)
        var trailing = w - 15
        for (button, key, selector) in [(apply, "codex.merge", #selector(accept(_:))),
                                        (cancel, "readiness.alert.register.cancel", #selector(cancelReview(_:)))] {
            button.title = L10n.t(key)
            button.bezelStyle = .rounded
            button.controlSize = .large
            button.target = self
            button.action = selector
            button.setAccessibilityIdentifier(button === apply ? "quick.merge" : "quick.cancelMerge")
            let length = max(82, ceil(button.fittingSize.width) + 6)
            let x = trailing - length
            button.frame = .init(x: L10n.isRTL ? w - x - length : x, y: 15, width: length, height: 38)
            trailing = x - 6
            body.addSubview(button)
        }
        apply.bezelColor = .controlAccentColor
        cancel.keyEquivalent = "\u{1b}"
        initialFirstResponder = before
    }

    /// Labels and text must still describe the same replacement. Require
    /// the same highlighted occurrence even when two paragraphs are equal.
    var matchesPreview: Bool {
        guard let body = contentView, title == labels[0], apply.title == L10n.t("codex.merge") else { return false }
        for (i, label) in [heading, notice, previous, proposed].enumerated() {
            guard label.superview === body, !label.isHiddenOrHasHiddenAncestor,
                  label.stringValue.utf8.elementsEqual(labels[i].utf8) else { return false }
        }
        func matches(_ text: NSTextView, _ scroll: NSScrollView, _ value: String, _ range: NSRange) -> Bool {
            guard scroll.superview === body, scroll.documentView === text, text.enclosingScrollView === scroll,
                  !text.isHiddenOrHasHiddenAncestor, !text.isEditable, text.string.utf8.elementsEqual(value.utf8),
                  let storage = text.textStorage, range.location < storage.length else { return false }
            var highlighted = NSRange()
            let mark = storage.attribute(.backgroundColor, at: range.location, longestEffectiveRange: &highlighted,
                                         in: NSRange(location: 0, length: storage.length))
            return mark != nil && highlighted == range
        }
        return matches(before, oldScroll, review.before, review.oldRange) &&
            matches(after, newScroll, review.after, review.newRange)
    }

    @objc private func accept(_ sender: NSButton) {
        guard sender === apply, sender.target === self, sender.superview === contentView,
              sender.isEnabled, !sender.isHiddenOrHasHiddenAncestor, isVisible, isKeyWindow,
              !closed, sheetParent?.attachedSheet === self else { return }
        changed = !matchesPreview
        finish(!changed)
    }

    @objc private func cancelReview(_ sender: NSButton) {
        guard sender === cancel else { return }
        finish(false)
    }

    override func cancelOperation(_ sender: Any?) { finish(false) }

    private func finish(_ accepted: Bool) {
        guard !closed, let owner = sheetParent else { return }
        closed = true
        confirmed = accepted
        apply.isEnabled = false
        cancel.isEnabled = false
        owner.endSheet(self, returnCode: accepted ? .OK : .cancel)
    }
}
