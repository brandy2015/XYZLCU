import AppKit
import Darwin
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// Display-only cute miniature keyboard overlay for agent-driven `key` / `type`.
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
}

private final class KeyboardMarkView: NSView {
    var steps: [[String]] = []
    var kind: KeyboardHighlightPolicy.Kind = .key
    var label = ""
    var elapsed: Double = 0
    var ledPulse: Double = 0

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

        // Subtle top sheen.
        NSGraphicsContext.saveGraphicsState()
        rounded(chassis, CGFloat(P.chassisRadius)).addClip()
        if let sheen = NSGradient(colors: [NSColor.white.withAlphaComponent(0.08), NSColor.white.withAlphaComponent(0.0)]) {
            sheen.draw(in: NSRect(x: chassis.minX, y: chassis.midY, width: chassis.width, height: chassis.height / 2), angle: 90)
        }
        if pulse > 0 {
            KeyboardMarkColors.cyan.withAlphaComponent(0.10 * pulse).setFill()
            chassis.fill()
        }
        NSGraphicsContext.restoreGraphicsState()

        // Pastel-cyan rim.
        KeyboardMarkColors.rim.setStroke()
        let rim = rounded(chassis.insetBy(dx: 0.6, dy: 0.6), CGFloat(P.chassisRadius) - 0.6)
        rim.lineWidth = 1.2
        rim.stroke()

        // Tiny status LED in the top-right corner.
        let led = NSRect(x: chassis.maxX - 11, y: chassis.maxY - 6.5, width: 4, height: 4)
        let active = press.values.max() ?? pulse
        let ledColor = active > 0.05 ? KeyboardMarkColors.cyan : KeyboardMarkColors.cyan.withAlphaComponent(0.45)
        NSGraphicsContext.saveGraphicsState()
        let ledGlow = NSShadow()
        ledGlow.shadowColor = KeyboardMarkColors.cyan.withAlphaComponent(0.9)
        ledGlow.shadowBlurRadius = 3 + 4 * CGFloat(max(active, ledPulse * 0.3))
        ledGlow.shadowOffset = .zero
        ledGlow.set()
        ledColor.setFill()
        NSBezierPath(ovalIn: led).fill()
        NSGraphicsContext.restoreGraphicsState()

        for k in P.layout { drawKeycap(k, press: CGFloat(press[k.id] ?? 0)) }

        if !label.isEmpty { drawPill() }
    }

    private func drawKeycap(_ k: KeyboardHighlightPolicy.Keycap, press: CGFloat) {
        let P = KeyboardHighlightPolicy.self
        let r = P.keycapRect(k)
        let lip = CGFloat(P.keyLip)
        let depth = CGFloat(P.pressDepth) * press
        // Base (3D lip) stays put; the cap face moves down when pressed.
        let base = NSRect(x: r.x, y: r.y, width: r.w, height: r.h)
        let face = NSRect(x: r.x, y: r.y + lip - depth, width: r.w, height: r.h - lip)
        let radius = CGFloat(P.keyCornerRadius)

        let warm: NSColor = k.role == .action ? KeyboardMarkColors.amber : KeyboardMarkColors.coral

        // Lip.
        KeyboardMarkColors.keyLip.setFill()
        rounded(base, radius).fill()

        // Halo glow around a pressed keycap.
        if press > 0.01 {
            NSGraphicsContext.saveGraphicsState()
            let glow = NSShadow()
            let color = k.role == .regular ? KeyboardMarkColors.cyan : warm
            glow.shadowColor = color.withAlphaComponent(0.95 * press)
            glow.shadowBlurRadius = 7 * press + 1
            glow.shadowOffset = .zero
            glow.set()
            color.withAlphaComponent(0.9 * press).setFill()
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
            if k.role == .regular {
                KeyboardMarkColors.cyan.withAlphaComponent(0.92 * press).setFill()
            } else {
                warm.withAlphaComponent(0.92 * press).setFill()
            }
            rounded(face, radius).fill()
            NSColor.white.withAlphaComponent(0.25 * press).setFill()
            rounded(face.insetBy(dx: 1.2, dy: 1.2), radius - 1).fill()
            if k.role == .regular {
                KeyboardMarkColors.cyan.withAlphaComponent(0.75 * press).setFill()
                rounded(face.insetBy(dx: 1.2, dy: 1.2), radius - 1).fill()
            } else {
                warm.withAlphaComponent(0.75 * press).setFill()
                rounded(face.insetBy(dx: 1.2, dy: 1.2), radius - 1).fill()
            }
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

    /// Sleek dark pill above the keyboard showing the combo or typed snippet.
    private func drawPill() {
        let P = KeyboardHighlightPolicy.self
        let c = P.chassisRect
        let font = NSFont.systemFont(ofSize: CGFloat(P.pillFontSize), weight: .semibold)
        let text = NSAttributedString(string: label, attributes: [
            .font: font, .foregroundColor: NSColor.white.withAlphaComponent(0.97), .kern: 0.2])
        let ts = text.size()
        let h = CGFloat(P.pillHeight)
        let w = min(CGFloat(P.pillMaxWidth), max(44, ceil(ts.width) + CGFloat(P.pillHorizontalPadding) * 2))
        let rect = NSRect(x: CGFloat(c.x + c.w / 2) - w / 2, y: CGFloat(c.y + c.h + P.pillGap), width: w, height: h)
        let pill = rounded(rect, h / 2)

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.45)
        shadow.shadowBlurRadius = 7
        shadow.shadowOffset = NSSize(width: 0, height: -1.5)
        shadow.set()
        NSColor(srgbRed: 15.0 / 255.0, green: 23.0 / 255.0, blue: 42.0 / 255.0, alpha: 0.92).setFill()
        pill.fill()
        NSGraphicsContext.restoreGraphicsState()

        KeyboardMarkColors.rim.setStroke()
        let edge = rounded(rect.insetBy(dx: 0.5, dy: 0.5), h / 2 - 0.5)
        edge.lineWidth = 1
        edge.stroke()

        NSGraphicsContext.saveGraphicsState()
        rounded(rect.insetBy(dx: 4, dy: 0), h / 2).addClip()
        text.draw(at: NSPoint(x: rect.midX - ts.width / 2, y: rect.midY - ts.height / 2))
        NSGraphicsContext.restoreGraphicsState()
    }
}

