import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

// MARK: - Presentation model

private enum ReadinessTone {
    case pass, warn, fail

    init(status: String) {
        switch status {
        case "pass": self = .pass
        case "fail": self = .fail
        default: self = .warn
        }
    }

    var color: NSColor {
        switch self {
        case .pass: return .systemGreen
        case .warn: return .systemOrange
        case .fail: return .systemRed
        }
    }

    var symbol: String {
        switch self {
        case .pass: return "checkmark.circle.fill"
        case .warn: return "exclamationmark.triangle.fill"
        case .fail: return "xmark.circle.fill"
        }
    }

    @MainActor var spoken: String {
        switch self {
        case .pass: return L10n.t("readiness.tone.pass")
        case .warn: return L10n.t("readiness.tone.warn")
        case .fail: return L10n.t("readiness.tone.fail")
        }
    }
}

/// One rendered row. "detail" keeps the original diagnostic text.
private struct ReadinessItem {
    var id: String
    var title: String
    var summary: String
    var tone: ReadinessTone
    var pill: String?
    var pillTone: ReadinessTone = .pass
    var pillEmphasized = false
    var detail: String
    var permission: PermissionKind?
    var granted: Bool?
    /// Inline repair / helper actions shown at the trailing edge of the row.
    var actions: [RowAction] = []
    /// Permission rows: offer relaunch (Screen Recording grants apply after a relaunch).
    var offerRelaunch = false
}

private enum RowAction {
    case resumeDispatch
    case registerCodex
    case copyConfig
    case checkForUpdates
    case upgradeNow

    @MainActor var title: String {
        switch self {
        case .resumeDispatch: return L10n.t("readiness.action.resume")
        case .registerCodex: return L10n.t("readiness.action.register")
        case .copyConfig: return L10n.t("readiness.action.copy")
        case .checkForUpdates: return L10n.t("readiness.action.check_updates")
        case .upgradeNow: return L10n.t("readiness.action.upgrade_now")
        }
    }

    @MainActor var help: String {
        switch self {
        case .resumeDispatch: return L10n.t("readiness.action.resume_help")
        case .registerCodex: return L10n.t("readiness.action.register_help")
        case .copyConfig: return L10n.t("readiness.action.copy_help")
        case .checkForUpdates: return L10n.t("readiness.action.check_updates_help")
        case .upgradeNow: return L10n.t("readiness.action.upgrade_now_help")
        }
    }
}

private enum PermissionKind { case accessibility, screenRecording }

private struct ReadinessSnapshot {
    var accessibility: Bool
    var screenRecording: Bool
    var signingKind: String
    var stableSigning: Bool
    var doctor: [String: Any]?
    var corePath: String?
}

@MainActor
private enum ReadinessCopy {
    static func permission(id: String, title: String, granted: Bool, kind: PermissionKind) -> ReadinessItem {
        let row = AgentReadiness.permissionRow(id: id, english: title, chinese: title, granted: granted)
        let summary: String
        if granted {
            summary = kind == .accessibility
                ? L10n.t("readiness.perm.accessibility.granted")
                : L10n.t("readiness.perm.screen.granted")
        } else {
            summary = L10n.t("readiness.perm.not_granted")
        }
        return ReadinessItem(id: id, title: title, summary: summary, tone: granted ? .pass : .fail,
                             detail: row.detail, permission: kind, granted: granted)
    }

    static func signing(kind: String, stable: Bool) -> ReadinessItem {
        let row = AgentReadiness.signingRow(kind: kind, stable: stable)
        let tone = ReadinessTone(status: row.status)
        let summary: String
        var pill: String? = kind.isEmpty ? nil : kind
        if kind == "developer-id" {
            summary = L10n.t("readiness.signing.developer_id")
            pill = "Developer ID"
        } else if stable {
            summary = L10n.t("readiness.signing.stable")
        } else if kind == "ad-hoc" || kind == "adhoc" {
            summary = L10n.t("readiness.signing.adhoc")
        } else if kind.isEmpty {
            summary = L10n.t("readiness.signing.missing")
            pill = nil
        } else {
            summary = L10n.f("readiness.signing.other", kind)
        }
        return ReadinessItem(id: "signing", title: L10n.t("readiness.signing.title"), summary: summary, tone: tone,
                             pill: pill, pillTone: tone, detail: row.detail)
    }

    static func core(_ layer: [String: Any]?, fallback: AgentReadinessRow, corePath: String?) -> ReadinessItem {
        let tone = ReadinessTone(status: fallback.status)
        guard let layer, layer["status"] != nil else {
            return ReadinessItem(id: "binary", title: L10n.t("readiness.core.title"),
                                 summary: L10n.t("readiness.core.missing"), tone: tone,
                                 detail: fallback.detail)
        }
        let version = layer["version"] as? String
        let signing = layer["signing"] as? String
        let source = layer["source"] as? String
        var parts: [String] = []
        if let source, !source.isEmpty { parts.append(source) }
        if let signing, !signing.isEmpty {
            parts.append(signing == "ad-hoc"
                ? L10n.t("readiness.core.signing_adhoc")
                : L10n.f("readiness.core.signing_named", signing))
        }
        let summary = parts.isEmpty
            ? (tone == .pass ? L10n.t("readiness.core.ok") : L10n.t("readiness.core.fail"))
            : parts.joined(separator: " · ")
        var detail = fallback.detail
        if let path = (layer["path"] as? String) ?? corePath, !detail.contains(path) { detail = path + "\n" + detail }
        return ReadinessItem(id: "binary", title: L10n.t("readiness.core.title"), summary: summary, tone: tone,
                             pill: version.map { "v" + $0 }, pillTone: tone, detail: detail)
    }

