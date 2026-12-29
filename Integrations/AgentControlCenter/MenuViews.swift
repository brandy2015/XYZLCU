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
    /// Higher-contrast rendering: tinted text and a stronger fill (unified header status pill).
    var emphasized = false
    var displayedText: String { text.stringValue }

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
        if emphasized {
            text.font = .systemFont(ofSize: 11, weight: .semibold)
            text.textColor = tone == .gray ? .secondaryLabelColor : self.tone
        }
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
        tone.withAlphaComponent(emphasized ? 0.22 : 0.16).setFill()
        path.fill()
        tone.withAlphaComponent(emphasized ? 0.5 : 0.35).setStroke()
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

/// Top-of-menu status card: 32 pt app logo, bold title + version pill, high-contrast subtitle,
/// one unified status pill (daemon state · session mode) on the trailing side, and compact activity rows.
final class StatusHeaderView: NSView {
    private let logoView = NSImageView()
    private let title = label("XYZLCU", size: 13, weight: .bold, color: .labelColor)
    private let versionPill = VersionPillView()
    private let statusPill = StatusPillView()
    private let idleLabel = label("", size: 11, weight: .medium, color: .labelColor.withAlphaComponent(0.72))
    private var rowLabels: [(NSTextField, NSTextField)] = []
    private var rows: [AgentControlMenuPresentation.DetailRow] = []
    private let separator = NSBox()
    private static let logoSide: CGFloat = 32
    private static let blockHeight: CGFloat = 36
    private static let pillHeight: CGFloat = 20

    var displayedVersion: String { versionPill.displayedValue }
    var hasBrandLogo: Bool { logoView.image != nil }
    var logoFrame: NSRect { logoView.frame }
    /// Text of the single unified status pill, e.g. "运行中 · 开放".
    var unifiedStatusText: String { statusPill.displayedText }
    /// Exactly one status capsule is visible in the header (no stacked badges).
    var visibleStatusBadgeCount: Int {
        subviews.filter { ($0 is StatusPillView || $0 is ModeBadgeView) && !$0.isHidden }.count
    }
    var statusPillFrame: NSRect { statusPill.frame }
    var titleFrame: NSRect { title.frame }
    var versionFrame: NSRect { versionPill.frame }
    var subtitleFrame: NSRect { idleLabel.frame }

