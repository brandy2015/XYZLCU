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

/// Top-of-menu status card: app logo, title, version pill, daemon pill, session badge and compact activity rows.
final class StatusHeaderView: NSView {
    private let logoView = NSImageView()
    private let title = label("XYZLCU", size: 13, weight: .bold, color: .labelColor)
    private let versionPill = VersionPillView()
    private let daemonPill = StatusPillView()
    private let modeBadge = ModeBadgeView()
    private let idleLabel = label("", size: 11, weight: .regular, color: .secondaryLabelColor)
    private var rowLabels: [(NSTextField, NSTextField)] = []
    private var rows: [AgentControlMenuPresentation.DetailRow] = []
    private let separator = NSBox()
    private static let logoSide: CGFloat = 28
    private static let blockHeight: CGFloat = 40
    private static let badgeHeight: CGFloat = 18
    private static let badgeGap: CGFloat = 3

    var displayedVersion: String { versionPill.displayedValue }
    var hasBrandLogo: Bool { logoView.image != nil }

    override init(frame frameRect: NSRect) {
        super.init(frame: NSRect(x: 0, y: 0, width: AgentMenuLayout.width, height: 76))
        translatesAutoresizingMaskIntoConstraints = true
        logoView.image = Bundle.main.image(forResource: "AppIcon") ?? NSApp.applicationIconImage
        logoView.imageScaling = .scaleProportionallyUpOrDown
        logoView.imageAlignment = .alignCenter
        logoView.setAccessibilityElement(false)
        for view in [logoView, title, versionPill, daemonPill, modeBadge, idleLabel] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = true
            addSubview(view)
        }
        versionPill.update(AppVersionInfo.displayVersion)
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
        if logoView.image == nil {
            logoView.image = Bundle.main.image(forResource: "AppIcon") ?? NSApp.applicationIconImage
        }
        versionPill.update(AppVersionInfo.displayVersion)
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
        let detailHeight: CGFloat = rows.isEmpty ? 0 : 6 + CGFloat(rows.count) * 17
        let height = 8 + Self.blockHeight + detailHeight + 9
        if frame.height != height { setFrameSize(NSSize(width: AgentMenuLayout.width, height: height)) }
        needsLayout = true
        let detailDesc = rows.isEmpty ? idleText : rows.map { "\($0.label) \($0.value)" }.joined(separator: ", ")
        setAccessibilityLabel("XYZLCU " + AppVersionInfo.displayVersion + ", " + L10n.f("header.accessibility", pill.text, badge.text, detailDesc))
    }

    override func layout() {
        super.layout()
        let inset = AgentMenuLayout.inset
        let rtl = L10n.isRTL
        let logo = Self.logoSide
        let blockTop = bounds.height - 8
        let blockBottom = blockTop - Self.blockHeight
        let logoY = blockBottom + (Self.blockHeight - logo) / 2
        let titleRowHeight: CGFloat = 17
        // Title sits in the upper part of the block, subtitle underneath, both beside the logo.
        let titleRowY = blockTop - 1 - titleRowHeight
        let subtitleY = titleRowY - 17

        title.sizeToFit()
        let versionSize = versionPill.intrinsicContentSize
        let badgeSize = modeBadge.intrinsicContentSize
        let pillSize = daemonPill.intrinsicContentSize
        let gap: CGFloat = 8

        // Status badges are stacked vertically on the trailing side so the version
        // capsule beside the title never collides with them, in any language.
        let stackWidth = max(badgeSize.width, pillSize.width)
        let stackHeight = Self.badgeHeight * 2 + Self.badgeGap
        let stackBottom = blockBottom + (Self.blockHeight - stackHeight) / 2
        let modeY = stackBottom + Self.badgeHeight + Self.badgeGap
        let daemonY = stackBottom

        if rtl {
            logoView.frame = NSRect(x: bounds.width - inset - logo, y: logoY, width: logo, height: logo)
            let titleRight = logoView.frame.minX - gap
            title.frame = NSRect(x: titleRight - title.frame.width, y: titleRowY + (titleRowHeight - title.frame.height) / 2,
                                 width: title.frame.width, height: title.frame.height)
            versionPill.frame = NSRect(x: title.frame.minX - 6 - versionSize.width, y: titleRowY + (titleRowHeight - 16) / 2,
                                       width: versionSize.width, height: 16)
            modeBadge.frame = NSRect(x: inset, y: modeY, width: badgeSize.width, height: Self.badgeHeight)
            daemonPill.frame = NSRect(x: inset, y: daemonY, width: pillSize.width, height: Self.badgeHeight)
        } else {
            logoView.frame = NSRect(x: inset, y: logoY, width: logo, height: logo)
            let titleLeft = logoView.frame.maxX + gap
            title.frame = NSRect(x: titleLeft, y: titleRowY + (titleRowHeight - title.frame.height) / 2,
                                 width: title.frame.width, height: title.frame.height)
            versionPill.frame = NSRect(x: title.frame.maxX + 6, y: titleRowY + (titleRowHeight - 16) / 2,
                                       width: versionSize.width, height: 16)
            modeBadge.frame = NSRect(x: bounds.width - inset - badgeSize.width, y: modeY, width: badgeSize.width, height: Self.badgeHeight)
            daemonPill.frame = NSRect(x: bounds.width - inset - pillSize.width, y: daemonY, width: pillSize.width, height: Self.badgeHeight)
        }

        // Subtitle stays on the leading edge under the logo + title, ending before the badge stack.
        let textLeading = rtl ? title.frame.maxX : title.frame.minX
        let leadingLimit = rtl ? (inset + stackWidth + 8) : textLeading
        let trailingLimit = rtl ? textLeading : (bounds.width - inset - stackWidth - 8)
        var y = blockBottom - 6
        if rows.isEmpty {
            idleLabel.frame = NSRect(x: leadingLimit, y: subtitleY, width: max(40, trailingLimit - leadingLimit), height: 16)
        } else {
            let keyFont = NSFont.systemFont(ofSize: 11, weight: .regular)
            var keyWidth: CGFloat = 34
            for index in 0..<rows.count {
                let w = ceil((rows[index].label as NSString).size(withAttributes: [.font: keyFont]).width) + 8
                keyWidth = max(keyWidth, min(w, 92))
            }
            let rowGap: CGFloat = 6
            let valWidth = bounds.width - inset * 2 - keyWidth - rowGap
            for index in 0..<rows.count {
                y -= 17
                let (key, value) = rowLabels[index]
                if rtl {
                    key.frame = NSRect(x: bounds.width - inset - keyWidth, y: y, width: keyWidth, height: 16)
                    value.frame = NSRect(x: inset, y: y, width: valWidth, height: 16)
                } else {
                    key.frame = NSRect(x: inset, y: y, width: keyWidth, height: 16)
                    value.frame = NSRect(x: inset + keyWidth + rowGap, y: y, width: valWidth, height: 16)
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

/// Vector menu-bar template logo: a rounded macOS window with a title bar and
/// three window dots, overlapped at the lower-right by a filled pointer arrow
/// with a knock-out gap so it stays crisp at 18 pt on Retina displays.
/// Template rendering lets macOS tint it for light, dark and highlighted states.
@MainActor
enum StatusBarLogo {
    enum Badge {
        case none
        case stopped
        case update
    }

    static let size = NSSize(width: 18, height: 18)
    private static var cache: [Int: NSImage] = [:]

    static func image(badge: Badge) -> NSImage {
        let key: Int
        switch badge {
        case .none: key = 0
        case .stopped: key = 1
        case .update: key = 2
        }
        if let cached = cache[key] { return cached }
        let image = NSImage(size: size, flipped: false) { _ in
            draw(badge: badge)
            return true
        }
        image.isTemplate = true
        cache[key] = image
        return image
    }

    /// Renders every badge variant into a bitmap and reports whether each one
    /// produced visible pixels. Used by the app self-test.
    static func rendersNonEmpty() -> Bool {
        for badge in [Badge.none, .stopped, .update] {
            let image = image(badge: badge)
            guard image.isTemplate, image.size == size else { return false }
            let side = 36
            guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side,
                                             bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                             colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
                  let context = NSGraphicsContext(bitmapImageRep: rep) else { return false }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            NSColor.clear.setFill()
            NSRect(x: 0, y: 0, width: side, height: side).fill(using: .copy)
            image.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
            NSGraphicsContext.restoreGraphicsState()
            var visible = 0
            for y in 0..<side {
                for x in 0..<side where (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.2 {
                    visible += 1
                }
            }
            guard visible > 80 else { return false }
        }
        return true
    }

    private static func cursorPath() -> NSBezierPath {
        let points: [NSPoint] = [
            NSPoint(x: 7.3, y: 11.3),
            NSPoint(x: 7.3, y: 1.1),
            NSPoint(x: 9.75, y: 3.45),
            NSPoint(x: 11.35, y: 0.15),
            NSPoint(x: 13.25, y: 1.05),
            NSPoint(x: 11.65, y: 4.3),
            NSPoint(x: 15.05, y: 4.3),
        ]
        let path = NSBezierPath()
        path.move(to: points[0])
        for point in points.dropFirst() { path.line(to: point) }
        path.close()
        path.lineJoinStyle = .round
        return path
    }

    private static func knockOut(_ draw: () -> Void) {
        guard let context = NSGraphicsContext.current else { return }
        context.saveGraphicsState()
        context.compositingOperation = .destinationOut
        NSColor.black.setFill()
        NSColor.black.setStroke()
        draw()
        context.restoreGraphicsState()
        NSColor.black.setFill()
        NSColor.black.setStroke()
    }

    private static func draw(badge: Badge) {
        NSColor.black.setStroke()
        NSColor.black.setFill()

        let window = NSRect(x: 1.0, y: 3.0, width: 13.4, height: 13.6)
        let frame = NSBezierPath(roundedRect: window.insetBy(dx: 0.72, dy: 0.72), xRadius: 2.6, yRadius: 2.6)
        frame.lineWidth = 1.45
        frame.stroke()

        let dividerY = window.maxY - 3.7
        let divider = NSBezierPath()
        divider.move(to: NSPoint(x: window.minX + 0.4, y: dividerY))
        divider.line(to: NSPoint(x: window.maxX - 0.4, y: dividerY))
        divider.lineWidth = 1.0
        divider.stroke()

        let dotY = (dividerY + window.maxY) / 2 - 0.55
        for index in 0..<3 {
            let x = window.minX + 2.0 + CGFloat(index) * 1.75
            NSBezierPath(ovalIn: NSRect(x: x, y: dotY, width: 1.1, height: 1.1)).fill()
        }

        let cursor = cursorPath()
        knockOut {
            cursor.lineWidth = 2.6
            cursor.stroke()
            cursor.fill()
        }
        cursor.fill()

        switch badge {
        case .none:
            break
        case .stopped:
            let rect = NSRect(x: 13.6, y: 13.6, width: 4.2, height: 4.2)
            knockOut {
                NSBezierPath(roundedRect: rect.insetBy(dx: -1.1, dy: -1.1), xRadius: 1.6, yRadius: 1.6).fill()
            }
            NSBezierPath(roundedRect: rect, xRadius: 0.8, yRadius: 0.8).fill()
        case .update:
            let rect = NSRect(x: 13.4, y: 13.4, width: 4.6, height: 4.6)
            knockOut {
                NSBezierPath(ovalIn: rect.insetBy(dx: -1.1, dy: -1.1)).fill()
            }
            NSBezierPath(ovalIn: rect).fill()
        }
    }
}

/// Version shown in the menu header, read from the bundle so it never goes stale.
@MainActor
enum AppVersionInfo {
    static var shortVersion: String {
        let raw = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return raw.isEmpty ? "1.1.4" : raw
    }

    static var displayVersion: String { "v" + shortVersion }
}

/// Small monospaced capsule showing the app version beside the menu title.
final class VersionPillView: NSView {
    private var value = ""
    private let font = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .semibold)
    private let horizontalPadding: CGFloat = 6

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = true
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private var attributes: [NSAttributedString.Key: Any] {
        [.font: font, .foregroundColor: NSColor.secondaryLabelColor]
    }

    var displayedValue: String { value }

    func update(_ value: String) {
        self.value = value
        invalidateIntrinsicContentSize()
        needsDisplay = true
        setAccessibilityLabel(value)
    }

    override var intrinsicContentSize: NSSize {
        let w = ceil((value as NSString).size(withAttributes: attributes).width)
        return NSSize(width: w + horizontalPadding * 2, height: 16)
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: bounds.height / 2, yRadius: bounds.height / 2)
        NSColor.labelColor.withAlphaComponent(0.08).setFill()
        path.fill()
        NSColor.labelColor.withAlphaComponent(0.14).setStroke()
        path.lineWidth = 0.5
        path.stroke()
        let text = value as NSString
        let size = text.size(withAttributes: attributes)
        text.draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2), withAttributes: attributes)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}
