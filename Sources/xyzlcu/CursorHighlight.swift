import AppKit
import Darwin
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// Display-only cursor highlight for agent-driven move / click / drag / scroll.
/// Supports multiple independent per-app cursor clones simultaneously managed by
/// a single lightweight `__cursor-mark` helper process. Panels never become key,
/// never receive clicks, and never create events.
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
    /// Optional app-clone accent color (tints pointer glow, rim, mouse outline, and app badge).
    let cloneMain: NSColor?
    let cloneAccent: NSColor?

    init(_ theme: CursorHighlightPolicy.Theme, clone: CursorHighlightPolicy.ClonePalette? = nil) {
        switch theme {
        case .cyan:
            main = NSColor(srgbRed: 0.0, green: 0.90, blue: 1.0, alpha: 1)
            accent = NSColor(srgbRed: 0.10, green: 1.0, blue: 0.78, alpha: 1)
            button = NSColor(srgbRed: 0.0, green: 224.0 / 255.0, blue: 1.0, alpha: 1)   // rgb(0, 224, 255)
        case .amber:
            main = NSColor(srgbRed: 1.0, green: 0.58, blue: 0.12, alpha: 1)
            accent = NSColor(srgbRed: 1.0, green: 0.80, blue: 0.36, alpha: 1)
            button = NSColor(srgbRed: 1.0, green: 149.0 / 255.0, blue: 0.0, alpha: 1)  // rgb(255, 149, 0)
        case .mint:
            main = NSColor(srgbRed: 60.0 / 255.0, green: 230.0 / 255.0, blue: 160.0 / 255.0, alpha: 1)   // rgb(60, 230, 160)
            accent = NSColor(srgbRed: 150.0 / 255.0, green: 1.0, blue: 205.0 / 255.0, alpha: 1)
            button = NSColor(srgbRed: 60.0 / 255.0, green: 230.0 / 255.0, blue: 160.0 / 255.0, alpha: 1)
        }
        if let clone {
            cloneMain = NSColor(srgbRed: CGFloat(clone.main.r), green: CGFloat(clone.main.g), blue: CGFloat(clone.main.b), alpha: 1)
            cloneAccent = NSColor(srgbRed: CGFloat(clone.accent.r), green: CGFloat(clone.accent.g), blue: CGFloat(clone.accent.b), alpha: 1)
        } else {
            cloneMain = nil
            cloneAccent = nil
        }
    }

    var haloMain: NSColor { cloneMain ?? main }
    var haloAccent: NSColor { cloneAccent ?? accent }
    var pillBorder: NSColor { (cloneMain ?? main).withAlphaComponent(cloneMain != nil ? 0.72 : 0.55) }
}

/// Mint/emerald used for the lit center scroll wheel and its Wi-Fi waves.
private let cursorMarkWheelMint = NSColor(srgbRed: 60.0 / 255.0, green: 230.0 / 255.0, blue: 160.0 / 255.0, alpha: 1)

