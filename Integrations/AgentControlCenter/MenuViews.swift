import AppKit
import Foundation

/// Shared layout constants for the custom menu views.
enum AgentMenuLayout {
    static let width: CGFloat = 324
    static let inset: CGFloat = 14
}

@MainActor private func label(_ text: String, size: CGFloat, weight: NSFont.Weight, color: NSColor) -> NSTextField {
    let field = NSTextField(labelWithString: text)
    field.font = .systemFont(ofSize: size, weight: weight)
    field.textColor = color
    field.lineBreakMode = .byTruncatingTail
    field.maximumNumberOfLines = 1
    field.cell?.truncatesLastVisibleLine = true
    return field
}

private extension NSColor {
    static func tone(_ tone: AgentControlMenuPresentation.Tone) -> NSColor {
        switch tone {
        case .green: return .systemGreen
        case .orange: return .systemOrange
        case .red: return .systemRed
        case .gray: return .systemGray
        }
    }
}

/// Localized menu presentation helpers backed by L10n.
@MainActor
enum LocalizedMenuPresentation {
    static func daemonPill(_ state: AgentDaemonDisplayState, keepalive: Bool, agentGranted: Bool) -> (text: String, tone: AgentControlMenuPresentation.Tone) {
        switch state {
        case .checking: return (L10n.t("daemon.checking"), .gray)
        case .running: return (L10n.t("daemon.running"), .green)
        case .restarting: return (L10n.t("daemon.restarting"), .orange)
        case .stopped:
            if keepalive && !agentGranted { return (L10n.t("daemon.pending"), .gray) }
            return keepalive ? (L10n.t("daemon.stopped"), .red) : (L10n.t("daemon.stopped"), .gray)
        }
    }

    static func sessionBadge(mode: AgentControlMode, allowOnce: Bool) -> (text: String, tone: AgentControlMenuPresentation.Tone) {
        switch mode {
        case .open: return (L10n.t("session.open"), .green)
        case .confirm: return allowOnce ? (L10n.t("session.allowed"), .green) : (L10n.t("session.confirm"), .orange)
        case .denied: return (L10n.t("session.denied"), .red)
        case .takeover: return (L10n.t("session.takeover"), .orange)
        case .stopped: return (L10n.t("session.stopped"), .red)
        }
    }

