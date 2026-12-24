import AppKit
import Darwin
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// Display-only cute miniature keyboard overlay for agent-driven key / type.
/// Supports both the untargeted default keyboard and per-app independent keyboard
/// clones (each with its own deterministic accent color and App Name Badge matching
/// its per-app mouse clone).
/// The panel never becomes key, never receives clicks and never creates events.
private final class KeyboardMarkPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

private enum KeyboardMarkColors {
    static let chassis = NSColor(srgbRed: 20.0 / 255.0, green: 24.0 / 255.0, blue: 38.0 / 255.0, alpha: 0.90)
    static let rim = NSColor(srgbRed: 0.55, green: 0.93, blue: 1.0, alpha: 0.55)
    static let cyan = NSColor(srgbRed: 56.0 / 255.0, green: 232.0 / 255.0, blue: 255.0 / 255.0, alpha: 1)
    static let coral = NSColor(srgbRed: 255.0 / 255.0, green: 138.0 / 255.0, blue: 165.0 / 255.0, alpha: 1)
    static let amber = NSColor(srgbRed: 255.0 / 255.0, green: 168.0 / 255.0, blue: 76.0 / 255.0, alpha: 1)
    static let keyTop = NSColor(srgbRed: 0.27, green: 0.30, blue: 0.41, alpha: 1)
    static let keyBottom = NSColor(srgbRed: 0.21, green: 0.23, blue: 0.33, alpha: 1)
    static let keyLip = NSColor(srgbRed: 0.11, green: 0.12, blue: 0.19, alpha: 1)
    static let legend = NSColor(srgbRed: 0.90, green: 0.93, blue: 0.98, alpha: 0.95)
    static let legendDim = NSColor(srgbRed: 0.80, green: 0.84, blue: 0.95, alpha: 0.80)

    static func color(_ rgb: CursorHighlightPolicy.RGBColor, alpha: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat(rgb.r), green: CGFloat(rgb.g), blue: CGFloat(rgb.b), alpha: alpha)
    }
}

private final class KeyboardMarkView: NSView {
    var steps: [[String]] = []
    var kind: KeyboardHighlightPolicy.Kind = .key
    var label = ""
    var cloneKey: String = KeyboardHighlightPolicy.defaultCloneKey
    var appLabel: String? = nil
    var elapsed: Double = 0
    var ledPulse: Double = 0

    private var isAppClone: Bool { cloneKey != KeyboardHighlightPolicy.defaultCloneKey }

    private var accentMain: NSColor {
        guard isAppClone else { return KeyboardMarkColors.cyan }
        return KeyboardMarkColors.color(KeyboardHighlightPolicy.clonePalette(for: cloneKey).main)
    }

    private var accentBright: NSColor {
        guard isAppClone else { return KeyboardMarkColors.rim }
        return KeyboardMarkColors.color(KeyboardHighlightPolicy.clonePalette(for: cloneKey).accent)
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        setAccessibilityElement(false)
    }
    required init?(coder: NSCoder) { nil }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Press amount per keycap id, and whether an unmapped (empty) step is pulsing.
    private func pressMap() -> (map: [String: Double], pulse: Double) {
        var map: [String: Double] = [:]
        var pulse = 0.0
        for (i, step) in steps.enumerated() {
            let a = KeyboardHighlightPolicy.pressAmount(kind: kind, index: i, stepCount: steps.count, elapsed: elapsed)
            if a <= 0 { continue }
            if step.isEmpty { pulse = max(pulse, a) }
            for id in step { map[id] = max(map[id] ?? 0, a) }
        }
        return (map, pulse)
    }

