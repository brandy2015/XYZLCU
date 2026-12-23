import AppKit
import Darwin
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// Display-only cursor highlight for agent-driven move / click / drag. The
/// panel never becomes key, never receives clicks and never creates events.
private final class CursorMarkPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

private struct CursorMarkPalette {
    let main: NSColor
    let accent: NSColor
    /// Bright fill for the lit half of the miniature mouse icon.
    let button: NSColor
    init(_ theme: CursorHighlightPolicy.Theme) {
        switch theme {
        case .cyan:
            main = NSColor(srgbRed: 0.0, green: 0.90, blue: 1.0, alpha: 1)
            accent = NSColor(srgbRed: 0.10, green: 1.0, blue: 0.78, alpha: 1)
            button = NSColor(srgbRed: 0.0, green: 224.0 / 255.0, blue: 1.0, alpha: 1)   // rgb(0, 224, 255)
        case .amber:
            main = NSColor(srgbRed: 1.0, green: 0.58, blue: 0.12, alpha: 1)
            accent = NSColor(srgbRed: 1.0, green: 0.80, blue: 0.36, alpha: 1)
            button = NSColor(srgbRed: 1.0, green: 149.0 / 255.0, blue: 0.0, alpha: 1)  // rgb(255, 149, 0)
        }
    }
}

