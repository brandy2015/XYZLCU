import AppKit

/// A separate, non-key surface for one explicitly minimized task. The
/// render input deliberately excludes the prompt, result and target.
@MainActor
final class QuickProgressPanel: NSPanel {
    lazy var docking = QuickWindowDock(self)

    override func sendEvent(_ event: NSEvent) {
        docking.observe(event)
        super.sendEvent(event)
    }

    override func orderOut(_ sender: Any?) {
        docking.cancel()
        super.orderOut(sender)
    }

    let strip = QuickProgressView(frame: NSRect(x: 0, y: 0, width: 376, height: 64))
    var onExpand: (() -> Void)?
    var onPause: ((UUID) -> Void)?
    private var pauseID: UUID?
    var onGuidance: ((UUID) -> Void)?
    private var guidanceID: UUID?
    var onStop: (() -> Void)?
    var onHide: (() -> Void)?
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init() {
        super.init(contentRect: strip.bounds, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        title = L10n.t("codex.compact")
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovableByWindowBackground = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        level = .floating
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        sharingType = .none
        contentView = strip
        strip.installDocking(docking)
        for (button, action) in [(strip.expand, #selector(expandTask)), (strip.stop, #selector(stopTask)),
                                 (strip.hide, #selector(hideProgress))] {
            button.target = self
            button.action = action
        }
    }

    /// Keep the original screen and top edge, including negative display
    /// coordinates. A missing or very narrow screen leaves the palette open.
    static func placement(near parent: NSRect, on visible: NSRect) -> NSRect? {
        guard [parent.midX, parent.maxY, visible.minX, visible.maxX, visible.minY, visible.maxY,
               visible.width, visible.height].allSatisfy(\.isFinite),
              visible.width >= 340, visible.height >= 80 else { return nil }
        let width = min(376, visible.width - 16)
        // Keep an explicitly docked corner when the full panel becomes a
        // narrower strip. Free positions retain their previous midpoint.
        for corner: QuickWindowDock.Position in [.left, .right] {
            if parent.width > width, visible.width - parent.width > 34,
               let pinned = QuickWindowDock.frame(corner, size: parent.size, on: visible),
               abs(parent.minX - pinned.minX) < 1, abs(parent.maxY - pinned.maxY) < 1 {
                return QuickWindowDock.frame(corner, size: .init(width: width, height: 64), on: visible)
            }
        }
        let x = min(max(visible.minX + 8, parent.midX - width / 2), visible.maxX - 8 - width)
        let top = min(max(visible.minY + 72, parent.maxY), visible.maxY - 8)
        return NSRect(x: x, y: top - 64, width: width, height: 64)
    }

    /// Never open a new strip on a tiny screen. For an already running
    /// strip, keep the top edge and right-hand controls within reach.
    static func recoveryFrame(_ frame: NSRect, on visible: NSRect) -> NSRect? {
        guard !frame.isEmpty, frame.width.isFinite, frame.height.isFinite else { return nil }
        if let normal = placement(near: frame, on: visible) { return normal }
        let compact = NSRect(x: frame.maxX - 324, y: frame.maxY - 64, width: 324, height: 64)
        guard var result = QuickPanel.reachableFrame(compact, on: visible) else { return nil }
        if result.width > visible.width { result.origin.x = visible.maxX - result.width }
        return result
    }

    /// A press tracked across a step boundary belongs to its original
    /// offer. Replace the button only when that offer changes.
    func updatePauseOffer(_ id: UUID?) {
        guard pauseID != id else { return }
        if id != nil { updateGuidanceOffer(nil) }
        pauseID = id
        strip.setPauseButton(available: id != nil, target: self, action: #selector(pauseTask(_:)))
    }

    @objc private func pauseTask(_ sender: NSButton) {
        guard isVisible, sender === strip.pause, sender.isEnabled,
              !sender.isHiddenOrHasHiddenAncestor, strip.stop.isEnabled,
              !strip.stop.isHidden, let pauseID else { return }
        onPause?(pauseID)
    }

    /// Only a fully parked writing job can offer this one-shot expansion.
    /// The button and its target must never be reused across offers.
    func updateGuidanceOffer(_ id: UUID?) {
        let fresh = pauseID == nil ? id : nil
        guard guidanceID != fresh else { return }
        guidanceID = fresh
        strip.setGuidanceButton(available: fresh != nil, target: self, action: #selector(enterGuidance(_:)))
    }

    @objc private func enterGuidance(_ sender: NSButton) {
        guard isVisible, sender === strip.guidance, sender.superview === strip, sender.window === self,
              sender.target === self, sender.action == #selector(enterGuidance(_:)),
              sender.isEnabled, !sender.isHiddenOrHasHiddenAncestor, strip.stop.isEnabled,
              !strip.stop.isHidden, pauseID == nil, let guidanceID else { return }
        if let event = NSApp.currentEvent {
            switch event.type {
            case .leftMouseDown, .leftMouseUp: guard event.clickCount == 1 else { return }
            case .keyDown: guard !event.isARepeat else { return }
            default: break
            }
        }
        onGuidance?(guidanceID)
    }

    func dismissProgress() {
        docking.cancel()
        onGuidance = nil
        updateGuidanceOffer(nil)
        onPause = nil
        updatePauseOffer(nil)
        onExpand = nil
        onStop = nil
        onHide = nil
        strip.stop.isEnabled = false
        orderOut(nil)
    }

    @objc private func expandTask() { if isVisible { onExpand?() } }
    @objc private func hideProgress() { if isVisible { onHide?() } }
    @objc private func stopTask() {
        guard isVisible, strip.stop.isEnabled, !strip.stop.isHidden else { return }
        onStop?()
    }
}

@MainActor
private final class QuickProgressButton: NSButton {
    override var acceptsFirstResponder: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
private final class QuickProgressHandle: NSImageView {
    override var mouseDownCanMoveWindow: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .openHand)
    }
}

@MainActor
final class QuickProgressView: NSVisualEffectView {
    let expand: NSButton = QuickProgressButton()
    let stop: NSButton = QuickProgressButton()
    private(set) var pause: NSButton?
    private(set) var guidance: NSButton?
    let hide: NSButton = QuickProgressButton()
    let stage = NSTextField(labelWithString: "")
    let detail = NSTextField(labelWithString: "")
    let markers = QuickStepMarkers(frame: .zero)
    private let icon = QuickProgressHandle()

    func installDocking(_ docking: QuickWindowDock) {
        docking.attach(icon)
    }
    private let rtl = L10n.resolvedLanguage.isRTL
    private var longDetail = ""
    private var shortDetail = ""
    private var displayedSymbol = ""
    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        material = .popover
        blendingMode = .behindWindow
        state = .active
        wantsLayer = true
        layer?.cornerRadius = 19
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.borderWidth = 1
        userInterfaceLayoutDirection = L10n.layoutDirection
        markers.isHidden = true
        markers.setAccessibilityElement(false)
        for v in [icon, stage, detail, markers, expand, stop, hide] as [NSView] {
            v.userInterfaceLayoutDirection = L10n.layoutDirection
            addSubview(v)
        }
        for field in [stage, detail] {
            field.usesSingleLineMode = true
            field.lineBreakMode = .byTruncatingTail
            field.alignment = rtl ? .right : .left
            field.setAccessibilityElement(false)
        }
        stage.font = .systemFont(ofSize: 13, weight: .semibold)
        detail.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        detail.textColor = .secondaryLabelColor
        icon.setAccessibilityElement(false)
        icon.toolTip = L10n.t("codex.moveCompact")
        icon.imageScaling = .scaleProportionallyDown
        for (button, key, id) in [(expand, "codex.expand", "expand"), (stop, "codex.stopMenu", "stop"),
                                  (hide, "codex.hideCompact", "hide")] {
            button.isBordered = false
            button.title = ""
            button.toolTip = L10n.t(key)
            button.setAccessibilityLabel(button.toolTip)
            button.setAccessibilityIdentifier("quick.compact." + id)
        }
        expand.isTransparent = true
        hide.imagePosition = .imageOnly
        hide.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 13, weight: .medium))
        hide.contentTintColor = .secondaryLabelColor
        stop.image = NSImage(systemSymbolName: "stop.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 10, weight: .bold))
        stop.imagePosition = .imageLeading
        stop.imageHugsTitle = true
        stop.attributedTitle = NSAttributedString(string: L10n.t("quick.stop"), attributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: NSColor.white
        ])
        stop.contentTintColor = .white
        stop.wantsLayer = true
        stop.layer?.cornerRadius = 15
        stop.layer?.backgroundColor = NSColor(srgbRed: 0.78, green: 0.15, blue: 0.20, alpha: 1).cgColor
        stop.isHidden = true
        stop.isEnabled = false
        updateBorder()
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateBorder()
    }

    fileprivate func setPauseButton(available: Bool, target: AnyObject, action: Selector) {
        if let previous = pause {
            previous.isEnabled = false
            previous.target = nil
            previous.action = nil
            previous.removeFromSuperview()
            pause = nil
        }
        needsLayout = true
        guard available else { return }
        pause = writingButton(symbol: "pause.circle.fill", help: "codex.pauseNext", identifier: "pause",
                              target: target, action: action)
    }

    fileprivate func setGuidanceButton(available: Bool, target: AnyObject, action: Selector) {
        if let previous = guidance {
            previous.isEnabled = false
            previous.target = nil
            previous.action = nil
            previous.removeFromSuperview()
            guidance = nil
        }
        needsLayout = true
        guard available else { return }
        guidance = writingButton(symbol: "waveform.circle.fill", help: "codex.guidanceVoice",
                                 identifier: "guidance", target: target, action: action)
    }

    private func writingButton(symbol: String, help: String, identifier: String,
                               target: AnyObject, action: Selector) -> NSButton {
        let button = QuickProgressButton()
        button.userInterfaceLayoutDirection = L10n.layoutDirection
        button.title = ""
        button.isBordered = false
        button.imagePosition = .imageOnly
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 24, weight: .medium))
        button.contentTintColor = .controlAccentColor
        button.toolTip = L10n.t(help)
        button.setAccessibilityLabel(button.toolTip)
        button.setAccessibilityIdentifier("quick.compact." + identifier)
        button.target = target
        button.action = action
        addSubview(button)
        return button
    }

    private func updateBorder() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.borderColor = NSColor.separatorColor.cgColor
        }
    }

    func display(_ activity: QuickTaskActivity, elapsed: Int = 0, practice: (Int, Int)? = nil,
                 itemized: Bool = false) {
        let symbol: String
        let tint: NSColor
        switch activity {
        case .done, .draftReady, .sourceReady: (symbol, tint) = ("checkmark.circle.fill", .systemGreen)
        case .sent: (symbol, tint) = ("arrow.up.right.circle.fill", .systemTeal)
        case .partial(_, _, true), .stopped: (symbol, tint) = ("stop.circle.fill", .systemOrange)
        case .attention, .expired, .uncertain, .partial(_, _, false): (symbol, tint) = ("exclamationmark.triangle.fill", .systemOrange)
        case .approval: (symbol, tint) = ("hand.raised.fill", .systemOrange)
        case .previewing: (symbol, tint) = ("eye.fill", .controlAccentColor)
        case .pausing, .paused: (symbol, tint) = ("pause.circle.fill", .systemOrange)
        case .running:
            (symbol, tint) = (itemized ? "square.and.pencil" : "play.circle.fill", .controlAccentColor)
        default: (symbol, tint) = ("sparkles", .controlAccentColor)
        }
        markers.show(activity.stepProgress(practice: practice), color: tint)
        let main: String
        let progress: String
        let seconds = min(86_399, max(0, elapsed))
        let clock = String(format: "%d:%02d", seconds / 60, seconds % 60)
        switch activity {
        case .planning(_, let draft):
            main = L10n.t("codex.compactPlanning")
            progress = draft ? activity.badge + " · " + clock : clock
        case .writing:
            main = L10n.t("codex.compactWriting")
            progress = activity.badge + " · " + clock
        case .processingText, .revising:
            main = L10n.t("codex.compactEditing")
            progress = clock
        case .checking:
            main = L10n.t("codex.compactChecking")
            progress = clock
        case .approval:
            main = L10n.t("codex.compactReview")
            progress = activity.badge
        case .previewing:
            main = L10n.t("codex.compactPreview")
            progress = activity.badge + " · " + clock
        case .running:
            main = L10n.t(itemized ? "codex.compactWriting" : "codex.compactRunning")
            progress = activity.badge + " · " + clock
        case .pausing(let index, let total):
            main = L10n.t("codex.compactPausing")
            progress = total > 0 ? "\(index)/\(total) · " + clock : clock
        case .paused(let completed, let total):
            main = L10n.t("codex.compactPaused")
            progress = "\(completed)/\(total)"
        case .partial(let count, let total, _):
            main = L10n.t("codex.compactPartial")
            progress = "\(count)/\(total)"
        case .sent(let count):
            main = L10n.f("codex.compactSent", count)
            progress = L10n.t("codex.compactReviewTarget")
        case .stopped(let count):
            main = L10n.t("codex.compactStopped")
            if count > 0 { progress = L10n.t("codex.compactReviewTarget") }
            else if let (done, total) = practice, total > 0, (0...total).contains(done) {
                progress = "\(done)/\(total)"
            } else { progress = "" }
        case .uncertain:
            main = L10n.t("codex.compactUncertain")
            progress = L10n.t("codex.compactReviewTarget")
        case .expired:
            main = L10n.t("codex.compactExpired")
            progress = ""
        case .attention:
            main = L10n.t("codex.compactAttention")
            progress = ""
        case .draftReady:
            main = L10n.t("codex.compactReady")
            progress = ""
        case .reading, .recognizing, .sourceReady, .done:
            main = activity.title
            progress = activity.active ? clock : ""
        }
        let subline = (progress.isEmpty ? "" : progress + "   ·   ") + L10n.t("codex.expand")
        if stage.stringValue != main { stage.stringValue = main }
        longDetail = subline
        shortDetail = progress.isEmpty ? subline : progress + (rtl ? "   ↖︎" : "   ↗︎")
        if displayedSymbol != symbol {
            displayedSymbol = symbol
            icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 22, weight: .medium))
            icon.contentTintColor = tint
        }
        expand.setAccessibilityValue(activity.title + " " + progress)
        expand.toolTip = activity.title + "\n" + subline
        stop.isHidden = !activity.active
        stop.isEnabled = activity.active
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let width = bounds.width
        func put(_ v: NSView, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
            v.frame = NSRect(x: rtl ? width - x - w : x, y: y, width: max(0, w), height: h).integral
        }
        let stopWidth = min(120, max(76, ceil(stop.fittingSize.width) + 18))
        let writingAction = pause ?? guidance
        let tight = writingAction != nil && width < 352
        let start: CGFloat = tight ? 42 : 52
        let end = width - 42 - (stop.isHidden ? 0 : stopWidth + 10) - (writingAction == nil ? 0 : 38) + (tight ? 2 : 0)
        if let writingAction { put(writingAction, width - 42 - stopWidth - 38, 16, 32, 32) }
        put(hide, width - 38, 14, 30, 36)
        put(stop, width - 42 - stopWidth, 16, stopWidth, 32)
        put(icon, tight ? 8 : 15, 18, 28, 28)
        let showSteps = !markers.isHidden
        put(stage, start, showSteps ? 7 : 12, end - start, 20)
        put(markers, start + 2, 29, end - start - 6, 6)
        let detailWidth = end - start
        let font = detail.font ?? NSFont.systemFont(ofSize: 11)
        let full = (longDetail as NSString).size(withAttributes: [.font: font]).width
        let label = ceil(full) + 6 <= detailWidth ? longDetail : shortDetail
        if detail.stringValue != label { detail.stringValue = label }
        put(detail, start, showSteps ? 37 : 34, detailWidth, 17)
        let target = start - (tight ? 4 : 6)
        put(expand, target, 6, end - target, 52)
    }
}