    private func rounded(_ r: NSRect, _ radius: CGFloat) -> NSBezierPath {
        NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius)
    }

    override func draw(_ dirtyRect: NSRect) {
        let P = KeyboardHighlightPolicy.self
        let c = P.chassisRect
        let chassis = NSRect(x: c.x, y: c.y, width: c.w, height: c.h)
        let (press, pulse) = pressMap()
        let mainAccent = accentMain
        let brightAccent = accentBright

        // Chassis: warm dark translucent glass with soft shadow.
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.50)
        shadow.shadowBlurRadius = 12
        shadow.shadowOffset = NSSize(width: 0, height: -3)
        shadow.set()
        KeyboardMarkColors.chassis.setFill()
        rounded(chassis, CGFloat(P.chassisRadius)).fill()
        NSGraphicsContext.restoreGraphicsState()

        // Subtle top sheen + unmapped pulse.
        NSGraphicsContext.saveGraphicsState()
        rounded(chassis, CGFloat(P.chassisRadius)).addClip()
        if let sheen = NSGradient(colors: [NSColor.white.withAlphaComponent(0.08), NSColor.white.withAlphaComponent(0.0)]) {
            sheen.draw(in: NSRect(x: chassis.minX, y: chassis.midY, width: chassis.width, height: chassis.height / 2), angle: 90)
        }
        if pulse > 0 {
            mainAccent.withAlphaComponent(0.10 * pulse).setFill()
            chassis.fill()
        }
        NSGraphicsContext.restoreGraphicsState()

        // Outer rim (tinted with app clone accent when targeting a specific app).
        let rimColor = isAppClone ? brightAccent.withAlphaComponent(0.75) : KeyboardMarkColors.rim
        rimColor.setStroke()
        let rim = rounded(chassis.insetBy(dx: 0.65, dy: 0.65), CGFloat(P.chassisRadius) - 0.65)
        rim.lineWidth = isAppClone ? 1.4 : 1.2
        rim.stroke()

        // Tiny status LED in the top-right corner.
        let led = NSRect(x: chassis.maxX - 11, y: chassis.maxY - 6.5, width: 4, height: 4)
        let active = press.values.max() ?? pulse
        let ledColor = active > 0.05 ? mainAccent : mainAccent.withAlphaComponent(0.45)
        NSGraphicsContext.saveGraphicsState()
        let ledGlow = NSShadow()
        ledGlow.shadowColor = mainAccent.withAlphaComponent(0.9)
        ledGlow.shadowBlurRadius = 3 + 4 * CGFloat(max(active, ledPulse * 0.3))
        ledGlow.shadowOffset = .zero
        ledGlow.set()
        ledColor.setFill()
        NSBezierPath(ovalIn: led).fill()
        NSGraphicsContext.restoreGraphicsState()

        for k in P.layout { drawKeycap(k, press: CGFloat(press[k.id] ?? 0), mainAccent: mainAccent) }

        drawHeaderPills(mainAccent: mainAccent, brightAccent: brightAccent)
    }

    private func drawKeycap(_ k: KeyboardHighlightPolicy.Keycap, press: CGFloat, mainAccent: NSColor) {
        let P = KeyboardHighlightPolicy.self
        let r = P.keycapRect(k)
        let lip = CGFloat(P.keyLip)
        let depth = CGFloat(P.pressDepth) * press
        // Base (3D lip) stays put; the cap face moves down when pressed.
        let base = NSRect(x: r.x, y: r.y, width: r.w, height: r.h)
        let face = NSRect(x: r.x, y: r.y + lip - depth, width: r.w, height: r.h - lip)
        let radius = CGFloat(P.keyCornerRadius)

        let warm: NSColor = k.role == .action ? KeyboardMarkColors.amber : KeyboardMarkColors.coral
        let pressColor: NSColor = k.role == .regular ? mainAccent : warm

        // Lip.
        KeyboardMarkColors.keyLip.setFill()
        rounded(base, radius).fill()

        // Halo glow around a pressed keycap.
        if press > 0.01 {
            NSGraphicsContext.saveGraphicsState()
            let glow = NSShadow()
            glow.shadowColor = pressColor.withAlphaComponent(0.95 * press)
            glow.shadowBlurRadius = 7 * press + 1
            glow.shadowOffset = .zero
            glow.set()
            pressColor.withAlphaComponent(0.9 * press).setFill()
            rounded(face, radius).fill()
            NSGraphicsContext.restoreGraphicsState()
        }

        // Cap face gradient.
        if let g = NSGradient(starting: KeyboardMarkColors.keyBottom, ending: KeyboardMarkColors.keyTop) {
            g.draw(in: rounded(face, radius), angle: 90)
        }
        // Top edge highlight for the plump look.
        NSColor.white.withAlphaComponent(0.14).setStroke()
        let topEdge = NSBezierPath()
        topEdge.move(to: NSPoint(x: face.minX + radius, y: face.maxY - 0.7))
        topEdge.line(to: NSPoint(x: face.maxX - radius, y: face.maxY - 0.7))
        topEdge.lineWidth = 0.8
        topEdge.stroke()

        // Pressed fill.
        if press > 0.01 {
            pressColor.withAlphaComponent(0.92 * press).setFill()
            rounded(face, radius).fill()
            NSColor.white.withAlphaComponent(0.25 * press).setFill()
            rounded(face.insetBy(dx: 1.2, dy: 1.2), radius - 1).fill()
            pressColor.withAlphaComponent(0.75 * press).setFill()
            rounded(face.insetBy(dx: 1.2, dy: 1.2), radius - 1).fill()
        }

        // Legend.
        let legendColor: NSColor = press > 0.5
            ? NSColor(srgbRed: 0.05, green: 0.07, blue: 0.13, alpha: 0.95)
            : (k.role == .regular ? KeyboardMarkColors.legend : KeyboardMarkColors.legendDim)
        if k.id == "space" {
            // Cute little space bar groove instead of a glyph.
            let groove = NSRect(x: face.midX - 14, y: face.midY - 1, width: 28, height: 2)
            legendColor.withAlphaComponent(legendColor.alphaComponent * 0.55).setFill()
            rounded(groove, 1).fill()
            return
        }
        let isWord = k.legend.count > 1 && k.legend.allSatisfy { $0.isLetter && $0.isASCII }
        let size: CGFloat = isWord ? 6.5 : (k.legend.count == 1 && k.legend.first!.isASCII && (k.legend.first!.isLetter || k.legend.first!.isNumber) ? 8.5 : 9.5)
        let font = NSFont.systemFont(ofSize: size, weight: .semibold)
        let text = NSAttributedString(string: k.legend, attributes: [.font: font, .foregroundColor: legendColor])
        let ts = text.size()
        text.draw(at: NSPoint(x: face.midX - ts.width / 2, y: face.midY - ts.height / 2 + 0.3))
    }

    /// Draws the App Name Badge pill (for app clones) and the typed-text/combo pill
    /// side-by-side above the chassis without overlapping.
    private func drawHeaderPills(mainAccent: NSColor, brightAccent: NSColor) {
        let P = KeyboardHighlightPolicy.self
        let C = CursorHighlightPolicy.self

        var badgeAttr: NSAttributedString? = nil
        var badgeDesiredW: Double? = nil
        if isAppClone, let rawApp = appLabel, !rawApp.isEmpty {
            let font = NSFont.systemFont(ofSize: CGFloat(C.appBadgeFontSize), weight: .semibold)
            let attr = NSAttributedString(string: rawApp, attributes: [
                .font: font,
                .foregroundColor: NSColor.white.withAlphaComponent(0.97),
                .kern: 0.15
            ])
            badgeAttr = attr
            badgeDesiredW = C.appBadgeLeadingPadding + C.appBadgeDotDiameter + C.appBadgeDotTextGap
                + Double(ceil(attr.size().width)) + C.appBadgeTrailingPadding
        }

        var labelAttr: NSAttributedString? = nil
        var labelDesiredW: Double? = nil
        if !label.isEmpty {
            let font = NSFont.systemFont(ofSize: CGFloat(P.pillFontSize), weight: .semibold)
            let attr = NSAttributedString(string: label, attributes: [
                .font: font,
                .foregroundColor: NSColor.white.withAlphaComponent(0.97),
                .kern: 0.2
            ])
            labelAttr = attr
            labelDesiredW = Double(ceil(attr.size().width)) + P.pillHorizontalPadding * 2
        }

        let frames = P.headerPillFrames(appBadgeDesiredWidth: badgeDesiredW, labelDesiredWidth: labelDesiredW)

        if let bf = frames.appBadge, let attr = badgeAttr {
            let rect = NSRect(x: bf.x, y: bf.y, width: bf.w, height: bf.h)
            let pill = rounded(rect, rect.height / 2)

            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.45)
            shadow.shadowBlurRadius = 7
            shadow.shadowOffset = NSSize(width: 0, height: -1.5)
            shadow.set()
            NSColor(srgbRed: 15.0 / 255.0, green: 23.0 / 255.0, blue: 42.0 / 255.0, alpha: 0.94).setFill()
            pill.fill()
            NSGraphicsContext.restoreGraphicsState()

            brightAccent.withAlphaComponent(0.78).setStroke()
            let edge = rounded(rect.insetBy(dx: 0.5, dy: 0.5), rect.height / 2 - 0.5)
            edge.lineWidth = 1.05
            edge.stroke()

            let lead = CGFloat(C.appBadgeLeadingPadding)
            let dotD = CGFloat(C.appBadgeDotDiameter)
            let gap = CGFloat(C.appBadgeDotTextGap)
            let dotRect = NSRect(x: rect.minX + lead, y: rect.midY - dotD / 2, width: dotD, height: dotD)
            NSGraphicsContext.saveGraphicsState()
            let dotGlow = NSShadow()
            dotGlow.shadowColor = mainAccent.withAlphaComponent(0.95)
            dotGlow.shadowBlurRadius = 3.5
            dotGlow.shadowOffset = .zero
            dotGlow.set()
            mainAccent.setFill()
            NSBezierPath(ovalIn: dotRect).fill()
            NSGraphicsContext.restoreGraphicsState()

            let ts = attr.size()
            let textX = rect.minX + lead + dotD + gap
            NSGraphicsContext.saveGraphicsState()
            rounded(rect.insetBy(dx: 4, dy: 0), rect.height / 2).addClip()
            attr.draw(at: NSPoint(x: textX, y: rect.midY - ts.height / 2))
            NSGraphicsContext.restoreGraphicsState()
        }

        if let lf = frames.label, let attr = labelAttr {
            let rect = NSRect(x: lf.x, y: lf.y, width: lf.w, height: lf.h)
            let pill = rounded(rect, rect.height / 2)

            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.45)
            shadow.shadowBlurRadius = 7
            shadow.shadowOffset = NSSize(width: 0, height: -1.5)
            shadow.set()
            NSColor(srgbRed: 15.0 / 255.0, green: 23.0 / 255.0, blue: 42.0 / 255.0, alpha: 0.92).setFill()
            pill.fill()
            NSGraphicsContext.restoreGraphicsState()

            let strokeColor = isAppClone ? brightAccent.withAlphaComponent(0.55) : KeyboardMarkColors.rim
            strokeColor.setStroke()
            let edge = rounded(rect.insetBy(dx: 0.5, dy: 0.5), rect.height / 2 - 0.5)
            edge.lineWidth = 1
            edge.stroke()

            let ts = attr.size()
            NSGraphicsContext.saveGraphicsState()
            rounded(rect.insetBy(dx: 4, dy: 0), rect.height / 2).addClip()
            attr.draw(at: NSPoint(x: rect.midX - ts.width / 2, y: rect.midY - ts.height / 2))
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}

