import AppKit

/// A local, opt-in preview. No checkboxes start selected. Nothing here
/// reads a file, writes to a pasteboard, or starts a Codex request.
@MainActor
final class QuickCollectionPanel: NSPanel {
    typealias Material = QuickCodexDraft.Workspace.Material
    typealias Review = QuickCodexDraft.Workspace.CollectionReview

    let heading = NSTextField(labelWithString: "")
    let notice = NSTextField(wrappingLabelWithString: "")
    let status = NSTextField(wrappingLabelWithString: "")
    let preview = NSTextView()
    let scroll = NSScrollView()
    let apply = NSButton()
    let cancel = NSButton()
    private(set) var choices: [NSButton] = []
    private(set) var review: Review?
    private(set) var confirmed = false
    private(set) var changed = false
    private let materials: [Material]
    private let evaluate: ([Material]) throws -> Review
    private var closed = false

    init(width: CGFloat, materials: [Material], evaluate: @escaping ([Material]) throws -> Review) {
        self.materials = materials
        self.evaluate = evaluate
        let w = min(556, max(404, width - 26))
        let rect = NSRect(x: 0, y: 0, width: w, height: 450)
        super.init(contentRect: rect, styleMask: [.titled, .nonactivatingPanel], backing: .buffered, defer: false)
        isRestorable = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        sharingType = .none
        title = L10n.t("codex.collect")
        let body = NSVisualEffectView(frame: rect)
        body.material = .windowBackground
        body.blendingMode = .withinWindow
        body.state = .active
        body.userInterfaceLayoutDirection = L10n.layoutDirection
        contentView = body

        for field in [heading, notice, status] {
            field.userInterfaceLayoutDirection = L10n.layoutDirection
            field.alignment = L10n.isRTL ? .right : .left
            body.addSubview(field)
        }
        heading.stringValue = title
        heading.font = .systemFont(ofSize: 17, weight: .semibold)
        heading.frame = NSRect(x: 18, y: 409, width: w - 36, height: 25)
        notice.font = .systemFont(ofSize: 13)
        notice.stringValue = L10n.t("codex.collectNotice")
        notice.textColor = .secondaryLabelColor
        notice.frame = NSRect(x: 18, y: 350, width: w - 36, height: 56)
        status.font = .systemFont(ofSize: 13, weight: .medium)
        status.setAccessibilityIdentifier("quick.collect.status")
        var y: CGFloat = 326
        for material in materials {
            let button = NSButton(checkboxWithTitle: label(material), target: self, action: #selector(selectMaterial(_:)))
            button.userInterfaceLayoutDirection = L10n.layoutDirection
            button.alignment = L10n.isRTL ? .right : .left
            button.tag = material.slot
            button.state = .off
            button.frame = NSRect(x: 20, y: y, width: w - 40, height: 23)
            button.setAccessibilityIdentifier("quick.collect.slot.\(material.slot)")
            body.addSubview(button)
            choices.append(button)
            y -= 26
        }
        status.frame = NSRect(x: 18, y: y - 14, width: w - 36, height: 34)
        scroll.frame = NSRect(x: 18, y: 68, width: w - 36, height: y - 86)
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = true
        scroll.backgroundColor = .textBackgroundColor
        scroll.wantsLayer = true
        scroll.layer?.cornerRadius = 9
        scroll.layer?.masksToBounds = true
        preview.frame = scroll.contentView.bounds
        preview.isEditable = false
        preview.isSelectable = true
        preview.isRichText = false
        preview.importsGraphics = false
        preview.isAutomaticLinkDetectionEnabled = false
        preview.isHorizontallyResizable = false
        preview.isVerticallyResizable = true
        preview.autoresizingMask = .width
        preview.textContainer?.widthTracksTextView = true
        preview.textContainerInset = .init(width: 7, height: 8)
        preview.font = .systemFont(ofSize: 14)
        preview.textColor = .textColor
        preview.setAccessibilityIdentifier("quick.collect.preview")
        preview.setAccessibilityLabel(L10n.t("codex.collectReady"))
        scroll.documentView = preview
        body.addSubview(scroll)

        var edge = w - 14
        for (button, key, selector, identifier) in [
            (apply, "codex.collectButton", #selector(accept(_:)), "quick.collect.create"),
            (cancel, "readiness.alert.register.cancel", #selector(cancelReview(_:)), "quick.collect.cancel")
        ] {
            button.title = L10n.t(key)
            button.bezelStyle = .rounded
            button.controlSize = .large
            button.target = self
            button.action = selector
            button.setAccessibilityIdentifier(identifier)
            let length = max(82, ceil(button.fittingSize.width) + 6)
            let x = edge - length
            button.frame = .init(x: L10n.isRTL ? w - edge : x, y: 14, width: length, height: 38)
            edge = x - 6
            body.addSubview(button)
        }
        apply.bezelColor = .controlAccentColor
        cancel.keyEquivalent = "\u{1b}"
        initialFirstResponder = choices.first
        refreshPreview()
    }

    private func label(_ material: Material) -> String {
        let version = material.versionNumber.map { L10n.f("codex.collectVersion", $0) } ?? L10n.t("codex.source")
        return L10n.f("codex.slot", material.slot) + "   ·   " + version
    }

    private var checked: [Material]? {
        guard let body = contentView, (2..<QuickCodexDraft.Workspace.limit).contains(materials.count),
              choices.count == materials.count, title == L10n.t("codex.collect"),
              heading.stringValue == title, notice.stringValue == L10n.t("codex.collectNotice"),
              apply.title == L10n.t("codex.collectButton"), scroll.superview === body,
              scroll.documentView === preview, preview.enclosingScrollView === scroll,
              !preview.isEditable, !preview.isHiddenOrHasHiddenAncestor,
              [heading, notice, status].allSatisfy({ $0.superview === body && !$0.isHiddenOrHasHiddenAncestor })
        else { return nil }
        var selected: [Material] = []
        for (item, button) in zip(materials, choices) {
            guard button.superview === body, button.target === self, button.tag == item.slot,
                  button.action == #selector(selectMaterial(_:)), button.title == label(item),
                  !button.isHiddenOrHasHiddenAncestor, button.isEnabled,
                  button.state == .off || button.state == .on else { return nil }
            if button.state == .on { selected.append(item) }
        }
        return selected
    }

    private func readyText(_ review: Review) -> String {
        L10n.t("codex.collectReady") + "   ·   \(review.source.text.utf8.count) / \(QuickTextSource.maximumBytes) B"
    }

    /// Rebuild only from the current checkbox identities and state.
    /// This never approves a choice or closes the sheet.
    func refreshPreview() {
        guard !closed else { return }
        apply.isEnabled = false
        review = nil
        preview.string = ""
        status.stringValue = L10n.t("codex.collectPick")
        status.textColor = .secondaryLabelColor
        guard let selected = checked else {
            status.stringValue = L10n.t("codex.previewChanged")
            status.textColor = .systemOrange
            return
        }
        guard !selected.isEmpty else { return }
        do {
            let result = try evaluate(selected)
            guard selected == result.materials else { throw QuickCodexDraft.Workspace.Failure.missing }
            review = result
            preview.string = result.source.text
            preview.setSelectedRange(NSRange(location: 0, length: 0))
            preview.scrollRangeToVisible(NSRange(location: 0, length: 0))
            if selected.count >= 2 {
                status.stringValue = readyText(result)
                apply.isEnabled = matchesPreview
            }
        } catch QuickTextSource.Failure.tooLarge {
            status.stringValue = L10n.t("codex.collectTooLarge")
            status.textColor = .systemOrange
        } catch {
            status.stringValue = L10n.t("codex.previewChanged")
            status.textColor = .systemOrange
        }
    }

    var matchesPreview: Bool {
        guard let review, review.materials.count >= 2, checked == review.materials,
              status.stringValue == readyText(review) else { return false }
        return preview.string.utf8.elementsEqual(review.source.text.utf8)
    }

    private var currentSheet: Bool {
        !closed && isVisible && isKeyWindow && sheetParent?.attachedSheet === self
    }

    @objc private func selectMaterial(_ sender: NSButton) {
        guard currentSheet, choices.contains(where: { $0 === sender }) else { return }
        refreshPreview()
    }

    @objc private func accept(_ sender: NSButton) {
        guard currentSheet, sender === apply, sender.target === self, sender.superview === contentView,
              sender.isEnabled, !sender.isHiddenOrHasHiddenAncestor else { return }
        changed = !matchesPreview
        finish(!changed)
    }

    @objc private func cancelReview(_ sender: NSButton) {
        if sender === cancel { finish(false) }
    }

    override func cancelOperation(_ sender: Any?) { finish(false) }

    private func finish(_ accepted: Bool) {
        guard !closed, let parent = sheetParent else { return }
        closed = true
        confirmed = accepted
        apply.isEnabled = false
        cancel.isEnabled = false
        parent.endSheet(self, returnCode: accepted ? .OK : .cancel)
    }
}