    /// Combines daemon state and session mode into one pill; the tone reflects the most severe state.
    static func unifiedStatus(record: AgentControlRecord, daemon: AgentDaemonDisplayState,
                              keepalive: Bool, agentGranted: Bool) -> (text: String, tone: AgentControlMenuPresentation.Tone) {
        let pill = LocalizedMenuPresentation.daemonPill(daemon, keepalive: keepalive, agentGranted: agentGranted)
        let badge = LocalizedMenuPresentation.sessionBadge(mode: record.mode, allowOnce: record.allowOnce)
        let tone: AgentControlMenuPresentation.Tone
        if record.mode == .stopped || record.mode == .denied {
            tone = .red
        } else if daemon == .stopped && pill.tone == .red {
            tone = .red
        } else if record.mode == .takeover || record.mode == .confirm || daemon == .restarting {
            tone = .orange
        } else if daemon != .running {
            tone = .gray
        } else {
            tone = badge.tone
        }
        return (pill.text + " · " + badge.text, tone)
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: NSRect(x: 0, y: 0, width: AgentMenuLayout.width, height: 76))
        translatesAutoresizingMaskIntoConstraints = true
        logoView.image = Bundle.main.image(forResource: "AppIcon") ?? NSApp.applicationIconImage
        logoView.imageScaling = .scaleProportionallyUpOrDown
        logoView.imageAlignment = .alignCenter
        logoView.setAccessibilityElement(false)
        statusPill.emphasized = true
        for view in [logoView, title, versionPill, statusPill, idleLabel] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = true
            addSubview(view)
        }
        versionPill.update(AppVersionInfo.displayVersion)
        separator.boxType = .separator
        addSubview(separator)
        for _ in 0..<4 {
            let key = label("", size: 11, weight: .regular, color: .secondaryLabelColor)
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
        let unified = Self.unifiedStatus(record: record, daemon: daemon, keepalive: keepalive, agentGranted: agentGranted)
        statusPill.update(unified.text, tone: unified.tone)
        let pill = LocalizedMenuPresentation.daemonPill(daemon, keepalive: keepalive, agentGranted: agentGranted)
        let badge = LocalizedMenuPresentation.sessionBadge(mode: record.mode, allowOnce: record.allowOnce)
        rows = LocalizedMenuPresentation.detailRows(record)
        let idleText = L10n.t("header.idle")
        idleLabel.stringValue = idleText
        idleLabel.textColor = .labelColor.withAlphaComponent(0.72)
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
        // Longer development versions and translated states must fit together.
        let leading = AgentMenuLayout.inset * 2 + Self.logoSide + 9 + title.intrinsicContentSize.width
        let badges = 6 + versionPill.intrinsicContentSize.width + 10 + statusPill.intrinsicContentSize.width
        let size = NSSize(width: max(AgentMenuLayout.width, ceil(leading + badges)), height: height)
        if frame.size != size { setFrameSize(size) }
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
        let titleRowY = blockTop - 1 - titleRowHeight
        let subtitleY = blockBottom + 1

        title.sizeToFit()
        let versionSize = versionPill.intrinsicContentSize
        let pillSize = statusPill.intrinsicContentSize
        let gap: CGFloat = 9
        let pillY = blockBottom + (Self.blockHeight - Self.pillHeight) / 2

        if rtl {
            logoView.frame = NSRect(x: bounds.width - inset - logo, y: logoY, width: logo, height: logo)
            let titleRight = logoView.frame.minX - gap
            title.frame = NSRect(x: titleRight - title.frame.width, y: titleRowY + (titleRowHeight - title.frame.height) / 2,
                                 width: title.frame.width, height: title.frame.height)
            versionPill.frame = NSRect(x: title.frame.minX - 6 - versionSize.width, y: titleRowY + (titleRowHeight - 16) / 2,
                                       width: versionSize.width, height: 16)
            statusPill.frame = NSRect(x: inset, y: pillY, width: pillSize.width, height: Self.pillHeight)
        } else {
            logoView.frame = NSRect(x: inset, y: logoY, width: logo, height: logo)
            let titleLeft = logoView.frame.maxX + gap
            title.frame = NSRect(x: titleLeft, y: titleRowY + (titleRowHeight - title.frame.height) / 2,
                                 width: title.frame.width, height: title.frame.height)
            versionPill.frame = NSRect(x: title.frame.maxX + 6, y: titleRowY + (titleRowHeight - 16) / 2,
                                       width: versionSize.width, height: 16)
            statusPill.frame = NSRect(x: bounds.width - inset - pillSize.width, y: pillY, width: pillSize.width, height: Self.pillHeight)
        }

        // Subtitle sits directly under the title, aligned with its leading edge, ending before the status pill.
        let textLeading = rtl ? title.frame.maxX : title.frame.minX
        let leadingLimit = rtl ? (statusPill.frame.maxX + 8) : textLeading
        let trailingLimit = rtl ? textLeading : (statusPill.frame.minX - 8)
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
                    value.frame = NSRect(x: inset, y: y, width: keyWidth, height: 16)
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

/// Compact rounded telemetry & scope card replacing the four raw status lines:
/// row 1 = mode · app scope · clipboard, row 2 = dispatch state (with dot) and monospaced latency.
final class TelemetryCardView: NSView {
    private let card = NSView()
    private let summary = label("", size: 11, weight: .medium, color: .labelColor.withAlphaComponent(0.82))
    private let dispatchDot = NSView()
    private let dispatch = label("", size: 11, weight: .semibold, color: .labelColor)
    private let latency = label("", size: 11, weight: .regular, color: .secondaryLabelColor)
    private var tone: NSColor = .systemGreen
    private static let cardHeight: CGFloat = 54

    var summaryText: String { summary.stringValue }
    var dispatchText: String { dispatch.stringValue }
    var latencyText: String { latency.stringValue }
    var cardFrame: NSRect { card.frame }

    override init(frame frameRect: NSRect) {
        super.init(frame: NSRect(x: 0, y: 0, width: AgentMenuLayout.width, height: Self.cardHeight + 8))
        translatesAutoresizingMaskIntoConstraints = true
        card.wantsLayer = true
        card.layer?.cornerRadius = 9
        card.layer?.cornerCurve = .continuous
        card.layer?.borderWidth = 1
        card.translatesAutoresizingMaskIntoConstraints = true
        addSubview(card)
        dispatchDot.wantsLayer = true
        dispatchDot.layer?.cornerRadius = 3
        latency.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        for view in [summary, dispatchDot, dispatch, latency] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = true
            card.addSubview(view)
        }
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func applyCardColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            card.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.055).cgColor
            card.layer?.borderColor = NSColor.labelColor.withAlphaComponent(0.12).cgColor
            dispatchDot.layer?.backgroundColor = tone.cgColor
        }
    }

    func update(summaryText: String, dispatchText: String, tone dispatchTone: AgentControlMenuPresentation.Tone, latencyText: String) {
        userInterfaceLayoutDirection = L10n.layoutDirection
        summary.stringValue = summaryText
        dispatch.stringValue = dispatchText
        latency.stringValue = latencyText
        tone = .tone(dispatchTone)
        dispatch.textColor = dispatchTone == .gray ? .secondaryLabelColor : tone
        applyCardColors()
        needsLayout = true
        setAccessibilityLabel([summaryText, dispatchText, latencyText].joined(separator: ", "))
    }

    override func layout() {
        super.layout()
        let inset = AgentMenuLayout.inset
        card.frame = NSRect(x: inset, y: 4, width: bounds.width - inset * 2, height: bounds.height - 8)
        let pad: CGFloat = 11
        let cw = card.bounds.width
        let ch = card.bounds.height
        let rtl = L10n.isRTL
        let inner = cw - pad * 2
        let row1Y = ch - 8 - 16
        let row2Y: CGFloat = 8
        summary.alignment = rtl ? .right : .left
        summary.frame = NSRect(x: pad, y: row1Y, width: inner, height: 16)

        latency.sizeToFit()
        let latencyW = min(ceil(latency.frame.width) + 2, inner * 0.6)
        dispatch.sizeToFit()
        let dot: CGFloat = 6
        let dispatchW = min(ceil(dispatch.frame.width) + 2, inner - latencyW - dot - 6 - 10)
        if rtl {
            dispatchDot.frame = NSRect(x: cw - pad - dot, y: row2Y + 5, width: dot, height: dot)
            dispatch.alignment = .right
            dispatch.frame = NSRect(x: cw - pad - dot - 6 - dispatchW, y: row2Y, width: dispatchW, height: 16)
            latency.alignment = .left
            latency.frame = NSRect(x: pad, y: row2Y, width: latencyW, height: 16)
        } else {
            dispatchDot.frame = NSRect(x: pad, y: row2Y + 5, width: dot, height: dot)
            dispatch.alignment = .left
            dispatch.frame = NSRect(x: pad + dot + 6, y: row2Y, width: dispatchW, height: 16)
            latency.alignment = .right
            latency.frame = NSRect(x: cw - pad - latencyW, y: row2Y, width: latencyW, height: 16)
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyCardColors()
    }
}

