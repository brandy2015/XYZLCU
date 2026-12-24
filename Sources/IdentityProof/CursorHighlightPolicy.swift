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
    /// profile and clamped to the profile's bounds (fast 0.08...0.22 s, turbo 0.05...0.12 s, instant 0.008...0.02 s).
    public static func travelDuration(fromX: Double, fromY: Double, toX: Double, toY: Double,
                                      profile: SpeedProfile) -> Double {
        let d = hypot(toX - fromX, toY - fromY)
        if d < 2 { return 0 }
        let base = min(0.6, max(0.18, travelSeconds * (0.6 + d / 900)))
        if profile == .normal { return base }
        if profile == .hyper { return 0 }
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
        case .hyper: return 0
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

    /// Deterministic RGB color in sRGB 0...1 range.
    public struct RGBColor: Equatable, Sendable {
        public var r: Double
        public var g: Double
        public var b: Double
        public init(r: Double, g: Double, b: Double) { self.r = r; self.g = g; self.b = b }
    }

    /// High-contrast accent palette for an app-specific cursor clone.
    public struct ClonePalette: Equatable, Sendable {
        public var name: String
        public var main: RGBColor
        public var accent: RGBColor
        public init(name: String, main: RGBColor, accent: RGBColor) {
            self.name = name; self.main = main; self.accent = accent
        }
    }

    /// 8 vibrant, high-contrast macOS dark/light-friendly accents.
    public static let clonePalettes: [ClonePalette] = [
        ClonePalette(name: "sky",       main: RGBColor(r: 0.00, g: 0.85, b: 1.00), accent: RGBColor(r: 0.42, g: 0.95, b: 1.00)),
        ClonePalette(name: "coral",     main: RGBColor(r: 1.00, g: 0.34, b: 0.52), accent: RGBColor(r: 1.00, g: 0.62, b: 0.72)),
        ClonePalette(name: "violet",    main: RGBColor(r: 0.68, g: 0.45, b: 1.00), accent: RGBColor(r: 0.82, g: 0.68, b: 1.00)),
        ClonePalette(name: "amber",     main: RGBColor(r: 1.00, g: 0.72, b: 0.16), accent: RGBColor(r: 1.00, g: 0.86, b: 0.48)),
        ClonePalette(name: "emerald",   main: RGBColor(r: 0.20, g: 0.88, b: 0.62), accent: RGBColor(r: 0.54, g: 0.96, b: 0.78)),
        ClonePalette(name: "cobalt",    main: RGBColor(r: 0.36, g: 0.58, b: 1.00), accent: RGBColor(r: 0.64, g: 0.78, b: 1.00)),
        ClonePalette(name: "tangerine", main: RGBColor(r: 1.00, g: 0.52, b: 0.22), accent: RGBColor(r: 1.00, g: 0.74, b: 0.52)),
        ClonePalette(name: "teal",      main: RGBColor(r: 0.14, g: 0.82, b: 0.82), accent: RGBColor(r: 0.50, g: 0.94, b: 0.94)),
    ]

    public static let defaultCloneKey = "default"
    public static let defaultCloneHoldSeconds: Double = 5.5
    public static let minCloneHoldSeconds: Double = 1.0
    public static let maxCloneHoldSeconds: Double = 60.0

    /// Compact App Name Badge geometry (shown on app-targeted clones).
    public static let appBadgeHeight: Double = 22
    public static let appBadgeFontSize: Double = 11.0
    public static let appBadgeDotDiameter: Double = 6.5
    public static let appBadgeLeadingPadding: Double = 8
    public static let appBadgeDotTextGap: Double = 5
    public static let appBadgeTrailingPadding: Double = 9
    public static let appBadgeGap: Double = 6

    /// Identity of a cursor clone (either the untargeted default cursor or an app-specific clone).
    public struct CloneIdentity: Equatable, Sendable {
        public var cloneKey: String
        public var appLabel: String?
        public var colorIndex: Int
        public var isAppClone: Bool { cloneKey != CursorHighlightPolicy.defaultCloneKey }
        public var palette: ClonePalette {
            let palettes = CursorHighlightPolicy.clonePalettes
            let idx = ((colorIndex % palettes.count) + palettes.count) % palettes.count
            return palettes[idx]
        }
        public init(cloneKey: String, appLabel: String?, colorIndex: Int) {
            self.cloneKey = cloneKey
            self.appLabel = appLabel
            self.colorIndex = colorIndex
        }
        public static let `default` = CloneIdentity(cloneKey: CursorHighlightPolicy.defaultCloneKey, appLabel: nil, colorIndex: 0)
    }

    /// Sanitizes an arbitrary clone key into a safe lowercase filename stem (<= 64 chars).
    public static func sanitizeCloneKey(_ raw: String?) -> String {
        guard let raw else { return defaultCloneKey }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed.isEmpty || trimmed == defaultCloneKey { return defaultCloneKey }
        var out = ""
        var prevDash = false
        for scalar in trimmed.unicodeScalars {
            let v = scalar.value
            let ok = (v >= 0x61 && v <= 0x7A) || (v >= 0x30 && v <= 0x39) || v == 0x2E || v == 0x5F || v == 0x2D
            if ok {
                if v == 0x2D {
                    if !prevDash && !out.isEmpty { out.append("-"); prevDash = true }
                } else {
                    out.unicodeScalars.append(scalar)
                    prevDash = false
                }
            } else if !prevDash && !out.isEmpty {
                out.append("-")
                prevDash = true
            }
            if out.count >= 64 { break }
        }
        let cleaned = out.trimmingCharacters(in: CharacterSet(charactersIn: "-."))
        return cleaned.isEmpty ? defaultCloneKey : cleaned
    }

    /// Builds a deterministic clone key from target app metadata.
    public static func makeCloneKey(bundleId: String?, appName: String?, pid: Int32?) -> String {
        if let b = bundleId?.trimmingCharacters(in: .whitespacesAndNewlines), !b.isEmpty {
            return sanitizeCloneKey("app-\(b)")
        }
        if let n = appName?.trimmingCharacters(in: .whitespacesAndNewlines), !n.isEmpty {
            let key = sanitizeCloneKey("app-\(n)")
            if key != defaultCloneKey && key != "app" { return key }
        }
        if let p = pid, p > 0 { return "pid-\(p)" }
        return defaultCloneKey
    }

    /// Formats a concise app name badge label (strips verbose suffixes, truncates to <= maxChars).
    public static func formatAppLabel(_ raw: String?, maxChars: Int = 12) -> String? {
        guard var s = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        for suffix in ["浏览器", " Browser", " browser", ".app"] {
            if s.hasSuffix(suffix) && s.count > suffix.count {
                s = String(s.dropLast(suffix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        guard !s.isEmpty else { return nil }
        let limit = max(2, maxChars)
        if s.count > limit {
            return String(s.prefix(limit - 1)) + "…"
        }
        return s
    }

    /// Stable FNV-1a 64-bit hash so the same app gets the same accent color across processes.
    public static func deterministicColorIndex(for cloneKey: String) -> Int {
        var hash: UInt64 = 14695981039346656037
        for byte in cloneKey.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1099511628211
        }
        return Int(hash % UInt64(clonePalettes.count))
    }

    public static func clonePalette(for cloneKey: String) -> ClonePalette {
        clonePalettes[deterministicColorIndex(for: cloneKey)]
    }

    public static func cloneIdentity(bundleId: String?, appName: String?, pid: Int32?) -> CloneIdentity {
        let key = makeCloneKey(bundleId: bundleId, appName: appName, pid: pid)
        guard key != defaultCloneKey else { return .default }
        let label = formatAppLabel(appName) ?? formatAppLabel(bundleId?.split(separator: ".").last.map(String.init)) ?? (pid.map { "PID \($0)" })
        return CloneIdentity(cloneKey: key, appLabel: label, colorIndex: deterministicColorIndex(for: key))
    }

    /// Idle hold duration before fade-out. Untargeted default highlights keep `holdSeconds`;
    /// app clones linger longer (default 5.5 s, overridable via `XYZLCU_CURSOR_CLONE_TTL`)
    /// so multiple simultaneous clones stay visibly present on screen while working.
    public static func cloneHoldSeconds(envValue: String?, isAppClone: Bool) -> Double {
        guard isAppClone else { return holdSeconds }
        guard let raw = envValue?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty, let v = Double(raw), v.isFinite, v > 0 else {
            return defaultCloneHoldSeconds
        }
        return min(maxCloneHoldSeconds, max(minCloneHoldSeconds, v))
    }

    private static let labelAllowed: CharacterSet = {
        var cs = CharacterSet.alphanumerics
        cs.insert(charactersIn: "-._~")
        return cs
    }()

    public static func encodeAppLabel(_ label: String?) -> String {
        guard let label, !label.isEmpty else { return "-" }
        return label.addingPercentEncoding(withAllowedCharacters: labelAllowed) ?? "-"
    }

    public static func decodeAppLabel(_ token: String?) -> String? {
        guard let raw = token?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty, raw != "-" else { return nil }
        let decoded = raw.removingPercentEncoding ?? raw
        return decoded.isEmpty ? nil : decoded
    }

    /// Parsed `~/.xyzlcu/cursor-highlight.state` or `~/.xyzlcu/cursor-clones/<key>.state` line.
    /// Fields 9-11 (button, clicks, speed), field 12 (scroll direction), and fields 13-14
    /// (cloneKey, percent-encoded appLabel) were added over time; missing trailing fields
    /// fall back to left / single / normal / none / default / nil.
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
        public var cloneKey: String
        public var appLabel: String?

        public init(seq: Int, kind: Kind, follow: Bool, fromX: Double, fromY: Double, toX: Double, toY: Double,
                    ripple: Bool, button: Button, clicks: Int, speed: String?, scroll: ScrollDirection,
                    cloneKey: String = CursorHighlightPolicy.defaultCloneKey, appLabel: String? = nil) {
            self.seq = seq; self.kind = kind; self.follow = follow
            self.fromX = fromX; self.fromY = fromY; self.toX = toX; self.toY = toY
            self.ripple = ripple; self.button = button; self.clicks = clicks
            self.speed = speed; self.scroll = scroll
            self.cloneKey = cloneKey; self.appLabel = appLabel
        }
    }

    /// Parses 8- to 14-field state lines (extra trailing fields are ignored).
    public static func parseStateLine(_ text: String) -> StateFields? {
        let f = text.split(separator: " ")
        guard f.count >= 8, let seq = Int(f[0]), let kind = parseKind(String(f[1])),
              let fx = Double(f[3]), let fy = Double(f[4]), let tx = Double(f[5]), let ty = Double(f[6]),
              [fx, fy, tx, ty].allSatisfy({ $0.isFinite }) else { return nil }
        var scroll = parseScrollDirection(f.count > 11 ? String(f[11]) : nil)
        // A scroll line without a usable direction still lights the wheel.
        if kind == .scroll && scroll == .none { scroll = .down }
        if kind != .scroll { scroll = .none }
        let cloneKey = f.count > 12 ? sanitizeCloneKey(String(f[12])) : defaultCloneKey
        let appLabel = f.count > 13 ? decodeAppLabel(String(f[13])) : nil
        return StateFields(seq: seq, kind: kind, follow: f[2] == "1",
                           fromX: fx, fromY: fy, toX: tx, toY: ty,
                           ripple: f[7].trimmingCharacters(in: .whitespacesAndNewlines) == "1",
                           button: parseButton(f.count > 8 ? String(f[8]) : nil),
                           clicks: parseClicks(f.count > 9 ? String(f[9]) : nil),
                           speed: f.count > 10 ? String(f[10]).trimmingCharacters(in: .whitespacesAndNewlines) : nil,
                           scroll: scroll, cloneKey: cloneKey, appLabel: appLabel)
    }

    /// Serializes a state line. Untargeted default highlights keep the legacy 11/12-field
    /// format; app-specific clones append scroll, cloneKey, and percent-encoded appLabel.
    public static func stateLine(seq: Int, kind: Kind, follow: Bool, fromX: Double, fromY: Double,
                                 toX: Double, toY: Double, ripple: Bool, button: Button, clicks: Int,
                                 speed: String, scroll: ScrollDirection = .none,
                                 cloneKey: String = CursorHighlightPolicy.defaultCloneKey,
                                 appLabel: String? = nil) -> String {
        let key = sanitizeCloneKey(cloneKey)
        var line = "\(seq) \(kind.rawValue) \(follow ? 1 : 0) \(fromX) \(fromY) \(toX) \(toY) \(ripple ? 1 : 0) \(button.rawValue) \(min(2, max(1, clicks))) \(speed)"
        if key != defaultCloneKey || (appLabel != nil && !appLabel!.isEmpty) {
            let scrollToken: ScrollDirection = kind == .scroll ? (scroll == .none ? .down : scroll) : .none
            line += " \(scrollToken.rawValue) \(key) \(encodeAppLabel(appLabel))"
        } else if kind == .scroll {
            line += " \(scroll.rawValue)"
        }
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
        /// Whether the miniature mouse's button half is lit (false for move & scroll).
        public var lightsButton: Bool
        /// Lights the miniature mouse's center scroll wheel (mint) instead of a button half.
        public var lightsWheel: Bool
        /// Direction of the rolling wheel notches and the arrow badge.
        public var scrollDirection: ScrollDirection
        public init(theme: Theme, rippleCount: Int, badge: String?, showsPill: Bool = true,
                    litButton: Button = .left, pulsesLitButton: Bool = false,
                    lightsButton: Bool = true,
                    lightsWheel: Bool = false, scrollDirection: ScrollDirection = .none) {
            self.theme = theme; self.rippleCount = rippleCount; self.badge = badge
            self.showsPill = showsPill; self.litButton = litButton; self.pulsesLitButton = pulsesLitButton
            self.lightsButton = lightsButton
            self.lightsWheel = lightsWheel; self.scrollDirection = scrollDirection
        }
    }

    public static func style(kind: Kind, button: Button = .left, clicks: Int = 1,
                             scroll: ScrollDirection = .none, isAppClone: Bool = false) -> Style {
        switch kind {
        case .move:
            return Style(theme: .cyan, rippleCount: 0, badge: nil, showsPill: isAppClone, lightsButton: false)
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

    /// Estimated width of the compact App Name Badge pill (colored dot + app name).
    public static func estimatedAppBadgeWidth(_ appLabel: String) -> Double {
        var text = 0.0
        for s in appLabel.unicodeScalars { text += s.value > 0x2E80 ? appBadgeFontSize : appBadgeFontSize * 0.64 }
        return appBadgeLeadingPadding + appBadgeDotDiameter + appBadgeDotTextGap + text + appBadgeTrailingPadding
    }

    /// App Name Badge rectangle inside the panel (AppKit view coordinates, origin bottom-left).
    /// Sits directly below the mouse pill, or above it when scrolling downward so downward
    /// Wi-Fi waves never collide with the label.
    public static func appBadgeRect(appLabel: String, badgeLabel: String? = nil,
                                    scrollDirection: ScrollDirection = .none,
                                    panelSize: Double = panelSize) -> (x: Double, y: Double, w: Double, h: Double) {
        let pill = badgeRect(label: badgeLabel, panelSize: panelSize)
        let w = min(panelSize - 16, estimatedAppBadgeWidth(appLabel))
        let h = appBadgeHeight
        let rawX = pill.x
        let x = min(max(8, rawX), panelSize - w - 8)
        let rawY = scrollDirection == .down ? (pill.y + pill.h + appBadgeGap) : (pill.y - appBadgeGap - h)
        let y = min(max(8, rawY), panelSize - h - 8)
        return (x, y, w, h)
    }

    /// True when the App Name Badge stays fully inside the panel canvas.
    public static func appBadgeFits(_ appLabel: String, badgeLabel: String? = nil,
                                    scrollDirection: ScrollDirection = .none,
                                    panelSize: Double = panelSize) -> Bool {
        let r = appBadgeRect(appLabel: appLabel, badgeLabel: badgeLabel, scrollDirection: scrollDirection, panelSize: panelSize)
        return r.x >= 0 && r.y >= 0 && r.x + r.w <= panelSize && r.y + r.h <= panelSize
    }
}