private final class CursorMarkView: NSView {
    var ripples: [Double] = []           // progress 0...1 of each expanding click ripple
    var pulse: Double = 0               // gentle breathing while held
    var dragging = false
    var theme: CursorHighlightPolicy.Theme = .cyan
    var pill: CursorHighlightPolicy.Style? = nil
    var buttonFlash: Double = 0          // 0...1 extra brightness of the lit mouse-button half

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        setAccessibilityElement(false)
    }
    required init?(coder: NSCoder) { nil }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private func circle(_ c: NSPoint, _ r: CGFloat) -> NSBezierPath {
        NSBezierPath(ovalIn: NSRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
    }

    override func draw(_ dirtyRect: NSRect) {
        // The halo is always drawn at the view center, which the panel places on the pointer tip.
        let c = NSPoint(x: bounds.midX, y: bounds.midY)
        let pal = CursorMarkPalette(theme)
        let main = pal.main
        let dark = NSColor(srgbRed: 0.04, green: 0.05, blue: 0.12, alpha: 0.9)
        let ring = CGFloat(22 + pulse * 2.5)

        // Soft neon glow.
        if let glow = NSGradient(colors: [main.withAlphaComponent(0.42), main.withAlphaComponent(0.0)]) {
            glow.draw(in: circle(c, ring + 16), relativeCenterPosition: .zero)
        }
        // Dark outer rim + white inner rim keep contrast on light and dark backgrounds.
        dark.setStroke()
        let outer = circle(c, ring + 3.2); outer.lineWidth = 2.4; outer.stroke()
        NSColor.white.withAlphaComponent(0.95).setStroke()
        let rim = circle(c, ring); rim.lineWidth = 3.2; rim.stroke()
        (dragging ? pal.accent : main).setStroke()
        let accent = circle(c, ring); accent.lineWidth = 1.8; accent.stroke()
        // Inner halo and accent dot at the pointer tip.
        main.withAlphaComponent(0.28).setFill()
        circle(c, 9).fill()
        dark.setFill(); circle(c, 5.2).fill()
        NSColor.white.setFill(); circle(c, 4.0).fill()
        pal.accent.setFill(); circle(c, 2.8).fill()

        for p in ripples {
            let r = CGFloat(8 + p * 46)
            let a = CGFloat(1 - p)
            main.withAlphaComponent(0.85 * a).setStroke()
            let rip = circle(c, r); rip.lineWidth = 4 * a + 1; rip.stroke()
            NSColor.white.withAlphaComponent(0.7 * a).setStroke()
            let rip2 = circle(c, max(2, r - 4)); rip2.lineWidth = 1.2; rip2.stroke()
        }

        if let pill, pill.showsPill { drawBadge(pill, center: c, palette: pal) }
    }

    /// Crisp miniature mouse: rounded vertical capsule, upper ~42% split into
    /// left/right button halves, with the active half lit in the theme color.
    private func drawMouseIcon(in box: NSRect, lit: CursorHighlightPolicy.Button, palette pal: CursorMarkPalette, flash: Double) {
        let radius = box.width / 2
        let capsule = NSBezierPath(roundedRect: box, xRadius: radius, yRadius: radius)
        let stroke = NSColor.white.withAlphaComponent(0.92)
        let dim = NSColor.white.withAlphaComponent(0.13)
        let top = box.maxY
        let waistY = top - box.height * CGFloat(CursorHighlightPolicy.mouseButtonFraction)
        let midX = box.midX
        let inset: CGFloat = 0.9
        let inner = box.insetBy(dx: inset, dy: inset)
        let innerCapsule = NSBezierPath(roundedRect: inner, xRadius: inner.width / 2, yRadius: inner.height / 2)

        // Body: very subtle glass fill.
        NSColor.white.withAlphaComponent(0.05).setFill()
        capsule.fill()

        // Dim button halves, clipped to the capsule so the rounded corners stay clean.
        NSGraphicsContext.saveGraphicsState()
        innerCapsule.addClip()
        dim.setFill()
        NSRect(x: inner.minX, y: waistY, width: inner.width, height: inner.maxY - waistY).fill()

        // Lit half.
        let litRect = lit == .left
            ? NSRect(x: inner.minX, y: waistY, width: midX - inner.minX, height: inner.maxY - waistY)
            : NSRect(x: midX, y: waistY, width: inner.maxX - midX, height: inner.maxY - waistY)
        let f = CGFloat(min(1, max(0, flash)))
        NSGraphicsContext.saveGraphicsState()
        let glow = NSShadow()
        glow.shadowColor = pal.button.withAlphaComponent(0.75 + 0.25 * f)
        glow.shadowBlurRadius = 3.5 + 4 * f
        glow.shadowOffset = .zero
        glow.set()
        pal.button.withAlphaComponent(0.95).setFill()
        litRect.fill()
        NSGraphicsContext.restoreGraphicsState()
        if f > 0 {
            // Flash: lift the lit half toward white and spill a soft glow.
            NSColor.white.withAlphaComponent(0.55 * f).setFill()
            litRect.fill()
        }
        NSGraphicsContext.restoreGraphicsState()

        // Dividers: vertical split between buttons and horizontal waist line.
        let divider = NSColor(srgbRed: 0.05, green: 0.06, blue: 0.10, alpha: 0.85)
        divider.setStroke()
        let v = NSBezierPath()
        v.move(to: NSPoint(x: midX, y: waistY)); v.line(to: NSPoint(x: midX, y: inner.maxY))
        v.lineWidth = 1.0; v.stroke()
        stroke.withAlphaComponent(0.55).setStroke()
        let hline = NSBezierPath()
        hline.move(to: NSPoint(x: inner.minX, y: waistY)); hline.line(to: NSPoint(x: inner.maxX, y: waistY))
        hline.lineWidth = 0.9; hline.stroke()

        // Tiny scroll-wheel tick centered on the vertical divider.
        let wheelH: CGFloat = 4.6, wheelW: CGFloat = 1.8
        let wheel = NSRect(x: midX - wheelW / 2, y: waistY + (top - waistY) * 0.5 - wheelH / 2 + 0.4, width: wheelW, height: wheelH)
        NSColor(srgbRed: 0.05, green: 0.06, blue: 0.10, alpha: 0.9).setFill()
        NSBezierPath(roundedRect: wheel.insetBy(dx: -0.7, dy: -0.7), xRadius: 1.6, yRadius: 1.6).fill()
        stroke.setFill()
        NSBezierPath(roundedRect: wheel, xRadius: wheelW / 2, yRadius: wheelW / 2).fill()

        // Crisp outline on top.
        stroke.setStroke()
        let outline = NSBezierPath(roundedRect: box.insetBy(dx: 0.55, dy: 0.55), xRadius: radius - 0.55, yRadius: radius - 0.55)
        outline.lineWidth = CGFloat(CursorHighlightPolicy.mouseStrokeWidth)
        outline.stroke()
    }

    /// Dark-glass pill with a miniature mouse icon (and optional ×2 / 拖拽 text),
    /// offset bottom-right of the halo so it never covers the click target.
    private func drawBadge(_ style: CursorHighlightPolicy.Style, center c: NSPoint, palette pal: CursorMarkPalette) {
        let label = style.badge
        let font = NSFont.systemFont(ofSize: CGFloat(CursorHighlightPolicy.badgeFontSize), weight: .bold)
        let text: NSAttributedString? = label.map {
            NSAttributedString(string: $0, attributes: [
                .font: font,
                .foregroundColor: $0 == "×2" ? pal.button : NSColor.white.withAlphaComponent(0.96),
                .kern: 0.3])
        }
        let ts = text?.size() ?? .zero
        let iconW = CGFloat(CursorHighlightPolicy.mouseIconWidth)
        let iconH = CGFloat(CursorHighlightPolicy.mouseIconHeight)
        let gap = CGFloat(CursorHighlightPolicy.badgeIconTextGap)
        let h = CGFloat(CursorHighlightPolicy.badgeHeight)
        let lead = CGFloat(text == nil ? CursorHighlightPolicy.badgeIconOnlyPadding : CursorHighlightPolicy.badgeLeadingPadding)
        let trail = CGFloat(text == nil ? CursorHighlightPolicy.badgeIconOnlyPadding : CursorHighlightPolicy.badgeTrailingPadding)
        let w = lead + iconW + (text == nil ? 0 : gap + ceil(ts.width)) + trail
        // AppKit y grows upward, so "below" the halo means a smaller y.
        var rect = NSRect(x: c.x + CGFloat(CursorHighlightPolicy.badgeOffsetX),
                          y: c.y - CGFloat(CursorHighlightPolicy.badgeOffsetY) - h, width: w, height: h)
        rect.origin.x = min(max(2, rect.origin.x), bounds.maxX - w - 2)
        rect.origin.y = min(max(2, rect.origin.y), bounds.maxY - h - 2)
        let pillPath = NSBezierPath(roundedRect: rect, xRadius: h / 2, yRadius: h / 2)

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.45)
        shadow.shadowBlurRadius = 7
        shadow.shadowOffset = NSSize(width: 0, height: -1.5)
        shadow.set()
        NSColor(srgbRed: 15.0 / 255.0, green: 23.0 / 255.0, blue: 42.0 / 255.0, alpha: 0.88).setFill()
        pillPath.fill()
        NSGraphicsContext.restoreGraphicsState()

        // Thin theme-tinted edge plus a faint top sheen for the glass look.
        pal.main.withAlphaComponent(0.55).setStroke()
        let edge = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: h / 2 - 0.5, yRadius: h / 2 - 0.5)
        edge.lineWidth = 1; edge.stroke()
        NSColor.white.withAlphaComponent(0.10).setStroke()
        let sheen = NSBezierPath()
        sheen.move(to: NSPoint(x: rect.minX + h / 2, y: rect.maxY - 1.2))
        sheen.line(to: NSPoint(x: rect.maxX - h / 2, y: rect.maxY - 1.2))
        sheen.lineWidth = 0.8; sheen.stroke()

        let iconBox = NSRect(x: rect.minX + lead, y: rect.midY - iconH / 2, width: iconW, height: iconH)
        drawMouseIcon(in: iconBox, lit: style.litButton, palette: pal,
                      flash: style.pulsesLitButton ? buttonFlash : 0)

        if let text {
            text.draw(at: NSPoint(x: iconBox.maxX + gap, y: rect.midY - ts.height / 2))
        }
    }
}