/// Legacy name kept for source compatibility.
typealias UpgradeStatusView = TelemetryCardView
/// Speed section: "速度档位" title on the left and the active tier hint on the right of the same
/// top line, with the five-tier segmented control underneath.
final class SpeedSegmentView: NSView {
    let segments = MenuSegmentedControl()
    private let titleLabel = label("", size: 11, weight: .semibold, color: .secondaryLabelColor)
    private let hint = label("", size: 11, weight: .regular, color: .secondaryLabelColor)

    let profiles = AgentControlMenuPresentation.speedOrder

    var titleText: String { titleLabel.stringValue }
    var hintText: String { hint.stringValue }
    var titleFrame: NSRect { titleLabel.frame }
    var hintFrame: NSRect { hint.frame }

    override init(frame frameRect: NSRect) {
        super.init(frame: NSRect(x: 0, y: 0, width: AgentMenuLayout.width, height: 50))
        segments.segmentCount = profiles.count
        segments.trackingMode = .selectOne
        segments.segmentDistribution = .fillEqually
        segments.controlSize = .small
        segments.segmentStyle = .rounded
        translatesAutoresizingMaskIntoConstraints = true
        for view in [segments, titleLabel, hint] as [NSView] {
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
        titleLabel.stringValue = L10n.t("menu.section.speed")
        segments.setAccessibilityLabel(L10n.t("menu.section.speed"))
        let rtl = L10n.isRTL
        titleLabel.alignment = rtl ? .right : .left
        hint.alignment = rtl ? .left : .right
    }

    func update(speed: SpeedProfile) {
        applyLocalization()
        if let index = profiles.firstIndex(of: speed), segments.selectedSegment != index {
            segments.selectedSegment = index
        }
        hint.stringValue = LocalizedMenuPresentation.speedHint(speed)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let inset = AgentMenuLayout.inset
        let width = bounds.width - inset * 2
        let rtl = L10n.isRTL
        let topY = bounds.height - 5 - 15
        titleLabel.sizeToFit()
        let titleW = min(ceil(titleLabel.frame.width) + 2, width * 0.45)
        hint.sizeToFit()
        let hintW = max(20, width - titleW - 8)
        if rtl {
            titleLabel.frame = NSRect(x: bounds.width - inset - titleW, y: topY, width: titleW, height: 15)
            hint.frame = NSRect(x: inset, y: topY, width: hintW, height: 15)
        } else {
            titleLabel.frame = NSRect(x: inset, y: topY, width: titleW, height: 15)
            hint.frame = NSRect(x: bounds.width - inset - hintW, y: topY, width: hintW, height: 15)
        }
        segments.frame = NSRect(x: inset, y: 6, width: width, height: 22)
    }
}

/// Legacy name kept for source compatibility.
typealias SpeedControlView = SpeedSegmentView

/// Rounded pill button used by the quick control bar; handles clicks while the menu tracks events.
final class QuickControlButton: NSView {
    enum Style { case neutral, danger, success }