    static func detailRows(_ record: AgentControlRecord) -> [AgentControlMenuPresentation.DetailRow] {
        var rows: [AgentControlMenuPresentation.DetailRow] = []
        if !record.session.isEmpty {
            rows.append(.init(label: L10n.t("header.row.session"), value: record.session))
        }
        if !record.app.isEmpty || record.windowID != nil {
            let window = [record.app, record.windowID.map { "#\($0)" } ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
            rows.append(.init(label: L10n.t("header.row.window"), value: window))
        }
        if !record.lastAction.isEmpty {
            let action = [record.lastAction, record.lastRef].filter { !$0.isEmpty }.joined(separator: " ")
            rows.append(.init(label: L10n.t("header.row.action"), value: action))
        }
        if !record.lastResult.isEmpty {
            rows.append(.init(label: L10n.t("header.row.result"), value: record.lastResult))
        }
        return rows
    }

    static func speedTitle(_ profile: SpeedProfile) -> String {
        switch profile {
        case .normal: return L10n.t("speed.normal.title")
        case .fast: return L10n.t("speed.fast.title")
        case .turbo: return L10n.t("speed.turbo.title")
        case .instant: return L10n.t("speed.instant.title")
        case .hyper: return L10n.t("speed.hyper.title")
        }
    }

    static func speedHint(_ profile: SpeedProfile) -> String {
        switch profile {
        case .normal: return L10n.t("speed.normal.hint")
        case .fast: return L10n.t("speed.fast.hint")
        case .turbo: return L10n.t("speed.turbo.hint")
        case .instant: return L10n.t("speed.instant.hint")
        case .hyper: return L10n.t("speed.hyper.hint")
        }
    }

    static func guideLine(enabled: Bool) -> String {
        let mode = enabled ? L10n.t("upgrade.mode.guide") : L10n.t("upgrade.mode.live")
        return L10n.f("upgrade.mode_line", mode)
    }

    static func scopeSummary(allowedCount: Int, clipboardRead: Bool, clipboardWrite: Bool) -> String {
        let apps = allowedCount <= 0
            ? L10n.t("upgrade.scope.unrestricted")
            : L10n.f("upgrade.scope.allowed_apps", allowedCount)
        let clip: String
        switch (clipboardRead, clipboardWrite) {
        case (true, true): clip = L10n.t("upgrade.clip.rw")
        case (true, false): clip = L10n.t("upgrade.clip.ro")
        case (false, true): clip = L10n.t("upgrade.clip.wo")
        case (false, false): clip = L10n.t("upgrade.clip.off")
        }
        return "\(apps) · \(clip)"
    }

    static func takeoverSummary(takeoverPending: Bool, loopHistory: Int, agentMode: AgentControlMode) -> (text: String, tone: AgentControlMenuPresentation.Tone) {
        if agentMode == .stopped { return (L10n.t("upgrade.takeover.stopped"), .red) }
        if agentMode == .takeover || takeoverPending { return (L10n.t("upgrade.takeover.active"), .orange) }
        if loopHistory >= ActionLoopBreaker.identicalClickLimit { return (L10n.t("upgrade.takeover.loop"), .orange) }
        return (L10n.t("upgrade.takeover.ready"), .green)
    }

    static func latencySummary(from samples: [LatencyTelemetry.Sample]) -> String {
        let agg = LatencyTelemetry.aggregate(samples)
        guard agg.count > 0 else { return L10n.t("upgrade.latency.none") }
        return L10n.f("upgrade.latency.summary", LatencyTelemetry.formatMs(agg.p50["total"]), LatencyTelemetry.formatMs(agg.p95["total"]))
    }
}

/// Small rounded capsule: colored dot + short text (daemon state, session mode).
final class StatusPillView: NSView {
    private let text = label("", size: 11, weight: .medium, color: .labelColor)
    private var tone: NSColor = .systemGray

    /// Measured text width (never the possibly compressed intrinsic size of the field).
    var textWidth: CGFloat {
        ceil((text.stringValue as NSString).size(withAttributes: [.font: text.font ?? NSFont.systemFont(ofSize: 11, weight: .medium)]).width) + 2
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = true
        text.translatesAutoresizingMaskIntoConstraints = true
        text.setContentCompressionResistancePriority(.required, for: .horizontal)
        text.setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        setContentHuggingPriority(.required, for: .horizontal)
        addSubview(text)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func update(_ value: String, tone: AgentControlMenuPresentation.Tone) {
        text.stringValue = value
        self.tone = .tone(tone)
        userInterfaceLayoutDirection = L10n.layoutDirection
        text.alignment = L10n.isRTL ? .right : .left
        invalidateIntrinsicContentSize()
        needsLayout = true
        needsDisplay = true
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: textWidth + 8 + 5 + 14, height: 18)
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: bounds.height / 2, yRadius: bounds.height / 2)
        tone.withAlphaComponent(0.16).setFill()
        path.fill()
        tone.withAlphaComponent(0.35).setStroke()
        path.lineWidth = 0.5
        path.stroke()
        tone.setFill()
        let dotX: CGFloat = L10n.isRTL ? (bounds.width - 7 - 6) : 7
        NSBezierPath(ovalIn: NSRect(x: dotX, y: bounds.midY - 3, width: 6, height: 6)).fill()
    }

    override func layout() {
        super.layout()
        let h = text.intrinsicContentSize.height
        let w = max(textWidth, bounds.width - 18 - 7)
        let x: CGFloat = L10n.isRTL ? 7 : 18
        text.frame = NSRect(x: x, y: (bounds.height - h) / 2, width: w, height: h)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}

/// Session badge without a dot: tinted capsule with the mode name.
/// Draws its text directly (no NSTextField), so the label can never be compressed to "...".
final class ModeBadgeView: NSView {
    private var value = ""
    private var tone: NSColor = .systemGray
    private let font = NSFont.systemFont(ofSize: 11, weight: .medium)
    private let horizontalPadding: CGFloat = 8

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = true
        setContentCompressionResistancePriority(.required, for: .horizontal)
        setContentHuggingPriority(.required, for: .horizontal)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private var attributes: [NSAttributedString.Key: Any] {
        let color: NSColor = tone == .systemGray ? .secondaryLabelColor : tone
        return [.font: font, .foregroundColor: color]
    }