private struct CursorMarkState {
    var seq: Int
    var kind: CursorHighlightPolicy.Kind
    var follow: Bool
    var from: CGPoint
    var to: CGPoint
    var ripple: Bool
    var button: CursorHighlightPolicy.Button
    var clicks: Int
    var speed: SpeedProfile
}

private func cursorMarkDirectory() -> String { NSHomeDirectory() + "/.xyzlcu" }
private func cursorMarkStatePath() -> String { cursorMarkDirectory() + "/cursor-highlight.state" }
private func cursorMarkLockPath() -> String { cursorMarkDirectory() + "/cursor-highlight.lock" }

private func readCursorMarkState() -> CursorMarkState? {
    guard let text = try? String(contentsOfFile: cursorMarkStatePath(), encoding: .utf8) else { return nil }
    let f = text.split(separator: " ")
    guard f.count >= 8, let seq = Int(f[0]), let kind = CursorHighlightPolicy.parseKind(String(f[1])),
          let fx = Double(f[3]), let fy = Double(f[4]), let tx = Double(f[5]), let ty = Double(f[6]),
          [fx, fy, tx, ty].allSatisfy({ $0.isFinite }) else { return nil }
    // Fields 9 and 10 (button, clicks) were added later; older writers default to left single.
    let button = CursorHighlightPolicy.parseButton(f.count > 8 ? String(f[8]) : nil)
    let clicks = CursorHighlightPolicy.parseClicks(f.count > 9 ? String(f[9]) : nil)
    // Field 11 (speed profile) was added later; older writers default to normal.
    let speed = SpeedProfile.parseStateField(f.count > 10 ? String(f[10]) : nil)
    return CursorMarkState(seq: seq, kind: kind, follow: f[2] == "1",
                           from: CGPoint(x: fx, y: fy), to: CGPoint(x: tx, y: ty),
                           ripple: f[7].trimmingCharacters(in: .whitespacesAndNewlines) == "1",
                           button: button, clicks: clicks, speed: speed)
}