extension QuickTaskActivity {
    /// These are plan positions. They never establish an application's
    /// business result, mark a time fraction or resolve an uncertain action.
    func stepProgress(practice: (Int, Int)? = nil) -> QuickActionPolicy.StepProgress? {
        switch self {
        case .planning(_, true):
            return .init(current: 1, total: 2)
        case .writing:
            return .init(current: 2, total: 2)
        case .running(let index, let total), .previewing(let index, let total), .pausing(let index, let total):
            return .init(current: index, total: total)
        case .paused(let count, let total), .partial(let count, let total, _):
            guard count < total else { return nil }
            return .init(retained: count, total: total)
        case .done(let count):
            return .init(retained: count, total: count)
        case .stopped(0):
            guard let (count, total) = practice else { return nil }
            return .init(retained: count, total: total)
        case .reading, .recognizing, .sourceReady, .planning(_, false), .processingText, .revising,
             .checking, .approval, .draftReady, .sent, .stopped, .uncertain, .attention, .expired:
            return nil
        }
    }
}

/// Redundant visual cues for the step numbers already exposed by Expand.
/// The track is never an accessibility or mouse target. Past positions are
/// solid, the current position outlined, and pending positions thinner.
@MainActor
final class QuickStepMarkers: NSView {
    private(set) var progress: QuickActionPolicy.StepProgress?
    private var tint = NSColor.controlAccentColor

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(_ value: QuickActionPolicy.StepProgress?, color: NSColor) {
        guard progress != value || !tint.isEqual(color) else { return }
        progress = value
        tint = color
        isHidden = value == nil
        needsDisplay = true
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    func frameForStep(at index: Int) -> NSRect? {
        guard let progress, (0..<progress.total).contains(index),
              bounds.width.isFinite, bounds.height.isFinite, bounds.height >= 6 else { return nil }
        let gap: CGFloat = 4
        let width = (bounds.width - CGFloat(progress.total - 1) * gap) / CGFloat(progress.total)
        guard width >= 6 else { return nil }
        let i = userInterfaceLayoutDirection == .rightToLeft ? progress.total - 1 - index : index
        let x = bounds.minX + CGFloat(i) * (width + gap)
        return NSRect(x: x.rounded(), y: bounds.midY - 3, width: (x + width).rounded() - x.rounded(), height: 6)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let progress else { return }
        let contrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        let primary = contrast ? NSColor.labelColor : tint
        for (index, marker) in progress.markers.enumerated() {
            guard let frame = frameForStep(at: index), dirtyRect.intersects(frame) else { continue }
            switch marker {
            case .past:
                primary.setFill()
                NSBezierPath(roundedRect: frame, xRadius: 3, yRadius: 3).fill()
            case .current:
                let border: CGFloat = contrast ? 2 : 1.5
                let rect = frame.insetBy(dx: border / 2, dy: border / 2)
                let outline = NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2)
                primary.setStroke()
                outline.lineWidth = border
                outline.stroke()
            case .remaining:
                (contrast ? NSColor.secondaryLabelColor : NSColor.tertiaryLabelColor).setFill()
                NSBezierPath(roundedRect: frame.insetBy(dx: 0, dy: 2), xRadius: 1, yRadius: 1).fill()
            }
        }
    }
}