    func update(_ value: String, tone: AgentControlMenuPresentation.Tone) {
        self.value = value
        self.tone = .tone(tone)
        invalidateIntrinsicContentSize()
        needsDisplay = true
        setAccessibilityLabel(value)
    }

    override var intrinsicContentSize: NSSize {
        let w = ceil((value as NSString).size(withAttributes: [.font: font]).width)
        return NSSize(width: w + horizontalPadding * 2, height: 18)
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 5, yRadius: 5)
        tone.withAlphaComponent(0.14).setFill()
        path.fill()
        let text = value as NSString
        let size = text.size(withAttributes: attributes)
        text.draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2), withAttributes: attributes)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}

/// Top-of-menu status card: title, daemon pill, session badge and compact activity rows.
final class StatusHeaderView: NSView {
    private let title = label("XYZLCU", size: 13, weight: .bold, color: .labelColor)
    private let daemonPill = StatusPillView()
    private let modeBadge = ModeBadgeView()
    private let idleLabel = label("", size: 11, weight: .regular, color: .secondaryLabelColor)
    private var rowLabels: [(NSTextField, NSTextField)] = []
    private var rows: [AgentControlMenuPresentation.DetailRow] = []
    private let separator = NSBox()

    override init(frame frameRect: NSRect) {
        super.init(frame: NSRect(x: 0, y: 0, width: AgentMenuLayout.width, height: 64))
        translatesAutoresizingMaskIntoConstraints = true
        for view in [title, daemonPill, modeBadge, idleLabel] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = true
            addSubview(view)
        }
        separator.boxType = .separator
        addSubview(separator)
        for _ in 0..<4 {
            let key = label("", size: 11, weight: .regular, color: .tertiaryLabelColor)
            let value = label("", size: 11, weight: .regular, color: .labelColor)
            addSubview(key)
            addSubview(value)
            rowLabels.append((key, value))
        }
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func update(record: AgentControlRecord, daemon: AgentDaemonDisplayState, keepalive: Bool, agentGranted: Bool) {
        let rtl = L10n.isRTL
        userInterfaceLayoutDirection = L10n.layoutDirection
        let pill = LocalizedMenuPresentation.daemonPill(daemon, keepalive: keepalive, agentGranted: agentGranted)
        daemonPill.update(pill.text, tone: pill.tone)
        let badge = LocalizedMenuPresentation.sessionBadge(mode: record.mode, allowOnce: record.allowOnce)
        modeBadge.update(badge.text, tone: badge.tone)
        rows = LocalizedMenuPresentation.detailRows(record)
        let idleText = L10n.t("header.idle")
        idleLabel.stringValue = idleText
        idleLabel.alignment = rtl ? .right : .left
        idleLabel.isHidden = !rows.isEmpty
        for (index, pair) in rowLabels.enumerated() {
            let visible = index < rows.count
            pair.0.isHidden = !visible
            pair.1.isHidden = !visible
            pair.0.alignment = rtl ? .right : .left
            pair.1.alignment = rtl ? .right : .left
            if visible {
                pair.0.stringValue = rows[index].label
                pair.1.stringValue = rows[index].value
            }
        }
        let detailHeight: CGFloat = rows.isEmpty ? 16 : CGFloat(rows.count) * 17
        let height = 10 + 18 + 8 + detailHeight + 9
        if frame.height != height { setFrameSize(NSSize(width: AgentMenuLayout.width, height: height)) }
        needsLayout = true
        let detailDesc = rows.isEmpty ? idleText : rows.map { "\($0.label) \($0.value)" }.joined(separator: ", ")
        setAccessibilityLabel(L10n.f("header.accessibility", pill.text, badge.text, detailDesc))
    }