private func keyboardMarkDirectory() -> String { NSHomeDirectory() + "/.xyzlcu" }
private func keyboardMarkClonesDirectory() -> String { keyboardMarkDirectory() + "/keyboard-clones" }
private func keyboardMarkStatePath() -> String { keyboardMarkDirectory() + "/keyboard-highlight.state" }
private func keyboardMarkCloneStatePath(for cloneKey: String) -> String {
    keyboardMarkClonesDirectory() + "/\(CursorHighlightPolicy.sanitizeCloneKey(cloneKey)).json"
}
private func keyboardMarkLockPath() -> String { keyboardMarkDirectory() + "/keyboard-highlight.lock" }

private func readKeyboardMarkState(at path: String) -> KeyboardHighlightPolicy.State? {
    guard let data = FileManager.default.contents(atPath: path) else { return nil }
    return KeyboardHighlightPolicy.State.decodeJSON(data)
}

/// Scans ~/.xyzlcu/keyboard-clones/*.json plus legacy ~/.xyzlcu/keyboard-highlight.state.
private func scanKeyboardCloneStates() -> [String: (path: String, state: KeyboardHighlightPolicy.State)] {
    var result: [String: (path: String, state: KeyboardHighlightPolicy.State)] = [:]
    let clonesDir = keyboardMarkClonesDirectory()
    if let items = try? FileManager.default.contentsOfDirectory(atPath: clonesDir) {
        for item in items where item.hasSuffix(".json") {
            let path = clonesDir + "/" + item
            if var st = readKeyboardMarkState(at: path) {
                let stem = String(item.dropLast(".json".count))
                let key = st.cloneKey == KeyboardHighlightPolicy.defaultCloneKey && stem != KeyboardHighlightPolicy.defaultCloneKey
                    ? CursorHighlightPolicy.sanitizeCloneKey(stem)
                    : st.cloneKey
                st.cloneKey = key
                result[key] = (path, st)
            }
        }
    }
    let legacyPath = keyboardMarkStatePath()
    if let legacy = readKeyboardMarkState(at: legacyPath) {
        let key = legacy.cloneKey
        if let existing = result[key] {
            if legacy.seq > existing.state.seq { result[key] = (legacyPath, legacy) }
        } else {
            result[key] = (legacyPath, legacy)
        }
    }
    return result
}