private struct KeyboardMarkState {
    var seq: Int
    var kind: KeyboardHighlightPolicy.Kind
    var label: String
    var steps: [[String]]
    var pointer: CGPoint   // Quartz global
    var anchor: CGRect     // Quartz global anchor rect (caret / field / pointer)
}

private func keyboardMarkDirectory() -> String { NSHomeDirectory() + "/.xyzlcu" }
private func keyboardMarkStatePath() -> String { keyboardMarkDirectory() + "/keyboard-highlight.state" }
private func keyboardMarkLockPath() -> String { keyboardMarkDirectory() + "/keyboard-highlight.lock" }

private func readKeyboardMarkState() -> KeyboardMarkState? {
    guard let data = FileManager.default.contents(atPath: keyboardMarkStatePath()),
          let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
          let seq = o["seq"] as? Int,
          let kindRaw = o["kind"] as? String, let kind = KeyboardHighlightPolicy.Kind(rawValue: kindRaw),
          let steps = o["steps"] as? [[String]],
          let x = o["x"] as? Double, let y = o["y"] as? Double, x.isFinite, y.isFinite else { return nil }
    var anchor = CGRect(x: x, y: y, width: 1, height: 1)
    if let ax = o["ax"] as? Double, let ay = o["ay"] as? Double,
       let aw = o["aw"] as? Double, let ah = o["ah"] as? Double,
       [ax, ay, aw, ah].allSatisfy({ $0.isFinite }), aw >= 0, ah >= 0 {
        anchor = CGRect(x: ax, y: ay, width: aw, height: ah)
    }
    return KeyboardMarkState(seq: seq, kind: kind, label: (o["label"] as? String) ?? "", steps: steps,
                             pointer: CGPoint(x: x, y: y), anchor: anchor)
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

/// Hidden helper: `__keyboard-mark`. Holds an exclusive lock while alive so a
/// single helper serves rapid sequential commands; exits after hold + fade.
func runKeyboardMarkHelper() -> Int32 {
    let lockFD = open(keyboardMarkLockPath(), O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
    guard lockFD >= 0 else { return 4 }
    guard flock(lockFD, LOCK_EX | LOCK_NB) == 0 else { return 0 }
    guard var state = readKeyboardMarkState() else { return 2 }

    let app = NSApplication.shared
    guard app.setActivationPolicy(.accessory), !NSScreen.screens.isEmpty else { return 4 }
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
    panel.setAccessibilityElement(false)
    let view = KeyboardMarkView(frame: NSRect(x: 0, y: 0, width: w, height: h))
    panel.contentView = view

    view.steps = state.steps
    view.kind = state.kind
    view.label = state.label
    var currentOrigin = keyboardMarkOrigin(anchor: state.anchor, pointer: state.pointer)
    var glideFrom = currentOrigin
    var glideTarget = currentOrigin
    var glideStart: Double? = nil
    panel.setFrameOrigin(currentOrigin)
    panel.alphaValue = 0
    panel.orderFrontRegardless()

    var eventAt = CFAbsoluteTimeGetCurrent()
    let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { _ in
        let now = CFAbsoluteTimeGetCurrent()
        if let fresh = readKeyboardMarkState(), fresh.seq != state.seq {
            state = fresh
            eventAt = now
            view.steps = state.steps
            view.kind = state.kind
            view.label = state.label
            let target = keyboardMarkOrigin(anchor: state.anchor, pointer: state.pointer)
            if panel.alphaValue <= 0.01 || !panel.isVisible {
                // First show / fully faded: snap before fading in.
                currentOrigin = target
                glideStart = nil
                panel.setFrameOrigin(target)
            } else if target != glideTarget {
                glideFrom = currentOrigin
                glideTarget = target
                glideStart = now
            }
            if !panel.isVisible { panel.orderFrontRegardless() }
        }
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
        let holdUntil = end + KeyboardHighlightPolicy.holdSeconds
        if elapsed < KeyboardHighlightPolicy.fadeInSeconds {
            panel.alphaValue = CGFloat(elapsed / KeyboardHighlightPolicy.fadeInSeconds)
        } else if elapsed <= holdUntil {
            panel.alphaValue = 1
        } else {
            let f = (elapsed - holdUntil) / KeyboardHighlightPolicy.fadeOutSeconds
            panel.alphaValue = CGFloat(max(0, 1 - f))
            if f >= 1 {
                panel.orderOut(nil)
                unlink(keyboardMarkStatePath())
                exit(0)
            }
        }
        view.needsDisplay = true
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

/// Lightweight anchor lookup: a handful of direct AX reads with a short
/// messaging timeout, no tree walking. Falls back to the pointer.
private func resolveKeyboardAnchor(pid: pid_t?) -> (rect: CGRect, source: KeyboardHighlightPolicy.AnchorSource) {
    let pointer = currentPointerQuartz()
    let pointerAnchor = (CGRect(x: pointer.x, y: pointer.y, width: 1, height: 1), KeyboardHighlightPolicy.AnchorSource.pointer)
    let displays = activeQuartzDisplays()
    let timeout: Float = 0.08

    var focused: AXUIElement? = nil
    if let pid, pid > 0 {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, timeout)
        focused = axElementValue(axCopy(app, kAXFocusedUIElementAttribute))
    }
    if focused == nil {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, timeout)
        focused = axElementValue(axCopy(system, kAXFocusedUIElementAttribute))
    }
    guard let el = focused else { return pointerAnchor }
    AXUIElementSetMessagingTimeout(el, timeout)

    if let caret = axCaretBounds(el),
       KeyboardHighlightPolicy.caretBoundsUsable(
        KeyboardHighlightPolicy.Rect(x: caret.minX, y: caret.minY, w: caret.width, h: caret.height), displays: displays) {
        return (CGRect(x: caret.minX, y: caret.minY, width: max(caret.width, 1), height: max(caret.height, 1)), .caret)
    }

    var elementRect: KeyboardHighlightPolicy.Rect? = nil
    if let f = axFrame(el), [f.minX, f.minY, f.width, f.height].allSatisfy({ $0.isFinite }) {
        let r = KeyboardHighlightPolicy.Rect(x: f.minX, y: f.minY, w: f.width, h: f.height)
        if KeyboardHighlightPolicy.caretBoundsUsable(r, displays: displays) { elementRect = r }
    }
    let fb = KeyboardHighlightPolicy.fallbackAnchor(elementQuartz: elementRect, pointerQuartz: (pointer.x, pointer.y))
    return (CGRect(x: fb.rect.x, y: fb.rect.y, width: fb.rect.w, height: fb.rect.h), fb.source)
}

/// Advisory only: any failure here is ignored and never changes the command result.
private func showKeyboardHighlight(kind: KeyboardHighlightPolicy.Kind, label: String, steps: [[String]], pid: pid_t?) {
    guard keyboardHighlightEnabled(), !steps.isEmpty || !label.isEmpty else { return }
    let dir = keyboardMarkDirectory()
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    keyboardMarkSeq += 1
    let p = currentPointerQuartz()
    let anchor = resolveKeyboardAnchor(pid: pid)
    let o: [String: Any] = ["seq": keyboardMarkSeq, "kind": kind.rawValue, "label": label, "steps": steps,
                            "x": Double(p.x), "y": Double(p.y),
                            "ax": Double(anchor.rect.minX), "ay": Double(anchor.rect.minY),
                            "aw": Double(anchor.rect.width), "ah": Double(anchor.rect.height),
                            "anchorSource": anchor.source.rawValue]
    guard let data = try? JSONSerialization.data(withJSONObject: o) else { return }
    let tmp = keyboardMarkStatePath() + ".tmp\(getpid())"
    guard (try? data.write(to: URL(fileURLWithPath: tmp), options: [])) != nil else { return }
    chmod(tmp, 0o600)
    guard rename(tmp, keyboardMarkStatePath()) == 0 else { unlink(tmp); return }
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
    /// Show the mini keyboard for `xyzlcu key` combos (after they were sent).
    static func notifyKey(_ combos: [String], pid: pid_t? = nil) {
        let r = KeyboardHighlightPolicy.parseCombos(combos)
        showKeyboardHighlight(kind: .key, label: r.label, steps: r.steps, pid: pid)
    }

    /// Show the mini keyboard typing wave for `xyzlcu type` text (after it was typed).
    static func notifyType(_ text: String, pid: pid_t? = nil) {
        showKeyboardHighlight(kind: .type, label: KeyboardHighlightPolicy.typeLabel(text),
                              steps: KeyboardHighlightPolicy.typeSteps(text), pid: pid)
    }
}
