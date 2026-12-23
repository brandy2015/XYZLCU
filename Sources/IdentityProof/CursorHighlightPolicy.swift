import Foundation

/// Pure geometry and configuration for the display-only agent cursor
/// highlight. Coordinates are global points; Quartz uses a top-left origin
/// on the primary display, AppKit uses a bottom-left origin.
public enum CursorHighlightPolicy {
    public enum Kind: String, Sendable { case move, click, drag, scroll }
    public enum Button: String, Sendable { case left, right }
    public enum Theme: String, Sendable { case cyan, amber, mint }

    /// Scroll direction shown by the miniature mouse's center wheel.
    /// `none` is written for every non-scroll highlight.
    public enum ScrollDirection: String, Sendable, CaseIterable {
        case up, down, left, right, none
    }

    /// Square canvas, symmetric around the pointer tip so the halo stays
    /// dead-center even though the pill badge sits bottom-right of the halo.
    public static let panelSize: Double = 280
    public static let travelSeconds: Double = 0.32
    public static let holdSeconds: Double = 1.0
    public static let fadeSeconds: Double = 0.35
    public static let rippleSeconds: Double = 0.55
    /// Second wave of a double click starts this long after the first.
    public static let doubleRippleGap: Double = 0.16

    /// Badge placement relative to the pointer tip: offset to the
    /// bottom-right (screen coordinates, y grows downward).
    public static let badgeOffsetX: Double = 30
    public static let badgeOffsetY: Double = 28
    public static let badgeHeight: Double = 30
    public static let badgeFontSize: Double = 12.5
    /// Miniature vector mouse icon inside the pill.
    public static let mouseIconWidth: Double = 16
    public static let mouseIconHeight: Double = 22
    /// Fraction of the mouse height (from the top) occupied by the two buttons.
    public static let mouseButtonFraction: Double = 0.42
    /// Crisp light outline of the miniature mouse capsule.
    public static let mouseStrokeWidth: Double = 1.4
    public static let badgeLeadingPadding: Double = 9
    public static let badgeIconTextGap: Double = 6
    public static let badgeTrailingPadding: Double = 10
    /// Horizontal padding for an icon-only pill (single click).
    public static let badgeIconOnlyPadding: Double = 8

    /// `XYZLCU_CURSOR_HIGHLIGHT=0` (also false/off/no) disables the highlight.
    public static func isEnabled(_ value: String?) -> Bool {
        guard let raw = value?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !raw.isEmpty else { return true }
        return !["0", "false", "off", "no", "disabled"].contains(raw)
    }

    /// AppKit origin of a square panel centered on a Quartz global point.
    /// `primaryHeight` is the primary display height (the screen whose
    /// AppKit frame origin is zero). Works for negative-X secondary displays
    /// and for displays above the primary (negative Quartz Y).
    public static func panelOrigin(quartzX: Double, quartzY: Double, primaryHeight: Double,
                                   panelSize: Double = panelSize) -> (x: Double, y: Double) {
        (quartzX - panelSize / 2, primaryHeight - quartzY - panelSize / 2)
    }

    public static func quartzPoint(appKitX: Double, appKitY: Double, primaryHeight: Double) -> (x: Double, y: Double) {
        (appKitX, primaryHeight - appKitY)
    }

    /// AppKit global position of the halo center for a panel placed by
    /// `panelOrigin`. The halo is drawn at the view center.
    public static func ringCenter(panelOriginX: Double, panelOriginY: Double,
                                  panelSize: Double = panelSize) -> (x: Double, y: Double) {
        (panelOriginX + panelSize / 2, panelOriginY + panelSize / 2)
    }

    public static func easeInOut(_ t: Double) -> Double {
        let c = min(1, max(0, t))
        return c < 0.5 ? 2 * c * c : 1 - pow(-2 * c + 2, 2) / 2
    }

    public static func interpolate(fromX: Double, fromY: Double, toX: Double, toY: Double, progress: Double) -> (x: Double, y: Double) {
        let e = easeInOut(progress)
        return (fromX + (toX - fromX) * e, fromY + (toY - fromY) * e)
    }