/// Places the panel near the anchor rect, on the display containing the anchor
/// (falls back to the pointer's display, then the primary display).
private func keyboardMarkOrigin(anchor: CGRect, pointer: CGPoint) -> NSPoint {
    var ids = [CGDirectDisplayID](repeating: 0, count: 16)
    var count: UInt32 = 0
    CGGetActiveDisplayList(16, &ids, &count)
    let quartzDisplays = (0..<Int(count)).map { i -> KeyboardHighlightPolicy.Rect in
        let b = CGDisplayBounds(ids[i])
        return KeyboardHighlightPolicy.Rect(x: b.minX, y: b.minY, w: b.width, h: b.height)
    }
    let cx = Double(anchor.midX), cy = Double(anchor.midY)
    var idx = KeyboardHighlightPolicy.displayIndex(quartzX: cx, quartzY: cy, displays: quartzDisplays)
    if idx == 0, let first = quartzDisplays.first, !first.contains(cx, cy) {
        idx = KeyboardHighlightPolicy.displayIndex(quartzX: pointer.x, quartzY: pointer.y, displays: quartzDisplays)
    }
    let screens = NSScreen.screens
    var target: NSRect? = nil
    if idx < Int(count) {
        let want = ids[idx]
        target = screens.first { ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == want }?.visibleFrame
    }
    if target == nil { target = screens.first?.visibleFrame }
    let f = target ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    let primaryHeight = Double(screens.first?.frame.maxY ?? CGFloat(CGDisplayBounds(CGMainDisplayID()).height))
    let a = KeyboardHighlightPolicy.appKitRect(
        quartz: KeyboardHighlightPolicy.Rect(x: anchor.minX, y: anchor.minY, w: anchor.width, h: anchor.height),
        primaryHeight: primaryHeight)
    let o = KeyboardHighlightPolicy.anchorOrigin(
        anchorAppKit: a,
        visibleDisplay: KeyboardHighlightPolicy.Rect(x: f.minX, y: f.minY, w: f.width, h: f.height))
    return NSPoint(x: o.x, y: o.y)
}