private final class CursorMarkView: NSView {
    var ripples: [Double] = []           // progress 0...1 of each expanding click ripple
    var pulse: Double = 0                // gentle breathing while held
    var dragging = false
    var theme: CursorHighlightPolicy.Theme = .cyan
    var pill: CursorHighlightPolicy.Style? = nil
    var buttonFlash: Double = 0          // 0...1 extra brightness of the lit mouse-button half
    var wheelPhase: Double = 0           // 0..<1 rolling position of the lit scroll-wheel notches
    var wifiPhase: Double = 0            // 0..<1 outward progression of the scroll Wi-Fi arcs
    var clonePalette: CursorHighlightPolicy.ClonePalette? = nil
    var appLabel: String? = nil

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        setAccessibilityElement(false)
    }
    required init?(coder: NSCoder) { nil }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    /// Not flipped: y grows upward, so scroll-up treads move toward higher y.
    override var isFlipped: Bool { false }

    private func circle(_ c: NSPoint, _ r: CGFloat) -> NSBezierPath {
        NSBezierPath(ovalIn: NSRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
    }

    override func draw(_ dirtyRect: NSRect) {
        // The halo is always drawn at the view center, which the panel places on the pointer tip.
        let c = NSPoint(x: bounds.midX, y: bounds.midY)
        let pal = CursorMarkPalette(theme, clone: clonePalette)
        if let pill, pill.lightsWheel {
            // Scroll: no circular halo, ring, glow or click ripple around the pointer.
            // Only a minimal cursor point, the compact mouse pill, Wi-Fi arcs, and optional app badge.
            drawScrollCursorPoint(c, palette: pal)
            var pillRect: NSRect? = nil
            if pill.showsPill { pillRect = drawBadge(pill, center: c, palette: pal) }
            if let appLabel, !appLabel.isEmpty {
                drawAppNameBadge(appLabel, pillRect: pillRect, scrollDirection: pill.scrollDirection, center: c, palette: pal)
            }
            return
        }
        let main = pal.haloMain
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
        (dragging ? pal.haloAccent : main).setStroke()
        let accent = circle(c, ring); accent.lineWidth = 1.8; accent.stroke()
        // Inner halo and accent dot at the pointer tip.
        main.withAlphaComponent(0.28).setFill()
        circle(c, 9).fill()
        dark.setFill(); circle(c, 5.2).fill()
        NSColor.white.setFill(); circle(c, 4.0).fill()
        pal.haloAccent.setFill(); circle(c, 2.8).fill()

        for p in ripples {
            let r = CGFloat(8 + p * 46)
            let a = CGFloat(1 - p)
            main.withAlphaComponent(0.85 * a).setStroke()
            let rip = circle(c, r); rip.lineWidth = 4 * a + 1; rip.stroke()
            NSColor.white.withAlphaComponent(0.7 * a).setStroke()
            let rip2 = circle(c, max(2, r - 4)); rip2.lineWidth = 1.2; rip2.stroke()
        }

        var pillRect: NSRect? = nil
        if let pill, pill.showsPill { pillRect = drawBadge(pill, center: c, palette: pal) }
        if let appLabel, !appLabel.isEmpty {
            drawAppNameBadge(appLabel, pillRect: pillRect, scrollDirection: .none, center: c, palette: pal)
        }
    }

    /// Minimal cursor point for scroll highlights (no ring that could read as a click).
    private func drawScrollCursorPoint(_ c: NSPoint, palette pal: CursorMarkPalette) {
        let dark = NSColor(srgbRed: 0.04, green: 0.05, blue: 0.12, alpha: 0.9)
        dark.setFill(); circle(c, 5.4).fill()
        if let cloneMain = pal.cloneMain {
            cloneMain.withAlphaComponent(0.95).setStroke()
            let ring = circle(c, 5.2); ring.lineWidth = 1.3; ring.stroke()
        }
        NSColor.white.setFill(); circle(c, 3.8).fill()
        cursorMarkWheelMint.setFill(); circle(c, 2.6).fill()
    }

    /// Wi-Fi-style arcs radiating outward from the miniature mouse in the scroll
    /// direction: above the mouse for up, below for down, left/right beside it.
    /// Drawn in the overlay canvas outside the pill, so nothing clips them.
    private func drawScrollWifiWaves(mouse box: NSRect, direction: CursorHighlightPolicy.ScrollDirection, phase: Double) {
        let mint = cursorMarkWheelMint
        let center = NSPoint(x: box.midX, y: box.midY)
        let mid = CursorHighlightPolicy.wifiArcCenterAngleDeg(direction)
        let half = CursorHighlightPolicy.wifiArcHalfSweepDeg
        let start = CGFloat(CursorHighlightPolicy.wifiArcStartRadius(direction))
        for i in 0..<CursorHighlightPolicy.wifiWaveCount {
            let w = CursorHighlightPolicy.wifiWaveSample(index: i, phase: phase)
            guard w.alpha > 0.01 else { continue }
            let radius = start + CGFloat(w.radiusOffset)
            let path = NSBezierPath()
            path.appendArc(withCenter: center, radius: radius,
                           startAngle: CGFloat(mid - half), endAngle: CGFloat(mid + half))
            path.lineCapStyle = .round
            let a = CGFloat(w.alpha)
            // Soft mint glow, then a dark hairline underneath for contrast on light pages, then the mint arc.
            NSGraphicsContext.saveGraphicsState()
            let glow = NSShadow()
            glow.shadowColor = mint.withAlphaComponent(0.9 * a)
            glow.shadowBlurRadius = 5
            glow.shadowOffset = .zero
            glow.set()
            NSColor(srgbRed: 0.02, green: 0.08, blue: 0.06, alpha: 0.45 * a).setStroke()
            path.lineWidth = CGFloat(w.lineWidth) + 1.4
            path.stroke()
            mint.withAlphaComponent(a).setStroke()
            path.lineWidth = CGFloat(w.lineWidth)
            path.stroke()
            NSGraphicsContext.restoreGraphicsState()
        }
        // Small Wi-Fi source dot just outside the mouse edge in the scroll direction.
        let m = CGFloat(mid * Double.pi / 180)
        let dot = NSPoint(x: center.x + cos(m) * (start - 1.2), y: center.y + sin(m) * (start - 1.2))
        mint.withAlphaComponent(0.95).setFill()
        circle(dot, 1.5).fill()
    }

    /// Crisp miniature mouse: rounded vertical capsule, upper ~42% split into
    /// left/right button halves, with the active half lit in the theme color.
    /// When belonging to an app clone, its outer rim carries a subtle tint of
    /// the clone's accent color so different apps are distinguishable at a glance.
    private func drawMouseIcon(in box: NSRect, lit: CursorHighlightPolicy.Button, lightsButton: Bool,
                               palette pal: CursorMarkPalette, flash: Double,
                               wheel: CursorHighlightPolicy.ScrollDirection? = nil, wheelPhase: Double = 0) {
        let radius = box.width / 2
        let capsule = NSBezierPath(roundedRect: box, xRadius: radius, yRadius: radius)
        let stroke = pal.cloneAccent?.withAlphaComponent(0.96) ?? NSColor.white.withAlphaComponent(0.92)
        let dim = NSColor.white.withAlphaComponent(0.13)
        let top = box.maxY
        let waistY = top - box.height * CGFloat(CursorHighlightPolicy.mouseButtonFraction)
        let midX = box.midX
        let inset: CGFloat = 0.9
        let inner = box.insetBy(dx: inset, dy: inset)
        let innerCapsule = NSBezierPath(roundedRect: inner, xRadius: inner.width / 2, yRadius: inner.height / 2)

        // Body: subtle glass fill, lightly tinted for app clones.
        if let cloneMain = pal.cloneMain {
            cloneMain.withAlphaComponent(0.16).setFill()
        } else {
            NSColor.white.withAlphaComponent(0.05).setFill()
        }
        capsule.fill()

        // Dim button halves, clipped to the capsule so the rounded corners stay clean.
        NSGraphicsContext.saveGraphicsState()
        innerCapsule.addClip()
        dim.setFill()
        NSRect(x: inner.minX, y: waistY, width: inner.width, height: inner.maxY - waistY).fill()

        if wheel != nil || !lightsButton {
            // Scroll or pure move: neither button half is lit.
            NSGraphicsContext.restoreGraphicsState()
        } else {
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
        }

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
        let wheelRect = NSRect(x: midX - wheelW / 2, y: waistY + (top - waistY) * 0.5 - wheelH / 2 + 0.4, width: wheelW, height: wheelH)
        if let wheel {
            drawLitScrollWheel(wheelRect, direction: wheel, phase: wheelPhase)
        } else {
            NSColor(srgbRed: 0.05, green: 0.06, blue: 0.10, alpha: 0.9).setFill()
            NSBezierPath(roundedRect: wheelRect.insetBy(dx: -0.7, dy: -0.7), xRadius: 1.6, yRadius: 1.6).fill()
            stroke.setFill()
            NSBezierPath(roundedRect: wheelRect, xRadius: wheelW / 2, yRadius: wheelW / 2).fill()
        }

        // Crisp outline on top (clone-accent tinted for app clones).
        stroke.setStroke()
        let outline = NSBezierPath(roundedRect: box.insetBy(dx: 0.55, dy: 0.55), xRadius: radius - 0.55, yRadius: radius - 0.55)
        outline.lineWidth = CGFloat(CursorHighlightPolicy.mouseStrokeWidth)
        outline.stroke()
    }

    /// Center scroll wheel lit in mint green inside a dark wheel well, with
    /// high-contrast rolling treads and a cylindrical shading so it reads as a
    /// physical wheel spinning in the scroll direction. The view is not flipped
    /// (AppKit y grows upward), so `.up` moves the treads toward higher y.
    private func drawLitScrollWheel(_ base: NSRect, direction: CursorHighlightPolicy.ScrollDirection, phase: Double) {
        let mint = cursorMarkWheelMint
        // Larger wheel while scrolling so the rolling treads are readable at a glance.
        let wheel = NSRect(x: base.midX - 2.7, y: base.midY - 5.1, width: 5.4, height: 10.2)
        let radius = wheel.width / 2
        let well = NSColor(srgbRed: 0.02, green: 0.03, blue: 0.07, alpha: 0.96)

        // Dark wheel well / slot around the wheel.
        well.setFill()
        let slot = wheel.insetBy(dx: -1.1, dy: -1.1)
        NSBezierPath(roundedRect: slot, xRadius: slot.width / 2, yRadius: slot.height / 2).fill()

        // Bright mint body with a crisp glow.
        NSGraphicsContext.saveGraphicsState()
        let glow = NSShadow()
        glow.shadowColor = mint.withAlphaComponent(1.0)
        glow.shadowBlurRadius = 5
        glow.shadowOffset = .zero
        glow.set()
        mint.setFill()
        NSBezierPath(roundedRect: wheel, xRadius: radius, yRadius: radius).fill()
        NSGraphicsContext.restoreGraphicsState()

        let motion = CursorHighlightPolicy.scrollMotionVector(direction)
        let vertical = motion.y != 0
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: wheel, xRadius: radius, yRadius: radius).addClip()

        // Rolling treads: 4 crisp ridges evenly spaced, gliding along the motion axis.
        let count = 4
        let treadDark = NSColor(srgbRed: 0.0, green: 0.16, blue: 0.10, alpha: 0.88)
        let treadLight = NSColor.white.withAlphaComponent(0.55)
        for i in 0..<count {
            let f = CGFloat(CursorHighlightPolicy.wheelTreadPosition(index: i, count: count, phase: phase))
            if vertical {
                let length = wheel.height
                // f = 0 at the trailing edge, 1 at the leading edge, along the motion direction.
                let y = motion.y > 0 ? wheel.minY + f * length : wheel.maxY - f * length
                treadDark.setFill()
                NSRect(x: wheel.minX, y: y - 0.55, width: wheel.width, height: 1.1).fill()
                treadLight.setFill()
                NSRect(x: wheel.minX, y: y + 0.55, width: wheel.width, height: 0.45).fill()
            } else if motion.x != 0 {
                let length = wheel.width
                let x = motion.x > 0 ? wheel.minX + f * length : wheel.maxX - f * length
                treadDark.setFill()
                NSRect(x: x - 0.5, y: wheel.minY, width: 1.0, height: wheel.height).fill()
                treadLight.setFill()
                NSRect(x: x + 0.5, y: wheel.minY, width: 0.4, height: wheel.height).fill()
            }
        }

        // 3D cylinder shading: brighter across the middle, darker toward the ends
        // of the capsule along the rolling axis.
        let edge = NSColor(srgbRed: 0.0, green: 0.10, blue: 0.07, alpha: 0.55)
        let mid = NSColor.white.withAlphaComponent(0.30)
        if let shade = NSGradient(colors: [edge, mid, edge], atLocations: [0, 0.5, 1], colorSpace: .sRGB) {
            shade.draw(in: wheel, angle: vertical ? 90 : 0)
        }
        NSGraphicsContext.restoreGraphicsState()

        // Crisp rim.
        NSColor.white.withAlphaComponent(0.9).setStroke()
        let rim = NSBezierPath(roundedRect: wheel.insetBy(dx: 0.3, dy: 0.3), xRadius: radius - 0.3, yRadius: radius - 0.3)
        rim.lineWidth = 0.7
        rim.stroke()
    }

    /// Dark-glass pill with a miniature mouse icon (and optional ×2 / 拖拽 text),
    /// offset bottom-right of the halo so it never covers the click target.
    @discardableResult
    private func drawBadge(_ style: CursorHighlightPolicy.Style, center c: NSPoint, palette pal: CursorMarkPalette) -> NSRect {
        let label = style.badge
        let font = NSFont.systemFont(ofSize: CGFloat(CursorHighlightPolicy.badgeFontSize), weight: .bold)
        let text: NSAttributedString? = label.map {
            NSAttributedString(string: $0, attributes: [
                .font: font,
                .foregroundColor: $0 == "×2" ? pal.button : (style.lightsWheel ? cursorMarkWheelMint : NSColor.white.withAlphaComponent(0.96)),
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

        // Thin theme/clone-tinted edge plus a faint top sheen for the glass look.
        pal.pillBorder.setStroke()
        let edge = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: h / 2 - 0.5, yRadius: h / 2 - 0.5)
        edge.lineWidth = pal.cloneMain != nil ? 1.2 : 1.0
        edge.stroke()
        NSColor.white.withAlphaComponent(0.10).setStroke()
        let sheen = NSBezierPath()
        sheen.move(to: NSPoint(x: rect.minX + h / 2, y: rect.maxY - 1.2))
        sheen.line(to: NSPoint(x: rect.maxX - h / 2, y: rect.maxY - 1.2))
        sheen.lineWidth = 0.8; sheen.stroke()

        let iconBox = NSRect(x: rect.minX + lead, y: rect.midY - iconH / 2, width: iconW, height: iconH)
        drawMouseIcon(in: iconBox, lit: style.litButton, lightsButton: style.lightsButton, palette: pal,
                      flash: style.pulsesLitButton ? buttonFlash : 0,
                      wheel: style.lightsWheel ? style.scrollDirection : nil, wheelPhase: wheelPhase)

        if style.lightsWheel {
            drawScrollWifiWaves(mouse: iconBox, direction: style.scrollDirection, phase: wifiPhase)
        }

        if let text {
            var origin = NSPoint(x: iconBox.maxX + gap, y: rect.midY - ts.height / 2)
            if style.lightsWheel {
                // Glide the arrow in the scroll direction, synchronized with the wheel roll, fading at the wrap.
                let motion = CursorHighlightPolicy.scrollMotionVector(style.scrollDirection)
                let glide = CursorHighlightPolicy.scrollArrowGlide(phase: wheelPhase, amplitude: 3.2)
                let alpha = CGFloat(glide.alpha)
                let travel = CGFloat(glide.offset)
                let mint = cursorMarkWheelMint
                origin.x += CGFloat(motion.x) * travel
                origin.y += CGFloat(motion.y) * travel
                let gliding = NSAttributedString(string: text.string, attributes: [
                    .font: font, .foregroundColor: mint.withAlphaComponent(0.35 + 0.65 * alpha), .kern: 0.3])
                NSGraphicsContext.saveGraphicsState()
                pillPath.addClip()
                gliding.draw(at: origin)
                NSGraphicsContext.restoreGraphicsState()
            } else {
                text.draw(at: origin)
            }
        }
        return rect
    }

    /// Compact dark-glass App Name Badge pill with a glowing colored dot in the
    /// clone's accent color + crisp white app name text. Sits directly below the
    /// miniature mouse pill (or above it on scroll-down so Wi-Fi waves never collide).
    private func drawAppNameBadge(_ label: String, pillRect: NSRect?,
                                  scrollDirection: CursorHighlightPolicy.ScrollDirection,
                                  center c: NSPoint, palette pal: CursorMarkPalette) {
        let font = NSFont.systemFont(ofSize: CGFloat(CursorHighlightPolicy.appBadgeFontSize), weight: .semibold)
        let text = NSAttributedString(string: label, attributes: [
            .font: font,
            .foregroundColor: NSColor.white.withAlphaComponent(0.96),
            .kern: 0.15,
        ])
        let ts = text.size()
        let h = CGFloat(CursorHighlightPolicy.appBadgeHeight)
        let lead = CGFloat(CursorHighlightPolicy.appBadgeLeadingPadding)
        let dotD = CGFloat(CursorHighlightPolicy.appBadgeDotDiameter)
        let gap = CGFloat(CursorHighlightPolicy.appBadgeDotTextGap)
        let trail = CGFloat(CursorHighlightPolicy.appBadgeTrailingPadding)
        let w = min(bounds.width - 16, lead + dotD + gap + ceil(ts.width) + trail)

        let anchorX = pillRect?.minX ?? (c.x + CGFloat(CursorHighlightPolicy.badgeOffsetX))
        let anchorMinY = pillRect?.minY ?? (c.y - CGFloat(CursorHighlightPolicy.badgeOffsetY) - CGFloat(CursorHighlightPolicy.badgeHeight))
        let anchorMaxY = pillRect?.maxY ?? (c.y - CGFloat(CursorHighlightPolicy.badgeOffsetY))
        let badgeGap = CGFloat(CursorHighlightPolicy.appBadgeGap)
        let rawY = scrollDirection == .down ? (anchorMaxY + badgeGap) : (anchorMinY - badgeGap - h)

        var rect = NSRect(x: anchorX, y: rawY, width: w, height: h)
        rect.origin.x = min(max(8, rect.origin.x), bounds.maxX - w - 8)
        rect.origin.y = min(max(8, rect.origin.y), bounds.maxY - h - 8)

        let path = NSBezierPath(roundedRect: rect, xRadius: h / 2, yRadius: h / 2)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.45)
        shadow.shadowBlurRadius = 6
        shadow.shadowOffset = NSSize(width: 0, height: -1.2)
        shadow.set()
        NSColor(srgbRed: 15.0 / 255.0, green: 23.0 / 255.0, blue: 42.0 / 255.0, alpha: 0.90).setFill()
        path.fill()
        NSGraphicsContext.restoreGraphicsState()

        let dotColor = pal.haloMain
        dotColor.withAlphaComponent(0.68).setStroke()
        let border = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: h / 2 - 0.5, yRadius: h / 2 - 0.5)
        border.lineWidth = 1.0
        border.stroke()

        NSColor.white.withAlphaComponent(0.10).setStroke()
        let sheen = NSBezierPath()
        sheen.move(to: NSPoint(x: rect.minX + h / 2, y: rect.maxY - 1.1))
        sheen.line(to: NSPoint(x: rect.maxX - h / 2, y: rect.maxY - 1.1))
        sheen.lineWidth = 0.7; sheen.stroke()

        // Glowing clone-color dot.
        let dotCenter = NSPoint(x: rect.minX + lead + dotD / 2, y: rect.midY)
        NSGraphicsContext.saveGraphicsState()
        let dotGlow = NSShadow()
        dotGlow.shadowColor = dotColor.withAlphaComponent(0.95)
        dotGlow.shadowBlurRadius = 3.5
        dotGlow.shadowOffset = .zero
        dotGlow.set()
        dotColor.setFill()
        circle(dotCenter, dotD / 2).fill()
        NSGraphicsContext.restoreGraphicsState()

        // App name label.
        let textOrigin = NSPoint(x: rect.minX + lead + dotD + gap, y: rect.midY - ts.height / 2)
        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        text.draw(at: textOrigin)
        NSGraphicsContext.restoreGraphicsState()
    }
}