    /// Travel time grows mildly with distance but stays short.
    public static func travelDuration(fromX: Double, fromY: Double, toX: Double, toY: Double) -> Double {
        travelDuration(fromX: fromX, fromY: fromY, toX: toX, toY: toY, profile: .normal)
    }

    /// Travel time for a speed profile: the normal duration scaled by the
    /// profile and clamped to the profile's bounds (fast 0.08...0.22 s, turbo 0.05...0.12 s, instant 0.02...0.05 s).
    public static func travelDuration(fromX: Double, fromY: Double, toX: Double, toY: Double,
                                      profile: SpeedProfile) -> Double {
        let d = hypot(toX - fromX, toY - fromY)
        if d < 2 { return 0 }
        let base = min(0.6, max(0.18, travelSeconds * (0.6 + d / 900)))
        if profile == .normal { return base }
        let bounds = profile.highlightTravelBounds
        return min(bounds.max, max(bounds.min, base * profile.highlightTravelScale))
    }

    public static func parseKind(_ raw: String) -> Kind? { Kind(rawValue: raw) }

    /// Unknown or missing button tokens fall back to the left button.
    public static func parseButton(_ raw: String?) -> Button {
        guard let r = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else { return .left }
        return Button(rawValue: r) ?? .left
    }

    /// Click count is clamped to 1...2 (anything above 2 still reads as a double click).
    public static func parseClicks(_ raw: String?) -> Int {
        guard let r = raw?.trimmingCharacters(in: .whitespacesAndNewlines), let n = Int(r) else { return 1 }
        return min(2, max(1, n))
    }

    public static func button(right: Bool) -> Button { right ? .right : .left }

    /// Unknown or missing direction tokens read as `none`.
    public static func parseScrollDirection(_ raw: String?) -> ScrollDirection {
        guard let r = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else { return .none }
        return ScrollDirection(rawValue: r) ?? .none
    }

    /// Normalizes `scroll dx dy` deltas into one direction. `scroll` documents
    /// positive dy as scrolling up; positive dx moves the horizontal scrollbar
    /// toward the left, so positive dx is `left`. The dominant axis wins; ties go
    /// to the vertical axis. Zero or non-finite deltas give `none`.
    public static func scrollDirection(dx: Double, dy: Double) -> ScrollDirection {
        guard dx.isFinite, dy.isFinite else { return .none }
        if dx == 0 && dy == 0 { return .none }
        if abs(dy) >= abs(dx) { return dy > 0 ? .up : .down }
        return dx > 0 ? .left : .right
    }

    /// Compact arrow badge for a scroll direction; nil for `none`.
    public static func scrollSymbol(_ direction: ScrollDirection) -> String? {
        switch direction {
        case .up: return "↑"
        case .down: return "↓"
        case .left: return "←"
        case .right: return "→"
        case .none: return nil
        }
    }

    /// Unit vector of the rolling-notch motion in AppKit view coordinates
    /// (y grows upward): up = (0, 1), down = (0, -1), left = (-1, 0), right = (1, 0).
    public static func scrollMotionVector(_ direction: ScrollDirection) -> (x: Double, y: Double) {
        switch direction {
        case .up: return (0, 1)
        case .down: return (0, -1)
        case .left: return (-1, 0)
        case .right: return (1, 0)
        case .none: return (0, 0)
        }
    }

    /// Duration of one rolling-notch cycle on the lit scroll wheel.
    /// One tread cycle of the rolling scroll wheel. ~0.28 s gives 2-3 visible
    /// roll cycles during a scroll pulse.
    public static let wheelRollSeconds: Double = 0.28
    /// How long the wheel keeps rolling after a scroll (seconds), per speed tier.
    /// Scaled gently so fast tiers still show a rolling wheel, not a click flash.
    public static func scrollRollSeconds(profile: SpeedProfile) -> Double {
        switch profile {
        case .normal: return 0.75
        case .fast: return 0.68
        case .turbo: return 0.62
        case .instant: return 0.56
        }
    }

    /// Offset (in tread spacings, 0..<1) of the rolling treads along the scroll
    /// direction for a roll `phase`. Tread `k` sits at `k + offset` spacings from
    /// the wheel's trailing edge, measured in the direction of motion, so the
    /// offset grows with phase and the treads glide the way the content scrolls.
    public static func wheelTreadOffset(phase: Double) -> Double {
        guard phase.isFinite else { return 0 }
        let t = phase - phase.rounded(.down)
        return t < 0 ? t + 1 : t
    }