/// Independent overlay controller for one miniature keyboard clone (default or app-specific).
private final class KeyboardCloneOverlayController {
    let cloneKey: String
    var statePath: String
    let panel: KeyboardMarkPanel
    let view: KeyboardMarkView
    var state: KeyboardHighlightPolicy.State
    var eventAt: Double
    var currentOrigin: NSPoint
    var glideFrom: NSPoint
    var glideTarget: NSPoint
    var glideStart: Double? = nil

    var isAppClone: Bool { cloneKey != KeyboardHighlightPolicy.defaultCloneKey }

    init(cloneKey: String, statePath: String, state: KeyboardHighlightPolicy.State, now: Double) {
        self.cloneKey = cloneKey
        self.statePath = statePath
        self.state = state
        self.eventAt = now

        let w = CGFloat(KeyboardHighlightPolicy.panelWidth), h = CGFloat(KeyboardHighlightPolicy.panelHeight)
        let panel = KeyboardMarkPanel(contentRect: NSRect(x: 0, y: 0, width: w, height: h),
                                      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.isExcludedFromWindowsMenu = true
        panel.animationBehavior = .none
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        applyOverlayCaptureSharing(panel)
        panel.setAccessibilityElement(false)
        let view = KeyboardMarkView(frame: NSRect(x: 0, y: 0, width: w, height: h))
        panel.contentView = view
        self.panel = panel
        self.view = view

        view.steps = state.steps
        view.kind = state.kind
        view.label = state.label
        view.cloneKey = cloneKey
        view.appLabel = state.appLabel

        let origin = keyboardMarkOrigin(anchor: CGRect(x: state.ax, y: state.ay, width: state.aw, height: state.ah),
                                        pointer: CGPoint(x: state.x, y: state.y))
        self.currentOrigin = origin
        self.glideFrom = origin
        self.glideTarget = origin
        panel.setFrameOrigin(origin)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
    }

    func applyUpdate(_ fresh: KeyboardHighlightPolicy.State, path: String, now: Double) {
        state = fresh
        statePath = path
        eventAt = now
        view.steps = fresh.steps
        view.kind = fresh.kind
        view.label = fresh.label
        view.cloneKey = cloneKey
        view.appLabel = fresh.appLabel

        let target = keyboardMarkOrigin(anchor: CGRect(x: fresh.ax, y: fresh.ay, width: fresh.aw, height: fresh.ah),
                                        pointer: CGPoint(x: fresh.x, y: fresh.y))
        if panel.alphaValue <= 0.01 || !panel.isVisible {
            currentOrigin = target
            glideFrom = target
            glideTarget = target
            glideStart = nil
            panel.setFrameOrigin(target)
        } else if target != glideTarget {
            glideFrom = currentOrigin
            glideTarget = target
            glideStart = now
        }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    /// Advances animation one frame. Returns true when faded out and cleaned up.
    func tick(now: Double, cloneTTLEnv: String?) -> Bool {
        if let g = glideStart {
            let t = (now - g) / KeyboardHighlightPolicy.glideSeconds
            let e = CGFloat(KeyboardHighlightPolicy.glideProgress(t))
            currentOrigin = NSPoint(x: glideFrom.x + (glideTarget.x - glideFrom.x) * e,
                                    y: glideFrom.y + (glideTarget.y - glideFrom.y) * e)
            if t >= 1 { currentOrigin = glideTarget; glideStart = nil }
            panel.setFrameOrigin(currentOrigin)
        }
        let elapsed = now - eventAt
        view.elapsed = elapsed
        view.ledPulse = 0.5 + 0.5 * sin(elapsed * 5)
        let end = KeyboardHighlightPolicy.animationEnd(kind: state.kind, stepCount: state.steps.count)
        let hold = KeyboardHighlightPolicy.effectiveHoldSeconds(isAppClone: isAppClone, env: cloneTTLEnv)
        let holdUntil = end + hold
        if elapsed < KeyboardHighlightPolicy.fadeInSeconds {
            panel.alphaValue = CGFloat(elapsed / KeyboardHighlightPolicy.fadeInSeconds)
        } else if elapsed <= holdUntil {
            panel.alphaValue = 1
        } else {
            let f = (elapsed - holdUntil) / KeyboardHighlightPolicy.fadeOutSeconds
            panel.alphaValue = CGFloat(max(0, 1 - f))
            if f >= 1 {
                cleanup()
                return true
            }
        }
        view.needsDisplay = true
        return false
    }

    private func cleanup() {
        panel.orderOut(nil)
        // Only remove state file if no newer command overwrote it in the meantime.
        if let onDisk = readKeyboardMarkState(at: statePath), onDisk.seq == state.seq {
            unlink(statePath)
        }
        if !isAppClone, let legacy = readKeyboardMarkState(at: keyboardMarkStatePath()), legacy.seq == state.seq {
            unlink(keyboardMarkStatePath())
        }
    }
}

/// Hidden helper: __keyboard-mark. Holds an exclusive lock while alive so a
/// single helper serves all active keyboard clones simultaneously; exits cleanly
/// once every clone has faded out.
func runKeyboardMarkHelper() -> Int32 {
    let lockFD = open(keyboardMarkLockPath(), O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
    guard lockFD >= 0 else { return 4 }
    guard flock(lockFD, LOCK_EX | LOCK_NB) == 0 else { return 0 }

    let initialStates = scanKeyboardCloneStates()
    guard !initialStates.isEmpty else { return 2 }

    let app = NSApplication.shared
    guard app.setActivationPolicy(.accessory), !NSScreen.screens.isEmpty else { return 4 }

    let startNow = CFAbsoluteTimeGetCurrent()
    var clones: [String: KeyboardCloneOverlayController] = [:]
    for (key, entry) in initialStates {
        clones[key] = KeyboardCloneOverlayController(cloneKey: key, statePath: entry.path,
                                                     state: entry.state, now: startNow)
    }

    let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { _ in
        let now = CFAbsoluteTimeGetCurrent()
        let cloneTTLEnv = envv("XYZLCU_KEYBOARD_CLONE_TTL")

        // Discover new clones and apply fresh commands to existing clones.
        let scanned = scanKeyboardCloneStates()
        for (key, entry) in scanned {
            if let existing = clones[key] {
                if entry.state.seq != existing.state.seq {
                    existing.applyUpdate(entry.state, path: entry.path, now: now)
                }
            } else {
                clones[key] = KeyboardCloneOverlayController(cloneKey: key, statePath: entry.path,
                                                             state: entry.state, now: now)
            }
        }

        // Advance every clone independently; remove faded-out clones.
        var expired: [String] = []
        for (key, controller) in clones {
            if controller.tick(now: now, cloneTTLEnv: cloneTTLEnv) {
                expired.append(key)
            }
        }
        for key in expired { clones.removeValue(forKey: key) }

        if clones.isEmpty {
            exit(0)
        }
    }
    RunLoop.main.add(timer, forMode: .common)
    CFRunLoopRun()
    return 0
}

private var keyboardMarkSeq = Int(CFAbsoluteTimeGetCurrent() * 1000) % 1_000_000_000

private func keyboardHighlightEnabled() -> Bool {
    guard KeyboardHighlightPolicy.isEnabled(keyboard: envv("XYZLCU_KEYBOARD_HIGHLIGHT"),
                                            cursor: envv("XYZLCU_CURSOR_HIGHLIGHT")) else { return false }
    let args = CommandLine.arguments
    if args.dropFirst().contains("selftest") || args.dropFirst().first == "selftest" { return false }
    if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return false }
    return true
}

private func keyboardHighlightRunning() -> Bool {
    let fd = open(keyboardMarkLockPath(), O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
    guard fd >= 0 else { return false }
    defer { close(fd) }
    if flock(fd, LOCK_EX | LOCK_NB) == 0 { flock(fd, LOCK_UN); return false }
    return true
}

private func currentPointerQuartz() -> CGPoint {
    if let e = CGEvent(source: nil) { return e.location }
    return .zero
}

private func activeQuartzDisplays() -> [KeyboardHighlightPolicy.Rect] {
    var ids = [CGDirectDisplayID](repeating: 0, count: 16)
    var count: UInt32 = 0
    CGGetActiveDisplayList(16, &ids, &count)
    return (0..<Int(count)).map { i in
        let b = CGDisplayBounds(ids[i])
        return KeyboardHighlightPolicy.Rect(x: b.minX, y: b.minY, w: b.width, h: b.height)
    }
}

private func axCopy(_ el: AXUIElement, _ attribute: String) -> AnyObject? {
    var v: AnyObject?
    guard AXUIElementCopyAttributeValue(el, attribute as CFString, &v) == .success else { return nil }
    return v
}

private func axElementValue(_ v: AnyObject?) -> AXUIElement? {
    guard let v, CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
    return (v as! AXUIElement)
}

private func axRectValue(_ v: AnyObject?) -> CGRect? {
    guard let v, CFGetTypeID(v) == AXValueGetTypeID() else { return nil }
    var r = CGRect.zero
    guard AXValueGetValue((v as! AXValue), .cgRect, &r) else { return nil }
    return r
}

private func axFrame(_ el: AXUIElement) -> CGRect? {
    guard let pv = axCopy(el, kAXPositionAttribute), CFGetTypeID(pv) == AXValueGetTypeID(),
          let sv = axCopy(el, kAXSizeAttribute), CFGetTypeID(sv) == AXValueGetTypeID() else { return nil }
    var p = CGPoint.zero, sz = CGSize.zero
    guard AXValueGetValue((pv as! AXValue), .cgPoint, &p), AXValueGetValue((sv as! AXValue), .cgSize, &sz) else { return nil }
    return CGRect(origin: p, size: sz)
}

/// Caret / selection bounds of the focused element, in Quartz coordinates.
private func axCaretBounds(_ el: AXUIElement) -> CGRect? {
    guard let rangeVal = axCopy(el, kAXSelectedTextRangeAttribute), CFGetTypeID(rangeVal) == AXValueGetTypeID() else { return nil }
    var boundsVal: AnyObject?
    guard AXUIElementCopyParameterizedAttributeValue(el, kAXBoundsForRangeParameterizedAttribute as CFString,
                                                     rangeVal, &boundsVal) == .success else { return nil }
    return axRectValue(boundsVal)
}

/// Finds a usable on-screen window frame (in Quartz coordinates) for a target PID.
private func resolveTargetWindowRect(pid: pid_t, preferred: CGRect?, displays: [KeyboardHighlightPolicy.Rect], timeout: Float) -> KeyboardHighlightPolicy.Rect? {
    func toValidRect(_ r: CGRect) -> KeyboardHighlightPolicy.Rect? {
        guard [r.minX, r.minY, r.width, r.height].allSatisfy({ $0.isFinite }), r.width > 20, r.height > 20 else { return nil }
        let kr = KeyboardHighlightPolicy.Rect(x: r.minX, y: r.minY, w: r.width, h: r.height)
        for d in displays {
            let ix = min(kr.x + kr.w, d.x + d.w) - max(kr.x, d.x)
            let iy = min(kr.y + kr.h, d.y + d.h) - max(kr.y, d.y)
            if ix > 0 && iy > 0 { return kr }
        }
        return displays.isEmpty ? kr : nil
    }
    if let preferred, let valid = toValidRect(preferred) { return valid }

    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, timeout)
    for attr in [kAXFocusedWindowAttribute, kAXMainWindowAttribute] {
        if let win = axElementValue(axCopy(app, attr)) {
            AXUIElementSetMessagingTimeout(win, timeout)
            if let f = axFrame(win), let valid = toValidRect(f) { return valid }
        }
    }

    if let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] {
        var best: (rect: KeyboardHighlightPolicy.Rect, area: Double)? = nil
        for info in list {
            guard let owner = info[kCGWindowOwnerPID as String] as? Int, owner == Int(pid) else { continue }
            let layer = (info[kCGWindowLayer as String] as? Int) ?? 0
            if layer != 0 { continue }
            guard let bd = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bd),
                  let valid = toValidRect(rect) else { continue }
            let area = valid.w * valid.h
            if best == nil || area > best!.area { best = (valid, area) }
        }
        if let best { return best.rect }
    }
    return nil
}