private func liveCursorQuartz() -> CGPoint {
    let p = NSEvent.mouseLocation
    let top = NSScreen.screens.first?.frame.maxY ?? CGFloat(CGDisplayBounds(CGMainDisplayID()).height)
    return CGPoint(x: p.x, y: top - p.y)
}

/// Hidden helper: `__cursor-mark`. Holds an exclusive lock while alive so a
/// single helper serves rapid sequential commands; exits after hold + fade.
func runCursorMarkHelper() -> Int32 {
    let lockFD = open(cursorMarkLockPath(), O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
    guard lockFD >= 0 else { return 4 }
    guard flock(lockFD, LOCK_EX | LOCK_NB) == 0 else { return 0 }
    guard var state = readCursorMarkState() else { return 2 }

    let app = NSApplication.shared
    guard app.setActivationPolicy(.accessory), !NSScreen.screens.isEmpty else { return 4 }
    let size = CGFloat(CursorHighlightPolicy.panelSize)
    let panel = CursorMarkPanel(contentRect: NSRect(x: 0, y: 0, width: size, height: size),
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
    let view = CursorMarkView(frame: NSRect(x: 0, y: 0, width: size, height: size))
    panel.contentView = view

    var primaryTop = NSScreen.screens.first?.frame.maxY ?? 0
    func place(_ p: CGPoint) {
        let o = CursorHighlightPolicy.panelOrigin(quartzX: p.x, quartzY: p.y, primaryHeight: primaryTop, panelSize: Double(size))
        panel.setFrameOrigin(NSPoint(x: o.x, y: o.y))
    }

    let start = CFAbsoluteTimeGetCurrent()
    var segmentStart = start
    var segmentFrom = state.from
    var arrivedAt: Double? = nil
    var rippleStart: Double? = nil
    var position = state.from
    var lastDraw: (String, Bool) = ("", false)
    place(position)
    panel.alphaValue = 1
    panel.orderFrontRegardless()

    let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { _ in
        let now = CFAbsoluteTimeGetCurrent()
        if let fresh = readCursorMarkState(), fresh.seq != state.seq {
            state = fresh
            segmentStart = now
            segmentFrom = position
            arrivedAt = nil
            rippleStart = nil
            panel.alphaValue = 1
            if !panel.isVisible { panel.orderFrontRegardless() }
        }
        primaryTop = NSScreen.screens.first?.frame.maxY ?? primaryTop
        let style = CursorHighlightPolicy.style(kind: state.kind, button: state.button, clicks: state.clicks)
        view.dragging = state.kind == .drag && state.follow
        view.theme = style.theme
        // The drag badge is only shown while the drag is in progress.
        view.pill = (state.kind == .drag && !state.follow) ? nil : style
        if state.follow {
            // Drag: follow the live pointer through the intermediate steps.
            position = liveCursorQuartz()
            arrivedAt = nil
        } else {
            let duration = CursorHighlightPolicy.travelDuration(fromX: segmentFrom.x, fromY: segmentFrom.y, toX: state.to.x, toY: state.to.y, profile: state.speed)
            let t = duration <= 0 ? 1 : (now - segmentStart) / duration
            let p = CursorHighlightPolicy.interpolate(fromX: segmentFrom.x, fromY: segmentFrom.y, toX: state.to.x, toY: state.to.y, progress: t)
            position = CGPoint(x: p.x, y: p.y)
            if t >= 1 {
                position = state.to
                if arrivedAt == nil {
                    arrivedAt = now
                    if state.ripple && style.rippleCount > 0 { rippleStart = now }
                }
            }
        }
        place(position)
        if let r = rippleStart {
            let elapsed = now - r
            view.ripples = (0..<style.rippleCount).compactMap { CursorHighlightPolicy.rippleProgress(index: $0, elapsed: elapsed) }
            if elapsed >= CursorHighlightPolicy.rippleSpan(count: style.rippleCount) { rippleStart = nil; view.ripples = [] }
        } else { view.ripples = [] }
        view.buttonFlash = style.pulsesLitButton ? CursorHighlightPolicy.litButtonFlash(rippleProgresses: view.ripples) : 0
        view.pulse = 0.5 + 0.5 * sin((now - start) * 6)
        let key = view.ripples.map { String(format: "%.3f", $0) }.joined(separator: ",") + "|" + (view.pill?.badge ?? "") + "|" + String(view.pill?.showsPill ?? false) + "|" + String(format: "%.2f", view.buttonFlash) + "|" + view.theme.rawValue
        if key != lastDraw.0 || view.dragging != lastDraw.1 || arrivedAt != nil { view.needsDisplay = true }
        lastDraw = (key, view.dragging)

        if let a = arrivedAt {
            let held = now - a
            // Keep the badge visible for the full hold even if a double-click ripple runs long.
            let hold = max(CursorHighlightPolicy.holdSeconds, CursorHighlightPolicy.rippleSpan(count: style.rippleCount) + 0.3)
            if held > hold {
                let f = (held - hold) / CursorHighlightPolicy.fadeSeconds
                panel.alphaValue = CGFloat(max(0, 1 - f))
                if f >= 1 {
                    panel.orderOut(nil)
                    unlink(cursorMarkStatePath())
                    exit(0)
                }
            }
        } else if now - segmentStart > 30 {
            // Safety: never linger if a drag never reports completion.
            panel.orderOut(nil)
            exit(0)
        }
    }
    RunLoop.main.add(timer, forMode: .common)
    CFRunLoopRun()
    return 0
}

private var cursorMarkSeq = Int(CFAbsoluteTimeGetCurrent() * 1000) % 1_000_000_000

private func cursorHighlightEnabled() -> Bool {
    guard CursorHighlightPolicy.isEnabled(envv("XYZLCU_CURSOR_HIGHLIGHT")) else { return false }
    let args = CommandLine.arguments
    if args.dropFirst().contains("selftest") || args.dropFirst().first == "selftest" { return false }
    if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return false }
    return true
}

private func cursorHighlightRunning() -> Bool {
    let fd = open(cursorMarkLockPath(), O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
    guard fd >= 0 else { return false }
    defer { close(fd) }
    if flock(fd, LOCK_EX | LOCK_NB) == 0 { flock(fd, LOCK_UN); return false }
    return true
}

/// Advisory only: any failure here is ignored and never changes the command result.
func showCursorHighlight(_ kind: CursorHighlightPolicy.Kind, from: CGPoint, to: CGPoint,
                         follow: Bool = false, ripple: Bool = false,
                         button: CursorHighlightPolicy.Button = .left, clicks: Int = 1) {
    guard cursorHighlightEnabled(), from.x.isFinite, from.y.isFinite, to.x.isFinite, to.y.isFinite else { return }
    let dir = cursorMarkDirectory()
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    cursorMarkSeq += 1
    let n = min(2, max(1, clicks))
    let line = "\(cursorMarkSeq) \(kind.rawValue) \(follow ? 1 : 0) \(Double(from.x)) \(Double(from.y)) \(Double(to.x)) \(Double(to.y)) \(ripple ? 1 : 0) \(button.rawValue) \(n) \(activeSpeedProfile.rawValue)\n"
    let tmp = cursorMarkStatePath() + ".tmp\(getpid())"
    guard (try? line.write(toFile: tmp, atomically: false, encoding: .utf8)) != nil else { return }
    chmod(tmp, 0o600)
    guard rename(tmp, cursorMarkStatePath()) == 0 else { unlink(tmp); return }
    if cursorHighlightRunning() { return }
    let child = Process()
    child.executableURL = URL(fileURLWithPath: pathOf(getpid()))
    child.arguments = ["__cursor-mark"]
    child.standardInput = FileHandle.nullDevice
    child.standardOutput = FileHandle.nullDevice
    child.standardError = FileHandle.nullDevice
    try? child.run()
}