    override func layout() {
        super.layout()
        let inset = AgentMenuLayout.inset
        let top = bounds.height - 10 - 18
        let rtl = L10n.isRTL
        title.sizeToFit()
        let badgeSize = modeBadge.intrinsicContentSize
        let pillSize = daemonPill.intrinsicContentSize
        if rtl {
            title.frame.origin = NSPoint(x: bounds.width - inset - title.frame.width, y: top + (18 - title.frame.height) / 2)
            modeBadge.frame = NSRect(x: inset, y: top, width: badgeSize.width, height: 18)
            daemonPill.frame = NSRect(x: modeBadge.frame.maxX + 5, y: top, width: pillSize.width, height: 18)
        } else {
            title.frame.origin = NSPoint(x: inset, y: top + (18 - title.frame.height) / 2)
            modeBadge.frame = NSRect(x: bounds.width - inset - badgeSize.width, y: top, width: badgeSize.width, height: 18)
            daemonPill.frame = NSRect(x: modeBadge.frame.minX - 5 - pillSize.width, y: top, width: pillSize.width, height: 18)
        }

        var y = top - 8
        if rows.isEmpty {
            y -= 16
            idleLabel.frame = NSRect(x: inset, y: y, width: bounds.width - inset * 2, height: 16)
        } else {
            let keyFont = NSFont.systemFont(ofSize: 11, weight: .regular)
            var keyWidth: CGFloat = 34
            for index in 0..<rows.count {
                let w = ceil((rows[index].label as NSString).size(withAttributes: [.font: keyFont]).width) + 8
                keyWidth = max(keyWidth, min(w, 92))
            }
            let gap: CGFloat = 6
            let valWidth = bounds.width - inset * 2 - keyWidth - gap
            for index in 0..<rows.count {
                y -= 17
                let (key, value) = rowLabels[index]
                if rtl {
                    key.frame = NSRect(x: bounds.width - inset - keyWidth, y: y, width: keyWidth, height: 16)
                    value.frame = NSRect(x: inset, y: y, width: valWidth, height: 16)
                } else {
                    key.frame = NSRect(x: inset, y: y, width: keyWidth, height: 16)
                    value.frame = NSRect(x: inset + keyWidth + gap, y: y, width: valWidth, height: 16)
                }
            }
        }
        separator.frame = NSRect(x: inset, y: 0, width: bounds.width - inset * 2, height: 1)
    }
}

/// Segmented control that selects on mouse-down, so a click works while the menu tracks events.
final class MenuSegmentedControl: NSSegmentedControl {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled, segmentCount > 0 else { return }
        let point = convert(event.locationInWindow, from: nil)
        guard bounds.contains(point) else { return }
        var total: CGFloat = 0
        var widths: [CGFloat] = []
        for index in 0..<segmentCount {
            let w = width(forSegment: index)
            widths.append(w)
            total += w
        }
        let equal = bounds.width / CGFloat(segmentCount)
        var x: CGFloat = 0
        var chosen = segmentCount - 1
        for index in 0..<segmentCount {
            let w = total > 0 ? widths[index] * bounds.width / total : equal
            if point.x < x + w { chosen = index; break }
            x += w
        }
        selectedSegment = chosen
        if let action { sendAction(action, to: target) }
    }
}

/// Compact status lines: Guide, session-scope, takeover, latency.
/// Labels wrap instead of truncating so longer languages stay readable.
final class UpgradeStatusView: NSView {
    private let guide = label("", size: 11, weight: .regular, color: .secondaryLabelColor)
    private let scope = label("", size: 11, weight: .regular, color: .secondaryLabelColor)
    private let takeover = label("", size: 11, weight: .regular, color: .secondaryLabelColor)
    private let latency = label("", size: 11, weight: .regular, color: .secondaryLabelColor)