/// Lightweight anchor lookup: a handful of direct AX reads with a short
/// messaging timeout, no tree walking. When a target pid is given, anchors
/// strictly to that app's focused caret, focused element, or target window
/// (never leaking the frontmost app's caret) before falling back to the pointer.
private func resolveKeyboardAnchor(pid: pid_t?, windowFrame: CGRect? = nil) -> (rect: CGRect, source: KeyboardHighlightPolicy.AnchorSource) {
    let pointer = currentPointerQuartz()
    let displays = activeQuartzDisplays()
    let timeout: Float = 0.08

    var focused: AXUIElement? = nil
    if let pid, pid > 0 {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, timeout)
        focused = axElementValue(axCopy(app, kAXFocusedUIElementAttribute))
    } else {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, timeout)
        focused = axElementValue(axCopy(system, kAXFocusedUIElementAttribute))
    }

    var elementRect: KeyboardHighlightPolicy.Rect? = nil
    if let el = focused {
        AXUIElementSetMessagingTimeout(el, timeout)
        if let caret = axCaretBounds(el),
           KeyboardHighlightPolicy.caretBoundsUsable(
            KeyboardHighlightPolicy.Rect(x: caret.minX, y: caret.minY, w: caret.width, h: caret.height), displays: displays) {
            return (CGRect(x: caret.minX, y: caret.minY, width: max(caret.width, 1), height: max(caret.height, 1)), .caret)
        }
        if let f = axFrame(el), [f.minX, f.minY, f.width, f.height].allSatisfy({ $0.isFinite }) {
            let r = KeyboardHighlightPolicy.Rect(x: f.minX, y: f.minY, w: f.width, h: f.height)
            if KeyboardHighlightPolicy.caretBoundsUsable(r, displays: displays) { elementRect = r }
        }
    }

    let windowRect: KeyboardHighlightPolicy.Rect? = {
        if let pid, pid > 0 {
            return resolveTargetWindowRect(pid: pid, preferred: windowFrame, displays: displays, timeout: timeout)
        }
        return nil
    }()

    let fb = KeyboardHighlightPolicy.fallbackAnchor(
        elementQuartz: elementRect,
        windowQuartz: windowRect,
        pointerQuartz: (pointer.x, pointer.y)
    )
    return (CGRect(x: fb.rect.x, y: fb.rect.y, width: fb.rect.w, height: fb.rect.h), fb.source)
}