private func cursorMarkDirectory() -> String { NSHomeDirectory() + "/.xyzlcu" }
private func cursorMarkClonesDirectory() -> String { cursorMarkDirectory() + "/cursor-clones" }
private func cursorMarkStatePath() -> String { cursorMarkDirectory() + "/cursor-highlight.state" }
private func cursorMarkCloneStatePath(for cloneKey: String) -> String {
    cursorMarkClonesDirectory() + "/\(CursorHighlightPolicy.sanitizeCloneKey(cloneKey)).state"
}
private func cursorMarkLockPath() -> String { cursorMarkDirectory() + "/cursor-highlight.lock" }

private func readCursorMarkState(at path: String) -> CursorHighlightPolicy.StateFields? {
    guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { return nil }
    return CursorHighlightPolicy.parseStateLine(text)
}

/// Scans `~/.xyzlcu/cursor-clones/*.state` plus legacy `~/.xyzlcu/cursor-highlight.state`.
private func scanCursorCloneStates() -> [String: (path: String, state: CursorHighlightPolicy.StateFields)] {
    var result: [String: (path: String, state: CursorHighlightPolicy.StateFields)] = [:]
    let clonesDir = cursorMarkClonesDirectory()
    if let items = try? FileManager.default.contentsOfDirectory(atPath: clonesDir) {
        for item in items where item.hasSuffix(".state") {
            let path = clonesDir + "/" + item
            if let st = readCursorMarkState(at: path) {
                let stem = String(item.dropLast(".state".count))
                let key = st.cloneKey == CursorHighlightPolicy.defaultCloneKey && stem != CursorHighlightPolicy.defaultCloneKey
                    ? CursorHighlightPolicy.sanitizeCloneKey(stem)
                    : st.cloneKey
                result[key] = (path, st)
            }
        }
    }
    let legacyPath = cursorMarkStatePath()
    if let legacy = readCursorMarkState(at: legacyPath) {
        let key = legacy.cloneKey
        if let existing = result[key] {
            if legacy.seq > existing.state.seq { result[key] = (legacyPath, legacy) }
        } else {
            result[key] = (legacyPath, legacy)
        }
    }
    return result
}