    override init(frame frameRect: NSRect) {
        super.init(frame: NSRect(x: 0, y: 0, width: AgentMenuLayout.width, height: 78))
        translatesAutoresizingMaskIntoConstraints = true
        for field in [guide, scope, takeover, latency] {
            field.translatesAutoresizingMaskIntoConstraints = true
            field.maximumNumberOfLines = 2
            field.lineBreakMode = .byWordWrapping
            field.cell?.truncatesLastVisibleLine = false
            addSubview(field)
        }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func update(guideText: String, scopeText: String, takeoverText: String, latencyText: String) {
        userInterfaceLayoutDirection = L10n.layoutDirection
        let align: NSTextAlignment = L10n.isRTL ? .right : .left
        guide.stringValue = guideText
        scope.stringValue = scopeText
        takeover.stringValue = takeoverText
        latency.stringValue = latencyText
        for field in [guide, scope, takeover, latency] {
            field.alignment = align
        }
        let inset = AgentMenuLayout.inset
        let width = AgentMenuLayout.width - inset * 2
        var totalHeight: CGFloat = 8
        for field in [guide, scope, takeover, latency] {
            let h = max(16, ceil(field.sizeThatFits(NSSize(width: width, height: 40)).height))
            totalHeight += h + 2
        }
        if abs(frame.height - totalHeight) > 0.5 {
            setFrameSize(NSSize(width: AgentMenuLayout.width, height: totalHeight))
        }
        needsLayout = true
        setAccessibilityLabel([guideText, scopeText, takeoverText, latencyText].joined(separator: ", "))
    }

    override func layout() {
        super.layout()
        let inset = AgentMenuLayout.inset
        let width = bounds.width - inset * 2
        var y = bounds.height - 4
        for field in [guide, scope, takeover, latency] {
            let h = max(16, ceil(field.sizeThatFits(NSSize(width: width, height: 40)).height))
            y -= h
            field.frame = NSRect(x: inset, y: y, width: width, height: h)
            y -= 2
        }
    }
}

/// Speed section: segmented control with the five tiers and a one-line hint.
final class SpeedControlView: NSView {
    let segments = MenuSegmentedControl()
    private let hint = label("", size: 11, weight: .regular, color: .tertiaryLabelColor)
    let profiles = AgentControlMenuPresentation.speedOrder

    override init(frame frameRect: NSRect) {
        super.init(frame: NSRect(x: 0, y: 0, width: AgentMenuLayout.width, height: 54))
        segments.segmentCount = profiles.count
        segments.trackingMode = .selectOne
        segments.segmentDistribution = .fillEqually
        segments.controlSize = .small
        segments.segmentStyle = .rounded
        translatesAutoresizingMaskIntoConstraints = true
        for view in [segments, hint] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = true
            addSubview(view)
        }
        applyLocalization()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func applyLocalization() {
        userInterfaceLayoutDirection = L10n.layoutDirection
        for (index, profile) in profiles.enumerated() {
            segments.setLabel(LocalizedMenuPresentation.speedTitle(profile), forSegment: index)
        }
        segments.setAccessibilityLabel(L10n.t("menu.section.speed"))
        hint.alignment = L10n.isRTL ? .right : .left
    }

    func update(speed: SpeedProfile) {
        applyLocalization()
        if let index = profiles.firstIndex(of: speed), segments.selectedSegment != index {
            segments.selectedSegment = index
        }
        hint.stringValue = LocalizedMenuPresentation.speedHint(speed)
    }

    override func layout() {
        super.layout()
        let inset = AgentMenuLayout.inset
        let width = bounds.width - inset * 2
        segments.frame = NSRect(x: inset, y: bounds.height - 5 - 22, width: width, height: 22)
        hint.frame = NSRect(x: inset, y: 7, width: width, height: 15)
    }
}


/// Compact update banner displayed at the top of the menu when a newer GitHub Release is available.
final class UpdateBannerView: NSView {
    private let card = NSView()
    private let titleField = label("", size: 12, weight: .semibold, color: .labelColor)
    private let subtitleField = label("", size: 11, weight: .regular, color: .secondaryLabelColor)
    private let upgradeButton = NSButton(title: "", target: nil, action: nil)
    private let notesButton = NSButton(title: "", target: nil, action: nil)