private func writeKeyboardStateAtomically(_ data: Data, to path: String) -> Bool {
    let tmp = path + ".tmp\(getpid())"
    guard (try? data.write(to: URL(fileURLWithPath: tmp), options: [])) != nil else { return false }
    chmod(tmp, 0o600)
    guard rename(tmp, path) == 0 else { unlink(tmp); return false }
    return true
}

/// Advisory only: any failure here is ignored and never changes the command result.
private func showKeyboardHighlight(kind: KeyboardHighlightPolicy.Kind, label: String, steps: [[String]],
                                   pid: pid_t?, windowFrame: CGRect? = nil,
                                   clone: CursorHighlightPolicy.CloneIdentity = .default, anchorFrame: CGRect? = nil) {
    guard keyboardHighlightEnabled(), !steps.isEmpty || !label.isEmpty else { return }
    if activeSpeedProfile.skipsOverlayAnimation { return }
    let dir = keyboardMarkDirectory()
    let clonesDir = keyboardMarkClonesDirectory()
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    try? FileManager.default.createDirectory(atPath: clonesDir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])

    let nowSeq = Int(CFAbsoluteTimeGetCurrent() * 1_000_000) % 1_000_000_000
    keyboardMarkSeq = max(keyboardMarkSeq + 1, nowSeq)
    let p = currentPointerQuartz()
    let anchor: (rect: CGRect, source: KeyboardHighlightPolicy.AnchorSource)
    if let anchorFrame, [anchorFrame.minX, anchorFrame.minY, anchorFrame.width, anchorFrame.height].allSatisfy({ $0.isFinite }),
       anchorFrame.width > 0, anchorFrame.height > 0 {
        // The command already resolved the exact input element (e.g. background type
        // into a field that is not the app's AX focus); anchor beside that field.
        anchor = (anchorFrame, .element)
    } else {
        anchor = resolveKeyboardAnchor(pid: pid, windowFrame: windowFrame)
    }
    let st = KeyboardHighlightPolicy.State(
        seq: keyboardMarkSeq, kind: kind, label: label, steps: steps,
        x: Double(p.x), y: Double(p.y),
        ax: Double(anchor.rect.minX), ay: Double(anchor.rect.minY),
        aw: Double(anchor.rect.width), ah: Double(anchor.rect.height),
        anchorSource: anchor.source.rawValue,
        cloneKey: clone.cloneKey, appLabel: clone.appLabel
    )
    guard let data = st.encodeJSON() else { return }
    let clonePath = keyboardMarkCloneStatePath(for: clone.cloneKey)
    guard writeKeyboardStateAtomically(data, to: clonePath) else { return }
    if !clone.isAppClone {
        _ = writeKeyboardStateAtomically(data, to: keyboardMarkStatePath())
    }
    if keyboardHighlightRunning() { return }
    let child = Process()
    child.executableURL = URL(fileURLWithPath: selfExecutablePath())
    child.arguments = ["__keyboard-mark"]
    child.standardInput = FileHandle.nullDevice
    child.standardOutput = FileHandle.nullDevice
    child.standardError = FileHandle.nullDevice
    try? child.run()
}