    /// Position of rolling tread `index` along the motion axis, as a fraction of
    /// the wheel length measured from the trailing edge in the motion direction
    /// (0 = trailing edge, 1 = leading edge). `count` treads are evenly spaced.
    public static func wheelTreadPosition(index: Int, count: Int, phase: Double) -> Double {
        guard count > 0 else { return 0 }
        let raw = (Double(index) + wheelTreadOffset(phase: phase)) / Double(count)
        return raw - raw.rounded(.down)
    }

    /// Glide of the scroll arrow badge along the scroll direction, in points:
    /// slides from -amplitude to +amplitude in the motion direction and wraps,
    /// fading in at the start and out at the end of each cycle. Returns (travel, alpha).
    public static func scrollArrowGlide(phase: Double, amplitude: Double = 3.0) -> (offset: Double, alpha: Double) {
        let t = wheelTreadOffset(phase: phase)
        let travel = (t - 0.5) * 2 * amplitude   // -amplitude -> +amplitude, wraps while faded out
        let alpha = t < 0.15 ? t / 0.15 : (t > 0.85 ? (1 - t) / 0.15 : 1)
        return (travel, max(0, min(1, alpha)))
    }

    /// Phase (0..<1) of the rolling wheel notches `elapsed` seconds after the scroll.
    public static func wheelRollPhase(elapsed: Double, period: Double = wheelRollSeconds) -> Double {
        guard elapsed.isFinite, period > 0, elapsed > 0 else { return 0 }
        let t = (elapsed / period).truncatingRemainder(dividingBy: 1)
        return t < 0 ? t + 1 : t
    }

    /// Number of staggered Wi-Fi arcs radiating from the miniature mouse on scroll.
    public static let wifiWaveCount: Int = 3
    /// Outward travel of the Wi-Fi arcs, in points.
    public static let wifiWaveTravel: Double = 26
    /// Gap between the miniature mouse edge and the first Wi-Fi arc, in points.
    public static let wifiWaveGap: Double = 3
    /// Half-angle of each Wi-Fi arc sweep, in degrees.
    public static let wifiArcHalfSweepDeg: Double = 40

    /// One Wi-Fi arc at animation `phase` (0..<1): its own progress (0..<1),
    /// outward radius offset in points, opacity, and stroke width.
    public struct WifiWave: Equatable, Sendable {
        public var progress: Double
        public var radiusOffset: Double
        public var alpha: Double
        public var lineWidth: Double
    }

    /// Staggered radiating wave `index` of `count`. Opacity rises quickly until
    /// progress 0.1, then fades smoothly to 0 at progress 1; the stroke thins slightly as it expands.
    public static func wifiWaveSample(index: Int, count: Int = wifiWaveCount, phase: Double,
                                      travel: Double = wifiWaveTravel) -> WifiWave {
        let n = max(1, count)
        let base = wheelTreadOffset(phase: phase)
        let p = wheelTreadOffset(phase: base + Double(((index % n) + n) % n) / Double(n))
        let alpha = p < 0.1 ? p / 0.1 : 1 - (p - 0.1) / 0.9
        return WifiWave(progress: p, radiusOffset: p * travel, alpha: max(0, min(1, alpha)),
                        lineWidth: 2.4 - 0.4 * p)
    }

    /// Center angle (degrees, AppKit: 0 = +x, counter-clockwise, y up) of the Wi-Fi arcs.
    public static func wifiArcCenterAngleDeg(_ direction: ScrollDirection) -> Double {
        switch direction {
        case .up: return 90
        case .down: return 270
        case .left: return 180
        case .right: return 0
        case .none: return 90
        }
    }

    /// Start radius of the Wi-Fi arcs: just outside the miniature mouse along the scroll axis.
    public static func wifiArcStartRadius(_ direction: ScrollDirection) -> Double {
        switch direction {
        case .left, .right: return mouseIconWidth / 2 + wifiWaveGap
        default: return mouseIconHeight / 2 + wifiWaveGap
        }
    }