    static func softwareUpdate(status: UpdateStatusRecord?,
                               isChecking: Bool,
                               isUpgrading: Bool,
                               upgradeError: String?,
                               currentVersion: String) -> ReadinessItem {
        let title = L10n.t("readiness.update.title")
        if isUpgrading {
            return ReadinessItem(id: "update", title: title, summary: L10n.t("readiness.update.upgrading"),
                                 tone: .warn, pill: "v" + currentVersion, pillTone: .warn, detail: "")
        }
        if isChecking {
            return ReadinessItem(id: "update", title: title, summary: L10n.t("readiness.update.checking"),
                                 tone: .pass, pill: "v" + currentVersion, pillTone: .pass, detail: "")
        }
        if let err = upgradeError, !err.isEmpty {
            let actions: [RowAction] = status?.updateAvailable == true ? [.checkForUpdates, .upgradeNow] : [.checkForUpdates]
            return ReadinessItem(id: "update", title: title, summary: L10n.f("readiness.update.error", err),
                                 tone: .fail, pill: "v" + currentVersion, pillTone: .fail, detail: err, actions: actions)
        }
        if let status {
            if status.updateAvailable, let latest = status.latestVersion {
                return ReadinessItem(id: "update", title: title, summary: L10n.f("readiness.update.available", latest),
                                     tone: .warn, pill: "v" + latest, pillTone: .warn, pillEmphasized: true,
                                     detail: status.releaseUrl ?? "", actions: [.checkForUpdates, .upgradeNow])
            }
            if let err = status.error, !err.isEmpty {
                return ReadinessItem(id: "update", title: title, summary: L10n.f("readiness.update.error", err),
                                     tone: .warn, pill: "v" + currentVersion, pillTone: .warn,
                                     detail: err, actions: [.checkForUpdates])
            }
            return ReadinessItem(id: "update", title: title, summary: L10n.f("readiness.update.up_to_date", currentVersion),
                                 tone: .pass, pill: "v" + currentVersion, pillTone: .pass,
                                 detail: status.checkedAt, actions: [.checkForUpdates])
        }
        return ReadinessItem(id: "update", title: title, summary: L10n.f("readiness.update.not_checked", currentVersion),
                             tone: .pass, pill: "v" + currentVersion, pillTone: .pass,
                             detail: "", actions: [.checkForUpdates])
    }

    static func mcp(_ layer: [String: Any]?, fallback: AgentReadinessRow) -> ReadinessItem {
        let tone = ReadinessTone(status: fallback.status)
        guard let layer, layer["status"] != nil else {
            return ReadinessItem(id: "mcp", title: L10n.t("readiness.mcp.title"),
                                 summary: L10n.t("readiness.mcp.missing"), tone: tone,
                                 detail: fallback.detail)
        }
        let count = layer["toolCount"] as? Int
        let ping = layer["ping"] as? Bool
        let versions = layer["acceptedProtocolVersions"] as? [String] ?? []
        let summary: String
        if tone == .pass {
            switch (versions.isEmpty, ping == true) {
            case (true, false): summary = L10n.t("readiness.mcp.ok")
            case (true, true): summary = L10n.t("readiness.mcp.ok_ping")
            case (false, false): summary = L10n.f("readiness.mcp.ok_versions", versions.count)
            case (false, true): summary = L10n.f("readiness.mcp.ok_versions_ping", versions.count)
            }
        } else {
            summary = L10n.t("readiness.mcp.fail")
        }
        return ReadinessItem(id: "mcp", title: L10n.t("readiness.mcp.title"), summary: summary, tone: tone,
                             pill: count.map { L10n.f("readiness.mcp.tools_pill", $0) }, pillTone: tone, detail: fallback.detail)
    }

    static func focus(_ layer: [String: Any]?, fallback: AgentReadinessRow) -> ReadinessItem {
        let tone = ReadinessTone(status: fallback.status)
        let summary: String
        if let layer, layer["status"] != nil {
            if tone == .pass {
                summary = (layer["active"] as? Bool) == true
                    ? L10n.t("readiness.focus.active")
                    : L10n.t("readiness.focus.inactive")
            } else {
                summary = L10n.t("readiness.focus.fail")
            }
        } else {
            summary = L10n.t("readiness.focus.missing")
        }
        var item = ReadinessItem(id: "focus_status", title: L10n.t("readiness.focus.title"), summary: summary, tone: tone,
                                 detail: fallback.detail)
        if tone != .pass, fallback.detail.contains("AGENT_EMERGENCY_STOP") {
            item.summary = L10n.t("readiness.focus.emergency_stop")
            item.actions = [.resumeDispatch]
        }
        return item
    }

    static func registration(_ layer: [String: Any]?, fallback: AgentReadinessRow) -> ReadinessItem {
        let tone = ReadinessTone(status: fallback.status)
        let summary: String
        var detail = fallback.detail
        var pill: String?
        var pillEmphasized = false
        if let layer, layer["status"] != nil {
            let registered = layer["registered"] as? Bool
            let enabled = layer["enabled"] as? Bool
            if registered == true {
                summary = enabled == false ? L10n.t("readiness.reg.disabled") : L10n.t("readiness.reg.enabled")
                pill = enabled == false ? L10n.t("readiness.reg.pill.disabled") : L10n.t("readiness.reg.pill.registered")
                pillEmphasized = (enabled != false)
            } else if registered == false {
                summary = L10n.t("readiness.reg.not_registered")
                pill = L10n.t("readiness.reg.pill.unregistered")
            } else {
                summary = tone == .pass ? L10n.t("readiness.reg.ok") : L10n.t("readiness.reg.unknown")
            }
            if let hint = layer["hint"] as? String, !hint.isEmpty, !detail.contains(hint) {
                detail += "\n" + hint
            }
        } else {
            summary = L10n.t("readiness.reg.missing")
        }
        var item = ReadinessItem(id: "registration", title: L10n.t("readiness.reg.title"), summary: summary, tone: tone,
                                 pill: pill, pillTone: tone, pillEmphasized: pillEmphasized, detail: detail)
        if (layer?["registered"] as? Bool) == false {
            item.actions = [.copyConfig, .registerCodex]
        }
        return item
    }
}

// MARK: - Views

/// Rounded card with a subtle fill and hairline border; adapts to light and dark mode.
private final class ReadinessCardView: NSView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        applyColors()
    }
    required init?(coder: NSCoder) { nil }

    private func applyColors() {
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        layer?.backgroundColor = (dark ? NSColor.white.withAlphaComponent(0.045) : NSColor.black.withAlphaComponent(0.025)).cgColor
        layer?.borderColor = (dark ? NSColor.white.withAlphaComponent(0.10) : NSColor.black.withAlphaComponent(0.10)).cgColor
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }
}

/// Tinted capsule label that draws its own text, so it is never compressed to "…".
private final class ReadinessPillView: NSView {
    private var value = ""
    private var tone: NSColor = .systemGray
    private let font: NSFont
    private let showsDot: Bool
    private let horizontalPadding: CGFloat = 8
    private let pillHeight: CGFloat

    init(fontSize: CGFloat = 11, showsDot: Bool = false, height: CGFloat = 18) {
        self.font = .systemFont(ofSize: fontSize, weight: .medium)
        self.showsDot = showsDot
        self.pillHeight = height
        super.init(frame: .zero)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        setContentHuggingPriority(.required, for: .horizontal)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
    }
    required init?(coder: NSCoder) { nil }