    var onUpgrade: (() -> Void)?
    var onReleaseNotes: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: NSRect(x: 0, y: 0, width: AgentMenuLayout.width, height: 84))
        translatesAutoresizingMaskIntoConstraints = true
        card.wantsLayer = true
        card.layer?.cornerRadius = 8
        card.layer?.borderWidth = 1
        card.translatesAutoresizingMaskIntoConstraints = true
        addSubview(card)

        subtitleField.lineBreakMode = .byWordWrapping
        subtitleField.maximumNumberOfLines = 2
        upgradeButton.bezelStyle = .rounded
        upgradeButton.controlSize = .small
        upgradeButton.bezelColor = .controlAccentColor
        upgradeButton.target = self
        upgradeButton.action = #selector(handleUpgrade)

        notesButton.bezelStyle = .rounded
        notesButton.controlSize = .small
        notesButton.target = self
        notesButton.action = #selector(handleReleaseNotes)

        for view in [titleField, subtitleField, upgradeButton, notesButton] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = true
            card.addSubview(view)
        }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    @objc private func handleUpgrade() {
        enclosingMenuItem?.menu?.cancelTracking()
        onUpgrade?()
    }

    @objc private func handleReleaseNotes() {
        enclosingMenuItem?.menu?.cancelTracking()
        onReleaseNotes?()
    }

    func update(status: UpdateStatusRecord?, isUpgrading: Bool, upgradeError: String?) {
        userInterfaceLayoutDirection = L10n.layoutDirection
        let align: NSTextAlignment = L10n.isRTL ? .right : .left
        titleField.alignment = align
        subtitleField.alignment = align

        let hasError = upgradeError != nil && !(upgradeError?.isEmpty ?? true)
        let accent: NSColor = hasError ? .systemRed : .controlAccentColor
        card.layer?.backgroundColor = accent.withAlphaComponent(0.10).cgColor
        card.layer?.borderColor = accent.withAlphaComponent(0.30).cgColor

        if isUpgrading {
            titleField.stringValue = L10n.t("menu.updates.upgrading_title")
            subtitleField.stringValue = L10n.t("menu.updates.upgrading_subtitle")
            upgradeButton.isEnabled = false
        } else if let err = upgradeError, !err.isEmpty {
            titleField.stringValue = L10n.f("menu.updates.banner_title", status?.latestVersion ?? "")
            subtitleField.stringValue = L10n.f("menu.updates.error", err)
            upgradeButton.isEnabled = status?.updateAvailable == true
        } else {
            let latest = status?.latestVersion ?? ""
            titleField.stringValue = L10n.f("menu.updates.banner_title", latest)
            subtitleField.stringValue = L10n.t("menu.updates.banner_subtitle")
            upgradeButton.isEnabled = true
        }
        upgradeButton.title = L10n.t("menu.updates.upgrade_now")
        notesButton.title = L10n.t("menu.updates.release_notes")
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let inset = AgentMenuLayout.inset
        card.frame = NSRect(x: inset, y: 4, width: bounds.width - inset * 2, height: bounds.height - 8)
        let pad: CGFloat = 10
        let cw = card.bounds.width - pad * 2
        let ch = card.bounds.height
        titleField.frame = NSRect(x: pad, y: ch - pad - 16, width: cw, height: 16)
        subtitleField.frame = NSRect(x: pad, y: ch - pad - 16 - 26, width: cw, height: 24)
        upgradeButton.sizeToFit()
        notesButton.sizeToFit()
        let btnH: CGFloat = 22
        let gap: CGFloat = 6
        if L10n.isRTL {
            let ux = card.bounds.width - pad - upgradeButton.frame.width
            upgradeButton.frame = NSRect(x: ux, y: 8, width: upgradeButton.frame.width, height: btnH)
            let nx = ux - gap - notesButton.frame.width
            notesButton.frame = NSRect(x: max(pad, nx), y: 8, width: notesButton.frame.width, height: btnH)
        } else {
            upgradeButton.frame = NSRect(x: pad, y: 8, width: upgradeButton.frame.width, height: btnH)
            notesButton.frame = NSRect(x: pad + upgradeButton.frame.width + gap, y: 8, width: notesButton.frame.width, height: btnH)
        }
    }
}