private func liveCursorQuartz() -> CGPoint {
    let p = NSEvent.mouseLocation
    let top = NSScreen.screens.first?.frame.maxY ?? CGFloat(CGDisplayBounds(CGMainDisplayID()).height)
    return CGPoint(x: p.x, y: top - p.y)
}

/// Independent overlay controller for one cursor clone (default or app-specific).
private final class CloneOverlayController {
    let cloneKey: String
    var statePath: String
    let panel: CursorMarkPanel
    let view: CursorMarkView
    var state: CursorHighlightPolicy.StateFields
    let start: Double
    var segmentStart: Double
    var segmentFrom: CGPoint
    var arrivedAt: Double? = nil
    var rippleStart: Double? = nil
    var position: CGPoint
    var lastDraw: (String, Bool) = ("", false)

    var isAppClone: Bool { cloneKey != CursorHighlightPolicy.defaultCloneKey }

    init(cloneKey: String, statePath: String, state: CursorHighlightPolicy.StateFields, now: Double, primaryTop: CGFloat) {
        self.cloneKey = cloneKey
        self.statePath = statePath
        self.state = state
        self.start = now
        self.segmentStart = now
        self.segmentFrom = CGPoint(x: state.fromX, y: state.fromY)
        self.position = CGPoint(x: state.fromX, y: state.fromY)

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
        applyOverlayCaptureSharing(panel)
        panel.setAccessibilityElement(false)
        let view = CursorMarkView(frame: NSRect(x: 0, y: 0, width: size, height: size))
        panel.contentView = view
        self.panel = panel
        self.view = view

        place(position, primaryTop: primaryTop)
        panel.alphaValue = 1
        panel.orderFrontRegardless()
    }