    func update(_ value: String, color: NSColor) {
        self.value = value
        self.tone = color
        userInterfaceLayoutDirection = L10n.layoutDirection
        invalidateIntrinsicContentSize()
        needsDisplay = true
        setAccessibilityLabel(value)
    }

    private var attributes: [NSAttributedString.Key: Any] {
        [.font: font, .foregroundColor: tone == .systemGray ? NSColor.secondaryLabelColor : tone]
    }

    override var intrinsicContentSize: NSSize {
        let w = ceil((value as NSString).size(withAttributes: attributes).width)
        return NSSize(width: w + horizontalPadding * 2 + (showsDot ? 11 : 0), height: pillHeight)
    }

    override func draw(_ dirtyRect: NSRect) {
        let radius = showsDot ? bounds.height / 2 : 5
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: radius, yRadius: radius)
        tone.withAlphaComponent(0.15).setFill()
        path.fill()
        if showsDot {
            tone.withAlphaComponent(0.35).setStroke()
            path.lineWidth = 0.5
            path.stroke()
        }
        let text = value as NSString
        let size = text.size(withAttributes: attributes)
        let rtl = L10n.isRTL
        if showsDot {
            tone.setFill()
            if rtl {
                let dotX = bounds.width - horizontalPadding - 6
                NSBezierPath(ovalIn: NSRect(x: dotX, y: bounds.midY - 3, width: 6, height: 6)).fill()
                text.draw(at: NSPoint(x: horizontalPadding, y: (bounds.height - size.height) / 2), withAttributes: attributes)
            } else {
                NSBezierPath(ovalIn: NSRect(x: horizontalPadding, y: bounds.midY - 3, width: 6, height: 6)).fill()
                text.draw(at: NSPoint(x: horizontalPadding + 11, y: (bounds.height - size.height) / 2), withAttributes: attributes)
            }
        } else {
            text.draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2), withAttributes: attributes)
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}

/// "Details" disclosure with a chevron.
private final class DisclosureButton: NSButton {
    private(set) var expanded = false

    init(target: AnyObject?, action: Selector?) {
        super.init(frame: .zero)
        self.target = target
        self.action = action
        isBordered = false
        bezelStyle = .inline
        imagePosition = .imageLeading
        setButtonType(.momentaryChange)
        font = .systemFont(ofSize: 11, weight: .medium)
        contentTintColor = .secondaryLabelColor
        setContentCompressionResistancePriority(.required, for: .horizontal)
        setContentHuggingPriority(.required, for: .horizontal)
        userInterfaceLayoutDirection = L10n.layoutDirection
        render()
    }
    required init?(coder: NSCoder) { nil }

    func setExpanded(_ value: Bool) {
        expanded = value
        render()
    }

    private func render() {
        let config = NSImage.SymbolConfiguration(pointSize: 8, weight: .semibold)
        let collapsedSymbol = L10n.isRTL ? "chevron.left" : "chevron.right"
        image = NSImage(systemSymbolName: expanded ? "chevron.down" : collapsedSymbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(config)
        title = expanded ? L10n.t("readiness.disclosure.hide") : L10n.t("readiness.disclosure.show")
        setAccessibilityLabel(title)
    }
}

private final class ReadinessRowView: NSView {
    let item: ReadinessItem
    private let detailLabel = NSTextField(wrappingLabelWithString: "")
    private var disclosure: DisclosureButton?
    var onToggle: (() -> Void)?
    var onRequest: ((PermissionKind) -> Void)?
    var onReveal: (() -> Void)?
    var onRelaunch: (() -> Void)?
    var onAction: ((RowAction) -> Void)?
    private var actionButtons: [NSButton] = []

    init(item: ReadinessItem, showsDisclosure: Bool) {
        self.item = item
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        userInterfaceLayoutDirection = L10n.layoutDirection

        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: item.tone.symbol, accessibilityDescription: item.tone.spoken)?
            .withSymbolConfiguration(.init(pointSize: 17, weight: .medium))
        icon.contentTintColor = item.tone.color
        icon.translatesAutoresizingMaskIntoConstraints = false

        let title = NSTextField(labelWithString: item.title)
        title.font = .systemFont(ofSize: 13, weight: .medium)
        title.textColor = .labelColor
        title.setContentCompressionResistancePriority(.required, for: .horizontal)

        var titleViews: [NSView] = [title]
        if let pill = item.pill {
            let pillView = ReadinessPillView()
            let color: NSColor = item.pillTone == .pass ? (item.pillEmphasized ? .systemGreen : .systemGray) : item.pillTone.color
            pillView.update(pill, color: color)
            titleViews.append(pillView)
        }
        let titleLine = NSStackView(views: titleViews)
        titleLine.orientation = .horizontal
        titleLine.alignment = .centerY
        titleLine.spacing = 6
        titleLine.userInterfaceLayoutDirection = L10n.layoutDirection
        title.alignment = L10n.isRTL ? .right : .left
        title.baseWritingDirection = L10n.isRTL ? .rightToLeft : .leftToRight

        let summary = NSTextField(wrappingLabelWithString: item.summary)
        summary.font = .systemFont(ofSize: 11.5)
        summary.textColor = .secondaryLabelColor
        summary.maximumNumberOfLines = 2
        summary.alignment = L10n.isRTL ? .right : .left
        summary.baseWritingDirection = L10n.isRTL ? .rightToLeft : .leftToRight