enum KeyboardHighlight {
    private static func resolvedClone(pid: pid_t?, explicit: CursorHighlightPolicy.CloneIdentity?) -> CursorHighlightPolicy.CloneIdentity {
        if let explicit { return explicit }
        if let pid, pid > 0 { return cursorClone(forPid: pid) }
        return cursorCloneForCommandTarget()
    }

    /// Show the mini keyboard for xyzlcu key combos targeting a BGTarget.
    static func notifyKey(_ combos: [String], target: BGTarget) {
        let r = KeyboardHighlightPolicy.parseCombos(combos)
        showKeyboardHighlight(kind: .key, label: r.label, steps: r.steps,
                              pid: target.pid, windowFrame: target.frame, clone: cursorClone(for: target))
    }

    /// Show the mini keyboard typing wave for xyzlcu type text targeting a BGTarget.
    static func notifyType(_ text: String, target: BGTarget) {
        showKeyboardHighlight(kind: .type, label: KeyboardHighlightPolicy.typeLabel(text),
                              steps: KeyboardHighlightPolicy.typeSteps(text),
                              pid: target.pid, windowFrame: target.frame, clone: cursorClone(for: target))
    }

    /// Show the mini keyboard for xyzlcu key combos (after they were sent).
    static func notifyKey(_ combos: [String], pid: pid_t? = nil, windowFrame: CGRect? = nil,
                          clone: CursorHighlightPolicy.CloneIdentity? = nil) {
        let r = KeyboardHighlightPolicy.parseCombos(combos)
        showKeyboardHighlight(kind: .key, label: r.label, steps: r.steps,
                              pid: pid, windowFrame: windowFrame, clone: resolvedClone(pid: pid, explicit: clone))
    }

    /// Show the mini keyboard typing wave for xyzlcu type text (after it was typed).
    static func notifyType(_ text: String, pid: pid_t? = nil, windowFrame: CGRect? = nil,
                           clone: CursorHighlightPolicy.CloneIdentity? = nil, anchorFrame: CGRect? = nil) {
        showKeyboardHighlight(kind: .type, label: KeyboardHighlightPolicy.typeLabel(text),
                              steps: KeyboardHighlightPolicy.typeSteps(text),
                              pid: pid, windowFrame: windowFrame, clone: resolvedClone(pid: pid, explicit: clone),
                              anchorFrame: anchorFrame)
    }
}

