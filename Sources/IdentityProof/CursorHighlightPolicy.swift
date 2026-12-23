import Foundation

/// Pure geometry and configuration for the display-only agent cursor
/// highlight. Coordinates are global points; Quartz uses a top-left origin
/// on the primary display, AppKit uses a bottom-left origin.
public enum CursorHighlightPolicy {
    public enum Kind: String, Sendable { case move, click, drag }
    public enum Button: String, Sendable { case left, right }
    public enum Theme: String, Sendable { case cyan, amber }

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
        public init(theme: Theme, rippleCount: Int, badge: String?, showsPill: Bool = true,
                    litButton: Button = .left, pulsesLitButton: Bool = false) {
            self.theme = theme; self.rippleCount = rippleCount; self.badge = badge
            self.showsPill = showsPill; self.litButton = litButton; self.pulsesLitButton = pulsesLitButton
        }
    }

    public static func style(kind: Kind, button: Button = .left, clicks: Int = 1) -> Style {
        switch kind {
        case .move:
            return Style(theme: .cyan, rippleCount: 0, badge: nil, showsPill: false)
        case .drag:
            return Style(theme: .cyan, rippleCount: 0, badge: "拖拽", litButton: .left)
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