        var textViews: [NSView] = [titleLine, summary]
        if showsDisclosure {
            let button = DisclosureButton(target: self, action: #selector(toggleDetail))
            disclosure = button
            let holder = NSStackView(views: [button])
            holder.orientation = .horizontal
            holder.userInterfaceLayoutDirection = L10n.layoutDirection
            textViews.append(holder)
            detailLabel.alignment = L10n.isRTL ? .right : .left
            detailLabel.stringValue = item.detail
            detailLabel.font = .monospacedSystemFont(ofSize: 10.5, weight: .regular)
            detailLabel.textColor = .tertiaryLabelColor
            detailLabel.isSelectable = true
            detailLabel.isHidden = true
            detailLabel.maximumNumberOfLines = 0
            textViews.append(detailLabel)
        }
        let text = NSStackView(views: textViews)
        text.orientation = .vertical
        text.userInterfaceLayoutDirection = L10n.layoutDirection
        text.alignment = .leading
        text.spacing = 3
        text.setCustomSpacing(5, after: summary)
        text.translatesAutoresizingMaskIntoConstraints = false
        text.setContentHuggingPriority(.defaultLow, for: .horizontal)

        var trailing: NSView?
        if let kind = item.permission {
            if item.granted == true {
                let badge = ReadinessPillView()
                badge.update(L10n.t("readiness.perm.badge_granted"), color: .systemGreen)
                trailing = badge
            } else {
                var controls: [NSView] = []
                let locate = NSButton(image: NSImage(systemSymbolName: "folder", accessibilityDescription: L10n.t("readiness.perm.reveal_a11y")) ?? NSImage(),
                                      target: self, action: #selector(revealApp))
                locate.bezelStyle = .rounded
                locate.controlSize = .regular
                locate.toolTip = L10n.t("readiness.perm.reveal_tooltip")
                locate.setAccessibilityLabel(L10n.t("readiness.perm.reveal_tooltip"))
                controls.append(locate)
                if kind == .screenRecording, item.offerRelaunch {
                    let relaunch = NSButton(title: L10n.t("readiness.perm.relaunch"), target: self, action: #selector(relaunchApp))
                    relaunch.bezelStyle = .rounded
                    relaunch.controlSize = .regular
                    relaunch.toolTip = L10n.t("readiness.perm.relaunch_tooltip")
                    relaunch.setAccessibilityLabel(L10n.t("readiness.perm.relaunch_tooltip"))
                    controls.append(relaunch)
                }
                let button = NSButton(title: L10n.t("readiness.perm.button_grant"), target: self, action: #selector(requestPermission))
                button.bezelStyle = .rounded
                button.controlSize = .regular
                button.bezelColor = .controlAccentColor
                button.tag = kind == .accessibility ? 1 : 2
                button.setAccessibilityLabel(L10n.f("readiness.perm.button_grant_a11y", item.title))
                controls.append(button)
                let group = NSStackView(views: controls)
                group.orientation = .horizontal
                group.alignment = .centerY
                group.spacing = 6
                group.userInterfaceLayoutDirection = L10n.layoutDirection
                trailing = group
            }
        } else if !item.actions.isEmpty {
            var controls: [NSView] = []
            for (index, action) in item.actions.enumerated() {
                let button = NSButton(title: action.title, target: self, action: #selector(runAction(_:)))
                button.bezelStyle = .rounded
                button.controlSize = .regular
                button.tag = index
                button.toolTip = action.help
                button.setAccessibilityLabel(action.title)
                if action != .copyConfig && action != .checkForUpdates { button.bezelColor = .controlAccentColor }
                actionButtons.append(button)
                controls.append(button)
            }
            let group = NSStackView(views: controls)
            group.orientation = .horizontal
            group.alignment = .centerY
            group.spacing = 6
                group.userInterfaceLayoutDirection = L10n.layoutDirection
            trailing = group
        }

        addSubview(icon)
        addSubview(text)
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            icon.topAnchor.constraint(equalTo: topAnchor, constant: 11),
            icon.widthAnchor.constraint(equalToConstant: 20),
            icon.heightAnchor.constraint(equalToConstant: 20),
            text.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 10),
            text.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            text.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10),
        ])
        if let trailing {
            trailing.translatesAutoresizingMaskIntoConstraints = false
            trailing.setContentCompressionResistancePriority(.required, for: .horizontal)
            trailing.setContentHuggingPriority(.required, for: .horizontal)
            addSubview(trailing)
            NSLayoutConstraint.activate([
                trailing.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
                trailing.centerYAnchor.constraint(equalTo: centerYAnchor),
                text.trailingAnchor.constraint(lessThanOrEqualTo: trailing.leadingAnchor, constant: -12),
            ])
        } else {
            text.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14).isActive = true
        }
        summary.widthAnchor.constraint(equalTo: text.widthAnchor).isActive = true
        // Keep the title line and disclosure flush with the leading edge of the text column
        // (right edge in RTL) even when the horizontal stacks would otherwise hug oddly.
        titleLine.leadingAnchor.constraint(equalTo: text.leadingAnchor).isActive = true
        if let disclosure {
            disclosure.leadingAnchor.constraint(equalTo: text.leadingAnchor).isActive = true
        }
        if showsDisclosure {
            detailLabel.widthAnchor.constraint(equalTo: text.widthAnchor).isActive = true
        }
        text.setAccessibilityLabel("\(item.title), \(item.tone.spoken), \(item.summary)")
    }
    required init?(coder: NSCoder) { nil }

    var isExpanded: Bool { disclosure?.expanded ?? false }

    func setExpanded(_ value: Bool) {
        disclosure?.setExpanded(value)
        detailLabel.isHidden = !value
    }

    @objc private func toggleDetail() {
        setExpanded(!isExpanded)
        onToggle?()
    }

    @objc private func requestPermission(_ sender: NSButton) {
        onRequest?(sender.tag == 1 ? .accessibility : .screenRecording)
    }

    @objc private func revealApp() { onReveal?() }

    @objc private func relaunchApp() { onRelaunch?() }

    @objc private func runAction(_ sender: NSButton) {
        guard sender.tag >= 0, sender.tag < item.actions.count else { return }
        onAction?(item.actions[sender.tag])
    }
}

// MARK: - Window

@MainActor
final class OnboardingController: NSWindowController {
    private let root = NSStackView()
    private let cardsStack = NSStackView()
    private let headerTitleLabel = NSTextField(labelWithString: "")
    private let headerSubtitleLabel = NSTextField(wrappingLabelWithString: "")
    private let overallPill = ReadinessPillView(fontSize: 11.5, showsDot: true, height: 22)
    private let recheckButton = NSButton()
    private let footerNoteLabel = NSTextField(labelWithString: "")
    private let doneButton = NSButton()
    /// Kept for accessibility: compact localized report summary.
    private let summary = NSTextField(wrappingLabelWithString: "")
    private var expandedIDs: Set<String> = []
    private var generation = 0
    private var placed = false
    private var isChecking = false
    private var permissionTimer: Timer?
    private var lastAccessibility: Bool?
    private var lastScreenRecording: Bool?
    private var lastSnapshot: ReadinessSnapshot?
    private var screenRequestClicked = UserDefaults.standard.bool(forKey: OnboardingController.screenRequestedKey)
    private var registrationNote: String?
    private static let screenRequestedKey = "xyzlcu.agent.readiness.screenRequested"
    var corePath: String?