    /// Whether the Wi-Fi arcs for `direction`, drawn around a mouse icon centered at
    /// (`iconCenterX`, `iconCenterY`) in view coordinates, stay inside a square panel.
    public static func wifiWavesFit(direction: ScrollDirection, iconCenterX: Double, iconCenterY: Double,
                                    panelSize: Double = panelSize) -> Bool {
        let reach = wifiArcStartRadius(direction) + wifiWaveTravel + 4
        let m = wifiArcCenterAngleDeg(direction) * Double.pi / 180
        let dx = cos(m) * reach, dy = sin(m) * reach
        let xs = [iconCenterX, iconCenterX + dx, iconCenterX + dx * 0.77 - dy * 0.64, iconCenterX + dx * 0.77 + dy * 0.64]
        let ys = [iconCenterY, iconCenterY + dy, iconCenterY + dy * 0.77 + dx * 0.64, iconCenterY + dy * 0.77 - dx * 0.64]
        return xs.allSatisfy { $0 >= 0 && $0 <= panelSize } && ys.allSatisfy { $0 >= 0 && $0 <= panelSize }
    }

    /// Parsed `~/.xyzlcu/cursor-highlight.state` line. Fields 9-11 (button, clicks,
    /// speed) and field 12 (scroll direction) were added over time; missing
    /// trailing fields fall back to left / single / normal / none.
    public struct StateFields: Equatable, Sendable {
        public var seq: Int
        public var kind: Kind
        public var follow: Bool
        public var fromX: Double
        public var fromY: Double
        public var toX: Double
        public var toY: Double
        public var ripple: Bool
        public var button: Button
        public var clicks: Int
        public var speed: String?
        public var scroll: ScrollDirection
    }

    /// Parses 8- to 12-field state lines (extra trailing fields are ignored).
    public static func parseStateLine(_ text: String) -> StateFields? {
        let f = text.split(separator: " ")
        guard f.count >= 8, let seq = Int(f[0]), let kind = parseKind(String(f[1])),
              let fx = Double(f[3]), let fy = Double(f[4]), let tx = Double(f[5]), let ty = Double(f[6]),
              [fx, fy, tx, ty].allSatisfy({ $0.isFinite }) else { return nil }
        var scroll = parseScrollDirection(f.count > 11 ? String(f[11]) : nil)
        // A scroll line without a usable direction still lights the wheel.
        if kind == .scroll && scroll == .none { scroll = .down }
        if kind != .scroll { scroll = .none }
        return StateFields(seq: seq, kind: kind, follow: f[2] == "1",
                           fromX: fx, fromY: fy, toX: tx, toY: ty,
                           ripple: f[7].trimmingCharacters(in: .whitespacesAndNewlines) == "1",
                           button: parseButton(f.count > 8 ? String(f[8]) : nil),
                           clicks: parseClicks(f.count > 9 ? String(f[9]) : nil),
                           speed: f.count > 10 ? String(f[10]).trimmingCharacters(in: .whitespacesAndNewlines) : nil,
                           scroll: scroll)
    }

    /// Serializes a state line. Non-scroll highlights keep the legacy 11-field
    /// form; scroll highlights append the direction as the 12th field.
    public static func stateLine(seq: Int, kind: Kind, follow: Bool, fromX: Double, fromY: Double,
                                 toX: Double, toY: Double, ripple: Bool, button: Button, clicks: Int,
                                 speed: String, scroll: ScrollDirection = .none) -> String {
        var line = "\(seq) \(kind.rawValue) \(follow ? 1 : 0) \(fromX) \(fromY) \(toX) \(toY) \(ripple ? 1 : 0) \(button.rawValue) \(min(2, max(1, clicks))) \(speed)"
        if kind == .scroll { line += " \(scroll.rawValue)" }
        return line + "\n"
    }
    public static func clickCount(double: Bool) -> Int { double ? 2 : 1 }