    func place(_ p: CGPoint, primaryTop: CGFloat) {
        let size = Double(CursorHighlightPolicy.panelSize)
        let o = CursorHighlightPolicy.panelOrigin(quartzX: p.x, quartzY: p.y, primaryHeight: Double(primaryTop), panelSize: size)
        panel.setFrameOrigin(NSPoint(x: o.x, y: o.y))
    }

    func applyUpdate(_ fresh: CursorHighlightPolicy.StateFields, path: String, now: Double) {
        state = fresh
        statePath = path
        segmentStart = now
        segmentFrom = position
        arrivedAt = nil
        rippleStart = nil
        panel.alphaValue = 1
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    /// Advances animation by one frame. Returns `true` if the clone has finished
    /// fading out and should be removed.
    func tick(now: Double, primaryTop: CGFloat, cloneTTLEnv: String?) -> Bool {
        let style = CursorHighlightPolicy.style(kind: state.kind, button: state.button, clicks: state.clicks,
                                                scroll: state.scroll, isAppClone: isAppClone)
        view.dragging = state.kind == .drag && state.follow
        view.theme = style.theme
        view.clonePalette = isAppClone ? CursorHighlightPolicy.clonePalette(for: cloneKey) : nil
        view.appLabel = isAppClone ? state.appLabel : nil
        // The drag badge is only shown while the drag is in progress (unless an app clone keeps its identity).
        view.pill = (state.kind == .drag && !state.follow && !isAppClone) ? nil : style

        if state.follow {
            // Drag: follow the live pointer through the intermediate steps.
            position = liveCursorQuartz()
            arrivedAt = nil
        } else {
            let duration = CursorHighlightPolicy.travelDuration(fromX: segmentFrom.x, fromY: segmentFrom.y,
                                                                toX: state.toX, toY: state.toY,
                                                                profile: SpeedProfile.parseStateField(state.speed))
            let t = duration <= 0 ? 1 : (now - segmentStart) / duration
            let p = CursorHighlightPolicy.interpolate(fromX: segmentFrom.x, fromY: segmentFrom.y,
                                                      toX: state.toX, toY: state.toY, progress: t)
            position = CGPoint(x: p.x, y: p.y)
            if t >= 1 {
                position = CGPoint(x: state.toX, y: state.toY)
                if arrivedAt == nil {
                    arrivedAt = now
                    if state.ripple && style.rippleCount > 0 { rippleStart = now }
                }
            }
        }
        place(position, primaryTop: primaryTop)

        if let r = rippleStart {
            let elapsed = now - r
            view.ripples = (0..<style.rippleCount).compactMap { CursorHighlightPolicy.rippleProgress(index: $0, elapsed: elapsed) }
            if elapsed >= CursorHighlightPolicy.rippleSpan(count: style.rippleCount) { rippleStart = nil; view.ripples = [] }
        } else {
            view.ripples = []
        }
        view.buttonFlash = style.pulsesLitButton ? CursorHighlightPolicy.litButtonFlash(rippleProgresses: view.ripples) : 0
        view.wheelPhase = style.lightsWheel ? CursorHighlightPolicy.wheelRollPhase(elapsed: now - (rippleStart ?? arrivedAt ?? segmentStart)) : 0
        view.wifiPhase = style.lightsWheel ? CursorHighlightPolicy.wheelTreadOffset(phase: (now - (arrivedAt ?? segmentStart)) / 0.9) : 0
        // Scroll keeps a steady halo (no breathing pulse that could read as a click).
        view.pulse = style.lightsWheel ? 0.5 : 0.5 + 0.5 * sin((now - start) * 6)

        let key = view.ripples.map { String(format: "%.3f", $0) }.joined(separator: ",")
            + "|" + (view.pill?.badge ?? "")
            + "|" + String(view.pill?.showsPill ?? false)
            + "|" + String(view.pill?.lightsButton ?? false)
            + "|" + String(format: "%.2f", view.buttonFlash)
            + "|" + view.theme.rawValue
            + "|" + String(format: "%.3f", view.wheelPhase)
            + "|" + style.scrollDirection.rawValue
            + "|" + (view.appLabel ?? "")
        if key != lastDraw.0 || view.dragging != lastDraw.1 || arrivedAt != nil { view.needsDisplay = true }
        lastDraw = (key, view.dragging)

        if let a = arrivedAt {
            let held = now - a
            let baseHold = CursorHighlightPolicy.cloneHoldSeconds(envValue: cloneTTLEnv, isAppClone: isAppClone)
            let hold = max(baseHold, CursorHighlightPolicy.rippleSpan(count: style.rippleCount) + 0.3)
            if held > hold {
                let f = (held - hold) / CursorHighlightPolicy.fadeSeconds
                panel.alphaValue = CGFloat(max(0, 1 - f))
                if f >= 1 {
                    cleanup()
                    return true
                }
            }
        } else if now - segmentStart > 30 {
            // Safety: never linger if a drag never reports completion.
            cleanup()
            return true
        }
        return false
    }

    private func cleanup() {
        panel.orderOut(nil)
        // Only remove state file if no newer command overwrote it in the meantime.
        if let onDisk = readCursorMarkState(at: statePath), onDisk.seq == state.seq {
            unlink(statePath)
        }
        if !isAppClone, let legacy = readCursorMarkState(at: cursorMarkStatePath()), legacy.seq == state.seq {
            unlink(cursorMarkStatePath())
        }
    }
}

/// Hidden helper: `__cursor-mark`. Holds an exclusive lock while alive so a
/// single helper serves all active cursor clones simultaneously; exits cleanly
/// once every clone has faded out.
func runCursorMarkHelper() -> Int32 {
    let lockFD = open(cursorMarkLockPath(), O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
    guard lockFD >= 0 else { return 4 }
    guard flock(lockFD, LOCK_EX | LOCK_NB) == 0 else { return 0 }

    let initialStates = scanCursorCloneStates()
    guard !initialStates.isEmpty else { return 2 }

    let app = NSApplication.shared
    guard app.setActivationPolicy(.accessory), !NSScreen.screens.isEmpty else { return 4 }

    var primaryTop = NSScreen.screens.first?.frame.maxY ?? 0
    let startNow = CFAbsoluteTimeGetCurrent()
    var clones: [String: CloneOverlayController] = [:]
    for (key, entry) in initialStates {
        clones[key] = CloneOverlayController(cloneKey: key, statePath: entry.path, state: entry.state,
                                             now: startNow, primaryTop: primaryTop)
    }

    let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { _ in
        let now = CFAbsoluteTimeGetCurrent()
        primaryTop = NSScreen.screens.first?.frame.maxY ?? primaryTop
        let cloneTTLEnv = envv("XYZLCU_CURSOR_CLONE_TTL")

        // Discover new clones and apply fresh commands to existing clones.
        let scanned = scanCursorCloneStates()
        for (key, entry) in scanned {
            if let existing = clones[key] {
                if entry.state.seq != existing.state.seq {
                    existing.applyUpdate(entry.state, path: entry.path, now: now)
                }
            } else {
                clones[key] = CloneOverlayController(cloneKey: key, statePath: entry.path, state: entry.state,
                                                     now: now, primaryTop: primaryTop)
            }
        }

        // Advance every clone independently; remove faded-out clones.
        var expired: [String] = []
        for (key, controller) in clones {
            if controller.tick(now: now, primaryTop: primaryTop, cloneTTLEnv: cloneTTLEnv) {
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

private var cursorMarkSeq = Int(CFAbsoluteTimeGetCurrent() * 1_000_000) % 1_000_000_000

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

/// Resolves a deterministic per-app clone identity from a `BGTarget`.
func cursorClone(for target: BGTarget) -> CursorHighlightPolicy.CloneIdentity {
    laneDecorateClone(CursorHighlightPolicy.cloneIdentity(
        bundleId: target.app?.bundleIdentifier,
        appName: target.appName,
        pid: target.pid
    ))
}

/// Resolves a deterministic per-app clone identity from an `NSRunningApplication`.
func cursorClone(for app: NSRunningApplication?) -> CursorHighlightPolicy.CloneIdentity {
    guard let app else { return .default }
    return laneDecorateClone(CursorHighlightPolicy.cloneIdentity(
        bundleId: app.bundleIdentifier,
        appName: app.xName ?? app.localizedName,
        pid: app.processIdentifier
    ))
}

/// Resolves a deterministic per-app clone identity from a PID (returns `.default` when nil/invalid).
func cursorClone(forPid pid: pid_t?) -> CursorHighlightPolicy.CloneIdentity {
    guard let pid, pid > 0 else { return .default }
    if let app = NSRunningApplication(processIdentifier: pid) {
        return cursorClone(for: app)
    }
    return laneDecorateClone(CursorHighlightPolicy.cloneIdentity(bundleId: nil, appName: nil, pid: pid))
}

/// Resolves the clone for a foreground command: an explicit `--pid`, otherwise an explicit
/// `--app` (kept in `explicitGlobalApp`, since `move`/`drag` consume `--app` before running).
/// Untargeted commands keep the default single cursor.
func cursorCloneForCommandTarget() -> CursorHighlightPolicy.CloneIdentity {
    if let pid = commandTargetPid { return cursorClone(forPid: pid) }
    if let name = explicitGlobalApp, !name.isEmpty, let app = findApp(name) { return cursorClone(for: app) }
    return .default
}

private func writeStateAtomically(_ line: String, to path: String) -> Bool {
    let tmp = path + ".tmp\(getpid())"
    guard (try? line.write(toFile: tmp, atomically: false, encoding: .utf8)) != nil else { return false }
    chmod(tmp, 0o600)
    guard rename(tmp, path) == 0 else { unlink(tmp); return false }
    return true
}

/// Advisory only: any failure here is ignored and never changes the command result.
func showCursorHighlight(_ kind: CursorHighlightPolicy.Kind, from: CGPoint, to: CGPoint,
                         follow: Bool = false, ripple: Bool = false,
                         button: CursorHighlightPolicy.Button = .left, clicks: Int = 1,
                         scroll: CursorHighlightPolicy.ScrollDirection = .none,
                         clone: CursorHighlightPolicy.CloneIdentity = .default) {
    guard cursorHighlightEnabled(), from.x.isFinite, from.y.isFinite, to.x.isFinite, to.y.isFinite else { return }
    if activeSpeedProfile.skipsOverlayAnimation { return }
    let dir = cursorMarkDirectory()
    let clonesDir = cursorMarkClonesDirectory()
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    try? FileManager.default.createDirectory(atPath: clonesDir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])

    let nowSeq = Int(CFAbsoluteTimeGetCurrent() * 1_000_000) % 1_000_000_000
    cursorMarkSeq = max(cursorMarkSeq + 1, nowSeq)
    let line = CursorHighlightPolicy.stateLine(seq: cursorMarkSeq, kind: kind, follow: follow,
                                               fromX: Double(from.x), fromY: Double(from.y), toX: Double(to.x), toY: Double(to.y),
                                               ripple: ripple, button: button, clicks: clicks,
                                               speed: activeSpeedProfile.rawValue, scroll: scroll,
                                               cloneKey: clone.cloneKey, appLabel: clone.appLabel)
    let clonePath = cursorMarkCloneStatePath(for: clone.cloneKey)
    guard writeStateAtomically(line, to: clonePath) else { return }
    if !clone.isAppClone {
        _ = writeStateAtomically(line, to: cursorMarkStatePath())
    }
    if cursorHighlightRunning() { return }
    let child = Process()
    child.executableURL = URL(fileURLWithPath: selfExecutablePath())
    child.arguments = ["__cursor-mark"]
    child.standardInput = FileHandle.nullDevice
    child.standardOutput = FileHandle.nullDevice
    child.standardError = FileHandle.nullDevice
    try? child.run()
}