    private static let contentWidth: CGFloat = 580

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: Self.contentWidth, height: 640),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = L10n.t("readiness.window.title")
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        super.init(window: window)

        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 12
        root.translatesAutoresizingMaskIntoConstraints = false

        cardsStack.orientation = .vertical
        cardsStack.alignment = .leading
        cardsStack.spacing = 12
        cardsStack.translatesAutoresizingMaskIntoConstraints = false

        let header = makeHeader()
        let footer = makeFooter()
        summary.isHidden = true

        for view in [header, cardsStack, footer] {
            root.addArrangedSubview(view)
            view.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true
        }
        root.setCustomSpacing(16, after: header)
        root.setCustomSpacing(14, after: cardsStack)

        let content = NSView()
        content.addSubview(root)
        window.contentView = content
        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            root.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            root.topAnchor.constraint(equalTo: content.topAnchor, constant: 6),
            root.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -16),
        ])
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.stopPermissionPolling() }
        }
        NotificationCenter.default.addObserver(forName: L10n.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.applyLocalization() }
        }
        NotificationCenter.default.addObserver(forName: UpdateMonitor.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                if let snapshot = self?.lastSnapshot {
                    self?.render(snapshot)
                }
            }
        }
        applyLocalization()
        refreshReadiness()
    }

    required init?(coder: NSCoder) { nil }

    // MARK: Header / footer

    private func makeHeader() -> NSView {
        let tile = NSView()
        tile.wantsLayer = true
        tile.layer?.cornerRadius = 9
        tile.layer?.cornerCurve = .continuous
        tile.layer?.backgroundColor = NSColor.controlAccentColor.cgColor
        tile.translatesAutoresizingMaskIntoConstraints = false
        let glyph = NSImageView()
        glyph.image = NSImage(systemSymbolName: "checkmark.shield.fill", accessibilityDescription: "XYZLCU")?
            .withSymbolConfiguration(.init(pointSize: 19, weight: .semibold))
        glyph.contentTintColor = .white
        glyph.translatesAutoresizingMaskIntoConstraints = false
        tile.addSubview(glyph)

        headerTitleLabel.font = .systemFont(ofSize: 17, weight: .semibold)
        headerSubtitleLabel.font = .systemFont(ofSize: 12)
        headerSubtitleLabel.textColor = .secondaryLabelColor
        headerSubtitleLabel.maximumNumberOfLines = 2
        let titles = NSStackView(views: [headerTitleLabel, headerSubtitleLabel])
        titles.orientation = .vertical
        titles.alignment = .leading
        titles.userInterfaceLayoutDirection = L10n.layoutDirection
        titles.spacing = 2
        titles.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)

        recheckButton.bezelStyle = .rounded
        recheckButton.controlSize = .regular
        recheckButton.imagePosition = .imageLeading
        recheckButton.target = self
        recheckButton.action = #selector(refresh)
        recheckButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        overallPill.setContentCompressionResistancePriority(.required, for: .horizontal)

        let header = NSStackView(views: [tile, titles, spacer, overallPill, recheckButton])
        header.orientation = .horizontal
        header.userInterfaceLayoutDirection = L10n.layoutDirection
        header.alignment = .centerY
        header.spacing = 10
        header.setCustomSpacing(12, after: tile)
        header.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            tile.widthAnchor.constraint(equalToConstant: 38),
            tile.heightAnchor.constraint(equalToConstant: 38),
            glyph.centerXAnchor.constraint(equalTo: tile.centerXAnchor),
            glyph.centerYAnchor.constraint(equalTo: tile.centerYAnchor),
        ])
        return header
    }

    private func makeFooter() -> NSView {
        footerNoteLabel.font = .systemFont(ofSize: 11)
        footerNoteLabel.textColor = .tertiaryLabelColor
        footerNoteLabel.lineBreakMode = .byWordWrapping
        footerNoteLabel.maximumNumberOfLines = 2
        footerNoteLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let lock = NSImageView()
        lock.image = NSImage(systemSymbolName: "lock.shield", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .regular))
        lock.contentTintColor = .tertiaryLabelColor
        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        doneButton.target = self
        doneButton.action = #selector(closeWindow)
        doneButton.bezelStyle = .rounded
        doneButton.keyEquivalent = "\r"
        let footer = NSStackView(views: [lock, footerNoteLabel, spacer, doneButton])
        footer.orientation = .horizontal
        footer.userInterfaceLayoutDirection = L10n.layoutDirection
        footer.alignment = .centerY
        footer.spacing = 5
        footer.translatesAutoresizingMaskIntoConstraints = false
        return footer
    }

    private func applyLocalization() {
        let direction = L10n.layoutDirection
        let align: NSTextAlignment = L10n.isRTL ? .right : .left
        window?.title = L10n.t("readiness.window.title")
        window?.contentView?.userInterfaceLayoutDirection = direction
        root.userInterfaceLayoutDirection = direction
        cardsStack.userInterfaceLayoutDirection = direction
        for view in root.arrangedSubviews {
            view.userInterfaceLayoutDirection = direction
            for sub in view.subviews { sub.userInterfaceLayoutDirection = direction }
        }
        headerTitleLabel.baseWritingDirection = L10n.isRTL ? .rightToLeft : .natural
        headerSubtitleLabel.baseWritingDirection = L10n.isRTL ? .rightToLeft : .natural
        footerNoteLabel.baseWritingDirection = L10n.isRTL ? .rightToLeft : .natural

        headerTitleLabel.stringValue = L10n.t("readiness.header.title")
        headerTitleLabel.alignment = align
        headerSubtitleLabel.stringValue = L10n.t("readiness.header.subtitle")
        headerSubtitleLabel.alignment = align
        recheckButton.setAccessibilityLabel(L10n.t("readiness.recheck"))
        footerNoteLabel.stringValue = L10n.t("readiness.footer.note")
        footerNoteLabel.alignment = align
        doneButton.title = L10n.t("readiness.footer.done")
        doneButton.setAccessibilityLabel(L10n.t("readiness.footer.done_a11y"))

        setChecking(isChecking)
        if let snapshot = lastSnapshot {
            render(snapshot)
        } else {
            overallPill.update(L10n.t("readiness.checking"), color: .systemGray)
        }
    }

    @objc private func closeWindow() { window?.close() }

    // MARK: Actions

    @objc func refresh() { refreshReadiness() }

    private func requestAX() {
        if !AXIsProcessTrusted() { XYZLCUAgentRequestAccessibility() }
        openPrivacySettings("Privacy_Accessibility")
        startPermissionPollingIfNeeded()
        refreshReadiness()
    }

    private func requestScreen() {
        if !CGPreflightScreenCaptureAccess() { _ = CGRequestScreenCaptureAccess() }
        screenRequestClicked = true
        UserDefaults.standard.set(true, forKey: Self.screenRequestedKey)
        openPrivacySettings("Privacy_ScreenCapture")
        startPermissionPollingIfNeeded()
        refreshReadiness()
    }

    private func openPrivacySettings(_ anchor: String) {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?" + anchor) else { return }
        NSWorkspace.shared.open(url)
    }

    private func revealAppInFinder() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }

    private func relaunchSelf() {
        let bundlePath = Bundle.main.bundleURL.path
        var attr: posix_spawnattr_t? = nil
        posix_spawnattr_init(&attr)
        defer { posix_spawnattr_destroy(&attr) }
        posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETSID))
        let args = [AgentControlMenuPresentation.relaunchShell] + AgentControlMenuPresentation.relaunchArguments(bundlePath: bundlePath)
        let argv: [UnsafeMutablePointer<CChar>?] = args.map { strdup($0) } + [nil]
        defer { for p in argv { free(p) } }
        var pid: pid_t = 0
        let rc = argv.withUnsafeBufferPointer { buffer in
            posix_spawn(&pid, AgentControlMenuPresentation.relaunchShell, nil, &attr, buffer.baseAddress, environ)
        }
        guard rc == 0 else { NSSound.beep(); return }
        NSApp.terminate(nil)
    }

    // MARK: Permission polling

    private func startPermissionPollingIfNeeded() {
        let missing = !(lastAccessibility ?? false) || !(lastScreenRecording ?? false)
        guard window?.isVisible == true, missing else {
            if !missing { stopPermissionPolling() }
            return
        }
        guard permissionTimer == nil else { return }
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.pollPermissions() }
        }
    }

    private func stopPermissionPolling() {
        permissionTimer?.invalidate()
        permissionTimer = nil
    }

    private func pollPermissions() {
        guard window?.isVisible == true else { stopPermissionPolling(); return }
        let ax = AXIsProcessTrusted()
        let screen = CGPreflightScreenCaptureAccess()
        if ax && screen { stopPermissionPolling() }
        if ax != lastAccessibility || screen != lastScreenRecording {
            refreshReadiness()
        }
    }

    // MARK: Repair actions

    private func perform(_ action: RowAction) {
        switch action {
        case .resumeDispatch:
            resumeDispatch()
            refreshReadiness()
        case .copyConfig:
            let config = Self.mcpConfigJSON(command: Self.installedXYZLCUPath())
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(config, forType: .string)
            registrationNote = L10n.t("readiness.note.copied")
            if let snapshot = lastSnapshot { render(snapshot) }
        case .registerCodex:
            confirmCodexRegistration()
        case .checkForUpdates:
            UpdateMonitor.shared.checkNow(force: true)
        case .upgradeNow:
            UpdateMonitor.shared.startUpgrade(preferredCLIPath: Self.installedXYZLCUPath())
        }
    }

    private func resumeDispatch() {
        var delivered = false
        if let core = corePath, FileManager.default.isExecutableFile(atPath: core) {
            let task = Process()
            task.executableURL = URL(fileURLWithPath: core)
            task.arguments = ["agent-control", "resume"]
            task.standardOutput = Pipe()
            task.standardError = Pipe()
            do {
                try task.run()
                task.waitUntilExit()
                delivered = task.terminationReason == .exit && task.terminationStatus == 0
            } catch {
                delivered = false
            }
        }
        if !delivered { Self.writeLocalResume() }
    }

    private nonisolated static func writeLocalResume() {
        let directory = NSHomeDirectory() + "/.xyzlcu"
        let path = directory + "/agent-control.json"
        try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true,
                                                 attributes: [.posixPermissions: 0o700])
        let lockFD = open(directory + "/agent-control.lock", O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        var locked = false
        if lockFD >= 0 { locked = flock(lockFD, LOCK_EX) == 0 }
        defer {
            if lockFD >= 0 {
                if locked { flock(lockFD, LOCK_UN) }
                Darwin.close(lockFD)
            }
        }
        var current = AgentControlRecord()
        if let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
           let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let parsed = AgentControlRecord.parse(object) {
            current = parsed
        }
        guard let next = AgentControlCenterState.apply("resume", to: current, now: Int(Date().timeIntervalSince1970)),
              let data = try? JSONSerialization.data(withJSONObject: next.object, options: [.sortedKeys]) else { return }
        try? data.write(to: URL(fileURLWithPath: path), options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
    }

    private nonisolated static func installedXYZLCUPath() -> String {
        let launcher = NSHomeDirectory() + "/.local/bin/xyzlcu"
        if FileManager.default.isExecutableFile(atPath: launcher) {
            return URL(fileURLWithPath: launcher).resolvingSymlinksInPath().path
        }
        return launcher
    }

    private nonisolated static func mcpConfigJSON(command: String) -> String {
        let object: [String: Any] = ["mcpServers": ["xyzlcu": ["command": command, "args": ["mcp"]]]]
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])) ?? Data()
        return String(data: data, encoding: .utf8) ?? ""
    }

    private func confirmCodexRegistration() {
        let command = Self.installedXYZLCUPath()
        let alert = NSAlert()
        alert.messageText = L10n.t("readiness.alert.register.title")
        alert.informativeText = L10n.f("readiness.alert.register.body", command)
        alert.addButton(withTitle: L10n.t("readiness.alert.register.confirm"))
        alert.addButton(withTitle: L10n.t("readiness.alert.register.cancel"))
        let handler: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            guard let self, response == .alertFirstButtonReturn else { return }
            switch Self.registerInCodexConfig(command: command) {
            case .success(let backup):
                self.registrationNote = backup.map {
                    L10n.f("readiness.note.registered_backup", ($0 as NSString).lastPathComponent)
                } ?? L10n.t("readiness.note.registered")
            case .alreadyPresent:
                self.registrationNote = L10n.t("readiness.note.already_present")
            case .readConfigFailed:
                self.registrationNote = L10n.f("readiness.note.failed", L10n.t("readiness.error.read_config"))
            case .backupFailed(let message):
                self.registrationNote = L10n.f("readiness.note.failed", L10n.f("readiness.error.backup_failed", message))
            case .writeFailed(let message):
                self.registrationNote = L10n.f("readiness.note.failed", message)
            }
            self.refreshReadiness()
        }
        if let window {
            alert.beginSheetModal(for: window, completionHandler: handler)
        } else {
            handler(alert.runModal())
        }
    }

    private enum RegistrationResult {
        case success(backup: String?)
        case alreadyPresent
        case readConfigFailed
        case backupFailed(String)
        case writeFailed(String)
    }

    private nonisolated static func registerInCodexConfig(command: String) -> RegistrationResult {
        let path = NSHomeDirectory() + "/.codex/config.toml"
        let fm = FileManager.default
        var text = ""
        var permissions: Any?
        if fm.fileExists(atPath: path) {
            guard let data = fm.contents(atPath: path), let body = String(data: data, encoding: .utf8) else {
                return .readConfigFailed
            }
            text = body
            permissions = (try? fm.attributesOfItem(atPath: path))?[.posixPermissions]
            if text.lowercased().contains("xyzlcu") { return .alreadyPresent }
        } else {
            do {
                try fm.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
            } catch {
                return .writeFailed(error.localizedDescription)
            }
        }
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            let normalized = line.lowercased().replacingOccurrences(of: "\"", with: "").replacingOccurrences(of: " ", with: "")
            if line.hasPrefix("["), normalized.contains("mcp_servers.xyzlcu") {
                return .alreadyPresent
            }
        }
        var backup: String?
        if fm.fileExists(atPath: path) {
            let stamp = Int(Date().timeIntervalSince1970)
            let candidate = path + ".xyzlcu-backup-" + String(stamp)
            do { try fm.copyItem(atPath: path, toPath: candidate) } catch { return .backupFailed(error.localizedDescription) }
            backup = candidate
        }
        let escaped = command.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        var updated = text
        if !updated.isEmpty && !updated.hasSuffix("\n") { updated += "\n" }
        if !updated.isEmpty { updated += "\n" }
        updated += "[mcp_servers.xyzlcu]\ncommand = \"" + escaped + "\"\nargs = [\"mcp\"]\n"
        do {
            try Data(updated.utf8).write(to: URL(fileURLWithPath: path), options: .atomic)
            if let permissions { try? fm.setAttributes([.posixPermissions: permissions], ofItemAtPath: path) }
        } catch {
            return .writeFailed(error.localizedDescription)
        }
        return .success(backup: backup)
    }

    func refreshReadiness() {
        generation += 1
        let current = generation
        setChecking(true)
        let core = corePath
        let bundle = Bundle.main.bundlePath
        DispatchQueue.global(qos: .userInitiated).async {
            let doctor = Self.runDoctor(corePath: core)
            let signing = Self.signingKind(bundlePath: bundle)
            let snapshot = ReadinessSnapshot(accessibility: AXIsProcessTrusted(),
                                             screenRecording: CGPreflightScreenCaptureAccess(),
                                             signingKind: signing.kind, stableSigning: signing.stable,
                                             doctor: doctor, corePath: core)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard current == self.generation else { return }
                    self.lastAccessibility = snapshot.accessibility
                    self.lastScreenRecording = snapshot.screenRecording
                    self.render(snapshot)
                    self.setChecking(false)
                    self.startPermissionPollingIfNeeded()
                }
            }
        }
    }

    private func setChecking(_ value: Bool) {
        isChecking = value
        recheckButton.isEnabled = !value
        recheckButton.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: L10n.t("readiness.recheck"))?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .semibold))
        recheckButton.title = value ? L10n.t("readiness.checking") : L10n.t("readiness.recheck")
    }

    // MARK: Rendering

    private func render(_ snapshot: ReadinessSnapshot) {
        let byID = Dictionary(AgentReadiness.doctorRows(from: snapshot.doctor).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let layers = snapshot.doctor?["layers"] as? [String: Any] ?? [:]
        func fallback(_ id: String) -> AgentReadinessRow {
            byID[id] ?? AgentReadinessRow(id: id, english: "", chinese: "", status: "warn", detail: "")
        }

        let permissions = [
            ReadinessCopy.permission(id: "accessibility", title: L10n.t("readiness.perm.accessibility.title"), granted: snapshot.accessibility, kind: .accessibility),
            ReadinessCopy.permission(id: "screenRecording", title: L10n.t("readiness.perm.screen.title"), granted: snapshot.screenRecording, kind: .screenRecording),
        ]
        let um = UpdateMonitor.shared
        let runtime = [
            ReadinessCopy.signing(kind: snapshot.signingKind, stable: snapshot.stableSigning),
            ReadinessCopy.core(layers["binary"] as? [String: Any], fallback: fallback("binary"), corePath: snapshot.corePath),
            ReadinessCopy.softwareUpdate(status: um.status, isChecking: um.isChecking, isUpgrading: um.isUpgrading,
                                         upgradeError: um.upgradeError, currentVersion: um.currentVersion),
        ]
        lastSnapshot = snapshot
        var permissionItems = permissions
        if snapshot.screenRecording == false, screenRequestClicked || Self.screenRecordingListedInTCC() {
            permissionItems[1].offerRelaunch = true
        }
        var focusItem = ReadinessCopy.focus(layers["tool"] as? [String: Any], fallback: fallback("focus_status"))
        if focusItem.actions.isEmpty, focusItem.tone != .pass, Self.agentControlStopped() {
            focusItem.summary = L10n.t("readiness.focus.emergency_stop")
            focusItem.actions = [.resumeDispatch]
        }
        var registrationItem = ReadinessCopy.registration(layers["registration"] as? [String: Any], fallback: fallback("registration"))
        if let note = registrationNote { registrationItem.summary = note }
        let connections = [
            ReadinessCopy.mcp(layers["mcp"] as? [String: Any], fallback: fallback("mcp")),
            focusItem,
            registrationItem,
        ]

        let all = permissionItems + runtime + connections
        summary.stringValue = all.map { item in
            let mark = item.tone == .pass ? "✓" : item.tone == .fail ? "✗" : "!"
            return "\(mark) \(item.title): \(item.summary)"
        }.joined(separator: "\n")
        summary.setAccessibilityLabel(summary.stringValue)

        for view in cardsStack.arrangedSubviews {
            cardsStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        let cards: [(String, String, [ReadinessItem], Set<String>)] = [
            (L10n.t("readiness.section.permissions"), "lock.shield", permissionItems, []),
            (L10n.t("readiness.section.runtime"), "gearshape", runtime, ["binary"]),
            (L10n.t("readiness.section.mcp"), "point.3.connected.trianglepath.dotted", connections, ["mcp", "registration"]),
        ]
        for (title, symbol, items, disclosures) in cards {
            let card = makeCard(title: title, symbol: symbol, items: items, disclosures: disclosures)
            cardsStack.addArrangedSubview(card)
            card.widthAnchor.constraint(equalTo: cardsStack.widthAnchor).isActive = true
        }

        let pending = permissions.filter { $0.granted != true }.count
        let fails = all.filter { $0.tone == .fail }.count - pending
        let warns = all.filter { $0.tone == .warn }.count
        if pending > 0 {
            overallPill.update(L10n.f("readiness.overall.pending", pending), color: .systemOrange)
        } else if fails > 0 {
            overallPill.update(L10n.f("readiness.overall.failed", fails), color: .systemRed)
        } else if warns > 0 {
            overallPill.update(L10n.f("readiness.overall.warnings", warns), color: .systemOrange)
        } else {
            overallPill.update(L10n.t("readiness.overall.ready"), color: .systemGreen)
        }

        fitWindowToContent()
    }

    private func makeCard(title: String, symbol: String, items: [ReadinessItem], disclosures: Set<String>) -> NSView {
        let card = ReadinessCardView()
        card.translatesAutoresizingMaskIntoConstraints = false
        card.userInterfaceLayoutDirection = L10n.layoutDirection
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.userInterfaceLayoutDirection = L10n.layoutDirection

        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .semibold))
        icon.contentTintColor = .secondaryLabelColor
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 11.5, weight: .semibold)
        label.textColor = .secondaryLabelColor
        let headLine = NSStackView(views: [icon, label])
        headLine.orientation = .horizontal
        headLine.alignment = .centerY
        headLine.spacing = 5
        headLine.userInterfaceLayoutDirection = L10n.layoutDirection
        headLine.edgeInsets = NSEdgeInsets(top: 9, left: 14, bottom: 7, right: 14)
        stack.addArrangedSubview(headLine)

        for (index, item) in items.enumerated() {
            let separator = NSBox()
            separator.boxType = .separator
            separator.translatesAutoresizingMaskIntoConstraints = false
            let holder = NSView()
            holder.translatesAutoresizingMaskIntoConstraints = false
            holder.userInterfaceLayoutDirection = L10n.layoutDirection
            holder.addSubview(separator)
            stack.addArrangedSubview(holder)
            NSLayoutConstraint.activate([
                holder.widthAnchor.constraint(equalTo: stack.widthAnchor),
                separator.leadingAnchor.constraint(equalTo: holder.leadingAnchor, constant: index == 0 ? 0 : 44),
                separator.trailingAnchor.constraint(equalTo: holder.trailingAnchor),
                separator.topAnchor.constraint(equalTo: holder.topAnchor),
                separator.bottomAnchor.constraint(equalTo: holder.bottomAnchor),
            ])
            let row = ReadinessRowView(item: item, showsDisclosure: disclosures.contains(item.id))
            row.setExpanded(expandedIDs.contains(item.id))
            row.onToggle = { [weak self, weak row] in
                guard let self, let row else { return }
                if row.isExpanded { self.expandedIDs.insert(item.id) } else { self.expandedIDs.remove(item.id) }
                self.fitWindowToContent()
            }
            row.onRequest = { [weak self] kind in
                switch kind {
                case .accessibility: self?.requestAX()
                case .screenRecording: self?.requestScreen()
                }
            }
            row.onReveal = { [weak self] in self?.revealAppInFinder() }
            row.onRelaunch = { [weak self] in self?.relaunchSelf() }
            row.onAction = { [weak self] action in self?.perform(action) }
            stack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }

        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            stack.topAnchor.constraint(equalTo: card.topAnchor),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor),
        ])
        return card
    }

    private func fitWindowToContent() {
        guard let window, let content = window.contentView else { return }
        content.layoutSubtreeIfNeeded()
        let height = ceil(root.fittingSize.height) + 6 + 16
        let current = window.frame
        var frame = window.frameRect(forContentRect: NSRect(x: 0, y: 0, width: Self.contentWidth, height: height))
        frame.origin = NSPoint(x: current.origin.x, y: current.maxY - frame.height)
        if !placed {
            window.setFrame(frame, display: false)
            window.center()
            placed = true
        } else {
            window.setFrame(frame, display: true, animate: false)
        }
    }

    private static func agentControlStopped() -> Bool {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: NSHomeDirectory() + "/.xyzlcu/agent-control.json")),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return false }
        return (object["mode"] as? String) == "stopped"
    }

    private static func screenRecordingListedInTCC() -> Bool {
        let db = NSHomeDirectory() + "/Library/Application Support/com.apple.TCC/TCC.db"
        guard FileManager.default.isReadableFile(atPath: db), let bundleID = Bundle.main.bundleIdentifier else { return false }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/sqlite3")
        let safeID = bundleID.replacingOccurrences(of: "'", with: "")
        task.arguments = ["-readonly", db, "SELECT auth_value FROM access WHERE service='kTCCServiceScreenCapture' AND client='" + safeID + "' LIMIT 1;"]
        let out = Pipe()
        task.standardOutput = out
        task.standardError = Pipe()
        do { try task.run(); task.waitUntilExit() } catch { return false }
        let text = String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: Checks

    private nonisolated static func signingKind(bundlePath: String) -> (kind: String, stable: Bool) {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        task.arguments = ["-dvv", bundlePath]
        let err = Pipe()
        task.standardError = err
        task.standardOutput = Pipe()
        do { try task.run(); task.waitUntilExit() } catch { return ("unavailable", false) }
        let text = String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        if text.contains("Signature=adhoc") { return ("ad-hoc", false) }
        if text.contains("Authority=Developer ID Application:") { return ("developer-id", true) }
        if text.contains("XYZLCU Local Signing") { return ("local-stable", true) }
        if text.contains("Authority=") { return ("signed", true) }
        return ("unknown", false)
    }

    private nonisolated static func runDoctor(corePath: String?) -> [String: Any]? {
        guard let corePath, FileManager.default.isExecutableFile(atPath: corePath) else { return nil }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: corePath)
        task.arguments = ["doctor", "--mcp"]
        var env = ProcessInfo.processInfo.environment
        env["XYZLCU_DAEMON"] = "0"
        task.environment = env
        let out = Pipe()
        task.standardOutput = out
        task.standardError = Pipe()
        do { try task.run(); task.waitUntilExit() } catch { return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }
}