    /// Visual style for one highlight.
    public struct Style: Equatable, Sendable {
        public var theme: Theme
        public var rippleCount: Int
        /// Text beside the mouse icon (x2 for double clicks, drag label for drags); nil for icon only.
        public var badge: String?
        /// Whether the pill with the miniature mouse icon is shown at all.
        public var showsPill: Bool
        /// Which half of the miniature mouse's button area is lit.
        public var litButton: Button
        /// Double clicks pulse the lit half twice, in sync with the two ripples.
        public var pulsesLitButton: Bool
        /// Lights the miniature mouse's center scroll wheel (mint) instead of a button half.
        public var lightsWheel: Bool
        /// Direction of the rolling wheel notches and the arrow badge.
        public var scrollDirection: ScrollDirection
        public init(theme: Theme, rippleCount: Int, badge: String?, showsPill: Bool = true,
                    litButton: Button = .left, pulsesLitButton: Bool = false,
                    lightsWheel: Bool = false, scrollDirection: ScrollDirection = .none) {
            self.theme = theme; self.rippleCount = rippleCount; self.badge = badge
            self.showsPill = showsPill; self.litButton = litButton; self.pulsesLitButton = pulsesLitButton
            self.lightsWheel = lightsWheel; self.scrollDirection = scrollDirection
        }
    }

    public static func style(kind: Kind, button: Button = .left, clicks: Int = 1,
                             scroll: ScrollDirection = .none) -> Style {
        switch kind {
        case .move:
            return Style(theme: .cyan, rippleCount: 0, badge: nil, showsPill: false)
        case .drag:
            return Style(theme: .cyan, rippleCount: 0, badge: "拖拽", litButton: .left)
        case .scroll:
            let d: ScrollDirection = scroll == .none ? .down : scroll
            // No arrow badge: the Wi-Fi arcs outside the compact pill show the direction.
            return Style(theme: .mint, rippleCount: 0, badge: nil, litButton: .left,
                         lightsWheel: true, scrollDirection: d)
        case .click:
            let n = min(2, max(1, clicks))
            return Style(theme: button == .right ? .amber : .cyan, rippleCount: n,
                         badge: n >= 2 ? "×2" : nil, litButton: button, pulsesLitButton: n >= 2)
        }
    }

    /// Progress (0...1) of ripple wave `index` (0-based) `elapsed` seconds
    /// after the click; nil when that wave has not started or has finished.
    public static func rippleProgress(index: Int, elapsed: Double) -> Double? {
        let t = (elapsed - Double(index) * doubleRippleGap) / rippleSeconds
        return (t >= 0 && t < 1) ? t : nil
    }

    /// Total time from the click until the last ripple wave has faded.
    public static func rippleSpan(count: Int) -> Double {
        count <= 0 ? 0 : rippleSeconds + Double(count - 1) * doubleRippleGap
    }

    /// Estimated pill width: mouse icon, plus optional text beside it (CJK glyphs ~1 em wide).
    public static func estimatedBadgeWidth(_ label: String?) -> Double {
        guard let label, !label.isEmpty else { return badgeIconOnlyPadding * 2 + mouseIconWidth }
        var text = 0.0
        for s in label.unicodeScalars { text += s.value > 0x2E80 ? badgeFontSize : badgeFontSize * 0.66 }
        return badgeLeadingPadding + mouseIconWidth + badgeIconTextGap + text + badgeTrailingPadding
    }

    /// Extra brightness (0...1) for the lit mouse-button half, peaking at the
    /// start of each ripple wave so a double click flashes twice.
    public static func litButtonFlash(rippleProgresses: [Double]) -> Double {
        var best = 0.0
        for p in rippleProgresses where p < 0.25 { best = max(best, 1 - p / 0.25) }
        return best
    }

    /// Badge rectangle inside the panel, in AppKit view coordinates
    /// (origin bottom-left). Its top-left sits bottom-right of the halo.
    public static func badgeRect(label: String?, panelSize: Double = panelSize) -> (x: Double, y: Double, w: Double, h: Double) {
        let c = panelSize / 2
        let w = estimatedBadgeWidth(label)
        return (c + badgeOffsetX, c - badgeOffsetY - badgeHeight, w, badgeHeight)
    }

    /// True when the badge stays fully inside the panel canvas.
    public static func badgeFits(_ label: String?, panelSize: Double = panelSize) -> Bool {
        let r = badgeRect(label: label, panelSize: panelSize)
        return r.x >= 0 && r.y >= 0 && r.x + r.w <= panelSize && r.y + r.h <= panelSize
    }
}

