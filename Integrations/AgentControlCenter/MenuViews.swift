import AppKit
import Foundation

/// Shared layout constants for the custom menu views.
enum AgentMenuLayout {
    static let width: CGFloat = 300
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

/// Small rounded capsule: colored dot + short text (daemon state, session mode).
final class StatusPillView: NSView {
    private let text = label("", size: 11, weight: .medium, color: .labelColor)
    private var tone: NSColor = .systemGray

    /// Measured text width (never the possibly compressed intrinsic size of the field).
    var textWidth: CGFloat { ceil((text.stringValue as NSString).size(withAttributes: [.font: text.font ?? NSFont.systemFont(ofSize: 11, weight: .medium)]).width) + 2 }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        // Frame-based layout: opt out of Auto Layout so the menu's constraint engine
        // never compresses the pill or its label.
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
        NSBezierPath(ovalIn: NSRect(x: 7, y: bounds.midY - 3, width: 6, height: 6)).fill()
    }

    override func layout() {
        super.layout()
        let h = text.intrinsicContentSize.height
        text.frame = NSRect(x: 18, y: (bounds.height - h) / 2, width: max(textWidth, bounds.width - 18 - 7), height: h)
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
    private let idleLabel = label(AgentControlMenuPresentation.idleText, size: 11, weight: .regular, color: .secondaryLabelColor)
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
        let pill = AgentControlMenuPresentation.daemonPill(daemon, keepalive: keepalive, agentGranted: agentGranted)
        daemonPill.update(pill.text, tone: pill.tone)
        let badge = AgentControlMenuPresentation.sessionBadge(mode: record.mode, allowOnce: record.allowOnce)
        modeBadge.update(badge.text, tone: badge.tone)
        rows = AgentControlMenuPresentation.detailRows(record)
        idleLabel.isHidden = !rows.isEmpty
        for (index, pair) in rowLabels.enumerated() {
            let visible = index < rows.count
            pair.0.isHidden = !visible
            pair.1.isHidden = !visible
            if visible {
                pair.0.stringValue = rows[index].label
                pair.1.stringValue = rows[index].value
            }
        }
        let detailHeight: CGFloat = rows.isEmpty ? 16 : CGFloat(rows.count) * 17
        let height = 10 + 18 + 8 + detailHeight + 9
        if frame.height != height { setFrameSize(NSSize(width: AgentMenuLayout.width, height: height)) }
        needsLayout = true
        setAccessibilityLabel("XYZLCU，\(pill.text)，会话\(badge.text)，\(rows.isEmpty ? AgentControlMenuPresentation.idleText : rows.map { "\($0.label) \($0.value)" }.joined(separator: "，"))")
    }

    override func layout() {
        super.layout()
        let inset = AgentMenuLayout.inset
        let top = bounds.height - 10 - 18
        title.sizeToFit()
        title.frame.origin = NSPoint(x: inset, y: top + (18 - title.frame.height) / 2)

        let badgeSize = modeBadge.intrinsicContentSize
        modeBadge.frame = NSRect(x: bounds.width - inset - badgeSize.width, y: top, width: badgeSize.width, height: 18)
        let pillSize = daemonPill.intrinsicContentSize
        daemonPill.frame = NSRect(x: modeBadge.frame.minX - 5 - pillSize.width, y: top, width: pillSize.width, height: 18)

        var y = top - 8
        if rows.isEmpty {
            y -= 16
            idleLabel.frame = NSRect(x: inset, y: y, width: bounds.width - inset * 2, height: 16)
        } else {
            for index in 0..<rows.count {
                y -= 17
                let (key, value) = rowLabels[index]
                key.frame = NSRect(x: inset, y: y, width: 30, height: 16)
                value.frame = NSRect(x: inset + 34, y: y, width: bounds.width - inset * 2 - 34, height: 16)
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
        guard chosen != selectedSegment || true else { return }
        selectedSegment = chosen
        if let action { sendAction(action, to: target) }
    }
}

/// Compact 0.15.2 / 0.15.3 status lines: Guide, session-scope, takeover, latency.
/// Labels wrap instead of truncating so the redesigned header pills stay intact.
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
        guide.stringValue = guideText
        scope.stringValue = scopeText
        takeover.stringValue = takeoverText
        latency.stringValue = latencyText
        needsLayout = true
        setAccessibilityLabel([guideText, scopeText, takeoverText, latencyText].joined(separator: "，"))
    }

    override func layout() {
        super.layout()
        let inset = AgentMenuLayout.inset
        let width = bounds.width - inset * 2
        var y = bounds.height - 4
        for field in [guide, scope, takeover, latency] {
            y -= 18
            field.frame = NSRect(x: inset, y: y, width: width, height: 16)
        }
    }
}

/// Speed section: segmented control with the four tiers and a one-line hint.
/// The "速度档位" title is a native section header above this view, so it aligns with the others.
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
        for (index, profile) in profiles.enumerated() {
            segments.setLabel(AgentControlMenuPresentation.speedTitle(profile), forSegment: index)
        }
        translatesAutoresizingMaskIntoConstraints = true
        for view in [segments, hint] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = true
            addSubview(view)
        }
        segments.setAccessibilityLabel("速度档位")
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func update(speed: SpeedProfile) {
        if let index = profiles.firstIndex(of: speed), segments.selectedSegment != index {
            segments.selectedSegment = index
        }
        hint.stringValue = AgentControlMenuPresentation.speedHint(speed)
    }

    override func layout() {
        super.layout()
        let inset = AgentMenuLayout.inset
        let width = bounds.width - inset * 2
        segments.frame = NSRect(x: inset, y: bounds.height - 5 - 22, width: width, height: 22)
        hint.frame = NSRect(x: inset, y: 7, width: width, height: 15)
    }
}