    private(set) var title = ""
    private var symbolName = ""
    private var style: Style = .neutral
    var onClick: (() -> Void)?
    private let font = NSFont.systemFont(ofSize: 12, weight: .semibold)
    private var pressed = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = true
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    var displayedTitle: String { title }
    var currentStyle: Style { style }

    func configure(title: String, symbol: String, style: Style) {
        self.title = title
        self.symbolName = symbol
        self.style = style
        setAccessibilityLabel(title)
        needsDisplay = true
    }

    private var tint: NSColor {
        switch style {
        case .neutral: return .labelColor
        case .danger: return .systemRed
        case .success: return .systemGreen
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 8, yRadius: 8)
        let base = tint
        let fillAlpha: CGFloat
        switch style {
        case .neutral: fillAlpha = pressed ? 0.16 : 0.08
        case .danger: fillAlpha = pressed ? 0.30 : 0.18
        case .success: fillAlpha = pressed ? 0.34 : 0.22
        }
        base.withAlphaComponent(fillAlpha).setFill()
        path.fill()
        base.withAlphaComponent(style == .neutral ? 0.16 : 0.42).setStroke()
        path.lineWidth = 1
        path.stroke()

        let textColor: NSColor = style == .neutral ? .labelColor : base
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: textColor]
        let textSize = (title as NSString).size(withAttributes: attrs)
        var icon: NSImage? = nil
        if let symbol = NSImage(systemSymbolName: symbolName, accessibilityDescription: title) {
            let config = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
                .applying(NSImage.SymbolConfiguration(paletteColors: [textColor]))
            icon = symbol.withSymbolConfiguration(config)
        }
        let iconSide: CGFloat = icon == nil ? 0 : 15
        let gap: CGFloat = icon == nil ? 0 : 5
        let total = iconSide + gap + textSize.width
        var x = (bounds.width - total) / 2
        let rtl = L10n.isRTL
        if rtl { x = bounds.width - x - total }
        // Draw icon then text along the leading direction.
        let iconX = rtl ? x + textSize.width + gap : x
        let textX = rtl ? x : x + iconSide + gap
        if let icon {
            icon.draw(in: NSRect(x: iconX, y: (bounds.height - iconSide) / 2, width: iconSide, height: iconSide))
        }
        (title as NSString).draw(at: NSPoint(x: textX, y: (bounds.height - textSize.height) / 2), withAttributes: attrs)
    }

    override func mouseDown(with event: NSEvent) {
        pressed = true
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        let wasPressed = pressed
        pressed = false
        needsDisplay = true
        let point = convert(event.locationInWindow, from: nil)
        guard wasPressed, bounds.contains(point) else { return }
        enclosingMenuItem?.menu?.cancelTracking()
        onClick?()
    }

    override func accessibilityPerformPress() -> Bool {
        enclosingMenuItem?.menu?.cancelTracking()
        onClick?()
        return true
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}

/// Side-by-side quick control bar: 人工接管 / 恢复派发 on the leading side, 紧急停止 (or 重置接管 when halted) on the trailing side.
final class QuickControlBarView: NSView {
    enum LeadingAction: Equatable { case takeover, resume }
    enum TrailingAction: Equatable { case emergencyStop, reset }

    let leadingButton = QuickControlButton()
    let trailingButton = QuickControlButton()
    private(set) var leadingAction: LeadingAction = .takeover
    private(set) var trailingAction: TrailingAction = .emergencyStop

    var onTakeover: (() -> Void)?
    var onResume: (() -> Void)?
    var onEmergencyStop: (() -> Void)?
    var onReset: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: NSRect(x: 0, y: 0, width: AgentMenuLayout.width, height: 42))
        translatesAutoresizingMaskIntoConstraints = true
        addSubview(leadingButton)
        addSubview(trailingButton)
        leadingButton.onClick = { [weak self] in
            guard let self else { return }
            if self.leadingAction == .resume { self.onResume?() } else { self.onTakeover?() }
        }
        trailingButton.onClick = { [weak self] in
            guard let self else { return }
            if self.trailingAction == .reset { self.onReset?() } else { self.onEmergencyStop?() }
        }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Decide which actions the two buttons offer for the current state.
    static func actions(mode: AgentControlMode, takeoverPending: Bool, loopTripped: Bool) -> (LeadingAction, TrailingAction) {
        let halted = mode == .stopped || loopTripped
        let needsResume = halted || mode == .takeover || mode == .denied || takeoverPending
        return (needsResume ? .resume : .takeover, halted ? .reset : .emergencyStop)
    }

    func update(mode: AgentControlMode, takeoverPending: Bool, loopTripped: Bool) {
        userInterfaceLayoutDirection = L10n.layoutDirection
        let (leading, trailing) = Self.actions(mode: mode, takeoverPending: takeoverPending, loopTripped: loopTripped)
        leadingAction = leading
        trailingAction = trailing
        if leading == .resume {
            leadingButton.configure(title: L10n.t("menu.control.resume"), symbol: "play.fill", style: .success)
        } else {
            leadingButton.configure(title: L10n.t("menu.control.takeover"), symbol: "hand.raised.fill", style: .neutral)
        }
        if trailing == .reset {
            trailingButton.configure(title: L10n.t("menu.safety.reset_loop"), symbol: "arrow.counterclockwise", style: .danger)
        } else {
            trailingButton.configure(title: L10n.t("menu.control.emergency_stop"), symbol: "stop.fill", style: .danger)
        }
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let inset = AgentMenuLayout.inset
        let gap: CGFloat = 8
        let width = (bounds.width - inset * 2 - gap) / 2
        let h: CGFloat = 32
        let y = (bounds.height - h) / 2
        if L10n.isRTL {
            leadingButton.frame = NSRect(x: bounds.width - inset - width, y: y, width: width, height: h)
            trailingButton.frame = NSRect(x: inset, y: y, width: width, height: h)
        } else {
            leadingButton.frame = NSRect(x: inset, y: y, width: width, height: h)
            trailingButton.frame = NSRect(x: inset + width + gap, y: y, width: width, height: h)
        }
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
        // Rasterize into bitmap representations (1x and 2x). A drawing-handler
        // NSImage assigned to an NSStatusBarButton did not render in the menu bar,
        // while bitmap-backed template images display reliably.
        let image = NSImage(size: size)
        for scale in [1, 2] {
            let side = Int(size.width) * scale
            guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side,
                                             bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                             colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
                  let context = NSGraphicsContext(bitmapImageRep: rep) else { continue }
            rep.size = size
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            context.cgContext.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
            draw(badge: badge)
            NSGraphicsContext.restoreGraphicsState()
            image.addRepresentation(rep)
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
        if let development = Bundle.main.object(forInfoDictionaryKey: "XYZLCUDevelopmentVersion") as? String,
           !development.isEmpty { return development }
        let raw = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return raw.isEmpty ? "2.0.0-dev.2026122901" : raw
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
