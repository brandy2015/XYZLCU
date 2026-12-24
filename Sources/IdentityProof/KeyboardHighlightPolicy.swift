import Foundation

/// Pure layout, parsing and placement for the display-only cute miniature
/// keyboard overlay shown for agent-driven `key` and `type`.
/// Coordinates are global points; Quartz uses a top-left origin on the
/// primary display, AppKit uses a bottom-left origin.
public enum KeyboardHighlightPolicy {
    public enum Kind: String, Sendable { case key, type }

    /// Role of a keycap; drives the pressed color (modifiers / return are warm).
    public enum Role: String, Sendable { case regular, modifier, action }

    public struct Keycap: Equatable, Sendable {
        public var id: String
        public var legend: String
        /// Position in key units from the left edge of its row.
        public var x: Double
        public var row: Int
        public var width: Double
        public var role: Role
        public init(id: String, legend: String, x: Double, row: Int, width: Double, role: Role = .regular) {
            self.id = id; self.legend = legend; self.x = x; self.row = row; self.width = width; self.role = role
        }
    }

    // MARK: Geometry (points)

    public static let chassisWidth: Double = 304
    public static let chassisHeight: Double = 114
    public static let chassisRadius: Double = 18
    /// Transparent margin around the chassis inside the panel for the shadow / glow.
    public static let shadowMargin: Double = 14
    /// Gap between the floating label pill and the top of the chassis.
    public static let pillGap: Double = 6
    public static let pillHeight: Double = 24
    public static let pillFontSize: Double = 12
    public static let pillHorizontalPadding: Double = 12
    public static let pillMaxWidth: Double = 280

    public static let panelWidth: Double = chassisWidth + shadowMargin * 2
    public static let panelHeight: Double = shadowMargin + chassisHeight + pillGap + pillHeight + 8

    /// Key area insets inside the chassis.
    public static let keyAreaInsetX: Double = 8
    public static let keyAreaTop: Double = 9
    public static let keyAreaBottom: Double = 8
    public static let rowCount = 5
    public static let unitsPerRow: Double = 15
    public static let keyGap: Double = 2.5
    public static let rowGap: Double = 2.5
    public static let keyCornerRadius: Double = 5
    /// 3D bottom lip of each keycap.
    public static let keyLip: Double = 2
    /// How far a pressed keycap moves down.
    public static let pressDepth: Double = 1.5
    /// Distance from the bottom of the display (visible frame) to the panel.
    public static let bottomMargin: Double = 4

    public static var unitWidth: Double { (chassisWidth - keyAreaInsetX * 2) / unitsPerRow }
    public static var rowHeight: Double {
        (chassisHeight - keyAreaTop - keyAreaBottom - rowGap * Double(rowCount - 1)) / Double(rowCount)
    }

    /// Chassis rectangle in panel view coordinates (origin bottom-left).
    public static var chassisRect: (x: Double, y: Double, w: Double, h: Double) {
        (shadowMargin, shadowMargin, chassisWidth, chassisHeight)
    }

    /// Keycap rectangle in panel view coordinates (origin bottom-left, unpressed).
    public static func keycapRect(_ k: Keycap) -> (x: Double, y: Double, w: Double, h: Double) {
        let u = unitWidth
        let x = shadowMargin + keyAreaInsetX + k.x * u + keyGap / 2
        let w = k.width * u - keyGap
        let top = shadowMargin + chassisHeight - keyAreaTop - Double(k.row) * (rowHeight + rowGap)
        return (x, top - rowHeight, w, rowHeight)
    }

    private static func row(_ index: Int, _ keys: [(String, String, Double, Role)]) -> [Keycap] {
        var x = 0.0
        var out: [Keycap] = []
        for (id, legend, w, role) in keys {
            out.append(Keycap(id: id, legend: legend, x: x, row: index, width: w, role: role))
            x += w
        }
        return out
    }

    /// Compact cute 60% layout: every common key / modifier has a keycap.
    public static let layout: [Keycap] =
        row(0, [("esc", "esc", 1.5, .regular),
                ("1", "1", 1, .regular), ("2", "2", 1, .regular), ("3", "3", 1, .regular), ("4", "4", 1, .regular),
                ("5", "5", 1, .regular), ("6", "6", 1, .regular), ("7", "7", 1, .regular), ("8", "8", 1, .regular),
                ("9", "9", 1, .regular), ("0", "0", 1, .regular), ("minus", "-", 1, .regular), ("equal", "=", 1, .regular),
                ("backspace", "\u{232B}", 1.5, .regular)])
        + row(1, [("tab", "\u{21E5}", 1.5, .regular),
                  ("q", "Q", 1, .regular), ("w", "W", 1, .regular), ("e", "E", 1, .regular), ("r", "R", 1, .regular),
                  ("t", "T", 1, .regular), ("y", "Y", 1, .regular), ("u", "U", 1, .regular), ("i", "I", 1, .regular),
                  ("o", "O", 1, .regular), ("p", "P", 1, .regular),
                  ("lbracket", "[", 1, .regular), ("rbracket", "]", 1, .regular), ("backslash", "\\", 1.5, .regular)])
        + row(2, [("capslock", "\u{21EA}", 1.75, .modifier),
                  ("a", "A", 1, .regular), ("s", "S", 1, .regular), ("d", "D", 1, .regular), ("f", "F", 1, .regular),
                  ("g", "G", 1, .regular), ("h", "H", 1, .regular), ("j", "J", 1, .regular), ("k", "K", 1, .regular),
                  ("l", "L", 1, .regular), ("semicolon", ";", 1, .regular), ("quote", "'", 1, .regular),
                  ("return", "\u{23CE}", 2.25, .action)])
        + row(3, [("lshift", "\u{21E7}", 2.25, .modifier),
                  ("z", "Z", 1, .regular), ("x", "X", 1, .regular), ("c", "C", 1, .regular), ("v", "V", 1, .regular),
                  ("b", "B", 1, .regular), ("n", "N", 1, .regular), ("m", "M", 1, .regular),
                  ("comma", ",", 1, .regular), ("period", ".", 1, .regular), ("slash", "/", 1, .regular),
                  ("rshift", "\u{21E7}", 2.75, .modifier)])
        + row(4, [("fn", "fn", 1, .modifier), ("ctrl", "\u{2303}", 1, .modifier), ("opt", "\u{2325}", 1.25, .modifier),
                  ("cmd", "\u{2318}", 1.5, .modifier), ("space", "", 4.75, .regular), ("rcmd", "\u{2318}", 1.5, .modifier),
                  ("left", "\u{2190}", 1, .regular), ("down", "\u{2193}", 1, .regular), ("up", "\u{2191}", 1, .regular),
                  ("right", "\u{2192}", 1, .regular)])

    public static func keycap(_ id: String) -> Keycap? { layout.first { $0.id == id } }

    /// True when every keycap lies inside the chassis and no two overlap.
    public static func layoutIsValid() -> Bool {
        let c = chassisRect
        let rects = layout.map(keycapRect)
        for r in rects {
            if r.x < c.x || r.y < c.y || r.x + r.w > c.x + c.w + 1e-6 || r.y + r.h > c.y + c.h + 1e-6 { return false }
            if r.w <= 0 || r.h <= 0 { return false }
        }
        for i in rects.indices {
            for j in rects.indices where j > i {
                let a = rects[i], b = rects[j]
                let overlapX = min(a.x + a.w, b.x + b.w) - max(a.x, b.x)
                let overlapY = min(a.y + a.h, b.y + b.h) - max(a.y, b.y)
                if overlapX > 1e-6 && overlapY > 1e-6 { return false }
            }
        }
        return Set(layout.map(\.id)).count == layout.count
    }

    /// Every row spans exactly `unitsPerRow` units.
    public static func rowsAreFull() -> Bool {
        for r in 0..<rowCount {
            let keys = layout.filter { $0.row == r }
            let total = keys.reduce(0.0) { $0 + $1.width }
            if abs(total - unitsPerRow) > 1e-9 { return false }
        }
        return true
    }

    // MARK: Enable / disable

    /// Disabled when `XYZLCU_KEYBOARD_HIGHLIGHT` or `XYZLCU_CURSOR_HIGHLIGHT` is 0/false/off/no/disabled.
    public static func isEnabled(keyboard: String?, cursor: String?) -> Bool {
        CursorHighlightPolicy.isEnabled(keyboard) && CursorHighlightPolicy.isEnabled(cursor)
    }

    // MARK: Combo parsing

    public struct Press: Equatable, Sendable {
        /// Keycap ids lit for this press (modifiers first).
        public var keys: [String]
        /// Human friendly pill label, e.g. "\u{2318} + \u{21E7} + T".
        public var label: String
        public init(keys: [String], label: String) { self.keys = keys; self.label = label }
    }

    static let modifierNames: [String: (ids: [String], symbol: String, order: Int)] = [
        "fn": (["fn"], "fn", -1),
        "ctrl": (["ctrl"], "\u{2303}", 0), "control": (["ctrl"], "\u{2303}", 0),
        "opt": (["opt"], "\u{2325}", 1), "option": (["opt"], "\u{2325}", 1), "alt": (["opt"], "\u{2325}", 1),
        "shift": (["lshift", "rshift"], "\u{21E7}", 2),
        "cmd": (["cmd", "rcmd"], "\u{2318}", 3), "command": (["cmd", "rcmd"], "\u{2318}", 3),
    ]

    static let keyNames: [String: (id: String?, symbol: String)] = [
        "return": ("return", "\u{23CE}"), "enter": ("return", "\u{23CE}"), "kpenter": ("return", "\u{23CE}"),
        "tab": ("tab", "\u{21E5}"), "space": ("space", "\u{2423}"),
        "delete": ("backspace", "\u{232B}"), "backspace": ("backspace", "\u{232B}"), "forwarddelete": ("backspace", "\u{2326}"),
        "esc": ("esc", "\u{238B}"), "escape": ("esc", "\u{238B}"),
        "left": ("left", "\u{2190}"), "right": ("right", "\u{2192}"), "up": ("up", "\u{2191}"), "down": ("down", "\u{2193}"),
        "capslock": ("capslock", "\u{21EA}"),
        "home": (nil, "\u{2196}"), "end": (nil, "\u{2198}"), "pageup": (nil, "\u{21DE}"), "pagedown": (nil, "\u{21DF}"),
        "-": ("minus", "-"), "=": ("equal", "="), "[": ("lbracket", "["), "]": ("rbracket", "]"),
        "\\": ("backslash", "\\"), ";": ("semicolon", ";"), "'": ("quote", "'"), ",": ("comma", ","),
        ".": ("period", "."), "/": ("slash", "/"),
    ]

    /// Maps one non-modifier key name to its keycap id (nil if the mini keyboard has no keycap) and pill symbol.
    static func mainKey(_ name: String) -> (id: String?, symbol: String) {
        if let k = keyNames[name] { return k }
        if name.count == 1, let c = name.first, c.isASCII {
            if c.isLetter { return (name, name.uppercased()) }
            if c.isNumber { return (name, name) }
        }
        if name.count >= 2, name.first == "f", let n = Int(name.dropFirst()), (1...12).contains(n) { return (nil, name.uppercased()) }
        return (nil, name.uppercased())
    }

    /// Parses an `xyzlcu key` combo such as "cmd+shift+t". Returns nil when the
    /// combo has no main key.
    public static func parseCombo(_ combo: String) -> Press? {
        let parts = combo.lowercased().split(separator: "+").map(String.init)
        guard !parts.isEmpty else { return nil }
        var mods: [(ids: [String], symbol: String, order: Int)] = []
        var main: (id: String?, symbol: String)? = nil
        for p in parts {
            if let m = modifierNames[p] {
                if !mods.contains(where: { $0.symbol == m.symbol }) { mods.append(m) }
            } else if main == nil {
                main = mainKey(p)
            }
        }
        guard let main else { return nil }
        mods.sort { $0.order < $1.order }
        var keys: [String] = []
        for m in mods { keys += m.ids }
        if let id = main.id { keys.append(id) }
        let label = (mods.map(\.symbol) + [main.symbol]).joined(separator: " + ")
        return Press(keys: keys, label: label)
    }

    /// Several combos in one `key` command become successive presses.
    public static func parseCombos(_ combos: [String]) -> (steps: [[String]], label: String) {
        let presses = combos.compactMap(parseCombo)
        return (presses.map(\.keys), truncateLabel(presses.map(\.label).joined(separator: "   ")))
    }

    // MARK: Typed text

    public static let maxTypeSteps = 24
    public static let maxLabelCharacters = 28

    static let shiftedSymbols: [Character: String] = [
        "!": "1", "@": "2", "#": "3", "$": "4", "%": "5", "^": "6", "&": "7", "*": "8", "(": "9", ")": "0",
        "_": "minus", "+": "equal", "{": "lbracket", "}": "rbracket", "|": "backslash", ":": "semicolon",
        "\"": "quote", "<": "comma", ">": "period", "?": "slash", "~": "grave",
    ]
    static let plainSymbols: [Character: String] = [
        "-": "minus", "=": "equal", "[": "lbracket", "]": "rbracket", "\\": "backslash", ";": "semicolon",
        "'": "quote", ",": "comma", ".": "period", "/": "slash",
    ]

    /// Keycaps for one typed character. Characters without a keycap (CJK,
    /// emoji, backtick, ...) map to an empty step, drawn as a soft pulse.
    public static func keysForCharacter(_ ch: Character) -> [String] {
        if ch == " " || ch == "\u{3000}" { return ["space"] }
        if ch == "\n" || ch == "\r" || ch == "\r\n" { return ["return"] }
        if ch == "\t" { return ["tab"] }
        if ch.isASCII, ch.isLetter, let lower = ch.lowercased().first {
            return ch.isUppercase ? ["lshift", String(lower)] : [String(lower)]
        }
        if ch.isASCII, ch.isNumber { return [String(ch)] }
        if let id = plainSymbols[ch] { return [id] }
        if let id = shiftedSymbols[ch] { return id == "grave" ? ["lshift"] : ["lshift", id] }
        return []
    }

    /// Sequence of keycap presses for a typed string, capped at `maxSteps`.
    /// Long strings are sampled evenly so the wave still sweeps the whole text.
    public static func typeSteps(_ text: String, maxSteps: Int = maxTypeSteps) -> [[String]] {
        let chars = Array(text)
        guard maxSteps > 0, !chars.isEmpty else { return [] }
        if chars.count <= maxSteps { return chars.map(keysForCharacter) }
        if maxSteps == 1 { return [keysForCharacter(chars[0])] }
        return (0..<maxSteps).map { i in
            let idx = Int((Double(i) * Double(chars.count - 1) / Double(maxSteps - 1)).rounded())
            return keysForCharacter(chars[min(chars.count - 1, idx)])
        }
    }

    /// Single-line preview of typed text: control characters stripped,
    /// whitespace runs collapsed, truncated to `maxCharacters` + "\u{2026}".
    public static func typeLabel(_ text: String, maxCharacters: Int = maxLabelCharacters) -> String {
        var cleaned = ""
        var lastSpace = false
        for s in text.unicodeScalars {
            if CharacterSet.newlines.contains(s) || CharacterSet.whitespaces.contains(s) {
                if !lastSpace && !cleaned.isEmpty { cleaned.append(" ") }
                lastSpace = true
            } else if CharacterSet.controlCharacters.contains(s) {
                continue
            } else {
                cleaned.unicodeScalars.append(s)
                lastSpace = false
            }
        }
        cleaned = cleaned.trimmingCharacters(in: .whitespaces)
        return truncateLabel(cleaned, maxCharacters: maxCharacters)
    }

    public static func truncateLabel(_ s: String, maxCharacters: Int = maxLabelCharacters) -> String {
        guard s.count > maxCharacters else { return s }
        return String(s.prefix(max(1, maxCharacters))) + "\u{2026}"
    }

    /// Estimated pill width for a label.
    public static func estimatedPillWidth(_ label: String) -> Double {
        var text = 0.0
        for s in label.unicodeScalars { text += s.value > 0x2E80 ? pillFontSize : pillFontSize * 0.66 }
        return min(pillMaxWidth, max(44, text + pillHorizontalPadding * 2))
    }

    // MARK: Timing

    public static let fadeInSeconds: Double = 0.10
    public static let fadeOutSeconds: Double = 0.30
    /// Visible hold after the animation ends (then fade out); ~1.1 s after the last key event.
    public static let holdSeconds: Double = 1.1
    /// How long one key press stays visibly down.
    public static let pressSeconds: Double = 0.16
    /// Gap between successive combos of one `key` command.
    public static let comboGap: Double = 0.26

    /// Total animation span for a typing wave (0.4 s ... 0.8 s).
    public static func waveSeconds(stepCount: Int) -> Double {
        if stepCount <= 1 { return pressSeconds }
        return min(0.8, max(0.4, 0.4 + Double(stepCount - 2) * 0.018))
    }

    /// Start time of step `index`.
    public static func stepStart(kind: Kind, index: Int, stepCount: Int) -> Double {
        if kind == .key { return Double(index) * comboGap }
        guard stepCount > 1 else { return 0 }
        return Double(index) * (waveSeconds(stepCount: stepCount) - pressSeconds) / Double(stepCount - 1)
    }

    /// When the last step has finished its press + release.
    public static func animationEnd(kind: Kind, stepCount: Int) -> Double {
        guard stepCount > 0 else { return 0 }
        return stepStart(kind: kind, index: stepCount - 1, stepCount: stepCount) + pressSeconds + 0.10
    }

    /// Press amount (0...1) of step `index` at `elapsed` seconds into the animation.
    public static func pressAmount(kind: Kind, index: Int, stepCount: Int, elapsed: Double) -> Double {
        guard stepCount > 0, index >= 0, index < stepCount else { return 0 }
        let t = elapsed - stepStart(kind: kind, index: index, stepCount: stepCount)
        if t < 0 { return 0 }
        if t < 0.035 { return t / 0.035 }
        if t < pressSeconds { return 1 }
        if t < pressSeconds + 0.10 { return 1 - (t - pressSeconds) / 0.10 }
        return 0
    }

    // MARK: Placement

    public struct Rect: Equatable, Sendable {
        public var x: Double, y: Double, w: Double, h: Double
        public init(x: Double, y: Double, w: Double, h: Double) { self.x = x; self.y = y; self.w = w; self.h = h }
        public func contains(_ px: Double, _ py: Double) -> Bool { px >= x && px < x + w && py >= y && py < y + h }
    }

    /// Index of the display containing the pointer. `displays` and the pointer are
    /// in Quartz global coordinates (top-left origin). Falls back to 0.
    public static func displayIndex(quartzX: Double, quartzY: Double, displays: [Rect]) -> Int {
        for (i, d) in displays.enumerated() where d.contains(quartzX, quartzY) { return i }
        return 0
    }

    /// AppKit origin of the panel at the bottom-center of a display given in
    /// AppKit global coordinates. Works for negative-X displays left of the primary.
    public static func bottomCenterOrigin(display: Rect, panelWidth: Double = panelWidth,
                                          bottomMargin: Double = bottomMargin) -> (x: Double, y: Double) {
        (display.x + (display.w - panelWidth) / 2, display.y + bottomMargin)
    }

    // MARK: Anchor placement (follow the input content)

    /// Gap between the anchor (caret / field) edge and the panel.
    public static let anchorGap: Double = 18
    /// Minimum distance between the panel and the visible display edges.
    public static let anchorMargin: Double = 12
    /// Focused-element frames larger than this (both dimensions) are treated as
    /// giant containers (browser window / web area) rather than a text field.
    public static let giantContainerWidth: Double = 600
    public static let giantContainerHeight: Double = 300
    /// Duration of the glide between two anchor positions.
    public static let glideSeconds: Double = 0.12

    public enum AnchorSource: String, Sendable { case caret, element, window, pointer }

    /// Converts a Quartz global rect (top-left origin at the primary display's
    /// top-left) to AppKit global coordinates (bottom-left origin).
    /// `primaryHeight` is the primary display height. Works for negative-X
    /// displays and displays with a different height.
    public static func appKitRect(quartz: Rect, primaryHeight: Double) -> Rect {
        Rect(x: quartz.x, y: primaryHeight - (quartz.y + quartz.h), w: quartz.w, h: quartz.h)
    }

    public static func isGiantContainer(width: Double, height: Double) -> Bool {
        width > giantContainerWidth && height > giantContainerHeight
    }

    /// Computes a compact virtual anchor near the lower-center of a target
    /// window (in Quartz global coordinates) so per-app keyboard clones anchor
    /// inside their own app's window when no text caret is focused.
    public static func windowAnchorRect(windowQuartz w: Rect) -> Rect? {
        guard [w.x, w.y, w.w, w.h].allSatisfy({ $0.isFinite }), w.w > 20, w.h > 20 else { return nil }
        return Rect(x: w.x + w.w / 2, y: w.y + w.h * 0.72, w: 1, h: 1)
    }

    /// Chooses the anchor when no caret bounds are available: the focused
    /// element's frame (unless it is a giant container), then the target app's
    /// window, then the pointer.
    public static func fallbackAnchor(elementQuartz: Rect?, windowQuartz: Rect?, pointerQuartz: (x: Double, y: Double)) -> (rect: Rect, source: AnchorSource) {
        if let e = elementQuartz, (e.w > 0 || e.h > 0), !isGiantContainer(width: e.w, height: e.h) {
            return (e, .element)
        }
        if let w = windowQuartz, let wa = windowAnchorRect(windowQuartz: w) {
            return (wa, .window)
        }
        let pointer = Rect(x: pointerQuartz.x, y: pointerQuartz.y, w: 1, h: 1)
        return (pointer, .pointer)
    }

    /// Backwards-compatible 2-argument overload (element -> pointer).
    public static func fallbackAnchor(elementQuartz: Rect?, pointerQuartz: (x: Double, y: Double)) -> (rect: Rect, source: AnchorSource) {
        fallbackAnchor(elementQuartz: elementQuartz, windowQuartz: nil, pointerQuartz: pointerQuartz)
    }

    /// True when a caret rect is usable: finite, not the degenerate zero rect at
    /// the origin, reasonable size, and intersecting at least one display.
    public static func caretBoundsUsable(_ r: Rect, displays: [Rect]) -> Bool {
        guard [r.x, r.y, r.w, r.h].allSatisfy({ $0.isFinite }) else { return false }
        if r.w <= 0 && r.h <= 0 { return false }
        if abs(r.x) < 0.5 && abs(r.y) < 0.5 && r.w < 0.5 { return false }
        if r.h > 400 || r.w > 4000 { return false }
        let probe = Rect(x: r.x, y: r.y, w: max(r.w, 1), h: max(r.h, 1))
        for d in displays {
            let ix = min(probe.x + probe.w, d.x + d.w) - max(probe.x, d.x)
            let iy = min(probe.y + probe.h, d.y + d.h) - max(probe.y, d.y)
            if ix > 0 && iy > 0 { return true }
        }
        return displays.isEmpty
    }

    /// Places the panel near an anchor (both in AppKit global coordinates):
    /// horizontally centered on the anchor, preferably below it with `gap`,
    /// flipped above when below would cross the bottom of the visible display,
    /// and clamped inside the visible display inset by `margin`.
    public static func anchorOrigin(anchorAppKit a: Rect, visibleDisplay v: Rect,
                                    panelWidth: Double = panelWidth, panelHeight: Double = panelHeight,
                                    gap: Double = anchorGap, margin: Double = anchorMargin)
        -> (x: Double, y: Double, above: Bool) {
        var x = a.x + a.w / 2 - panelWidth / 2
        let minX = v.x + margin, maxX = v.x + v.w - margin - panelWidth
        x = maxX >= minX ? min(max(x, minX), maxX) : v.x + (v.w - panelWidth) / 2

        let minY = v.y + margin, maxY = v.y + v.h - margin - panelHeight
        var y = a.y - gap - panelHeight
        var above = false
        if y < minY {
            let up = a.y + a.h + gap
            if up + panelHeight <= v.y + v.h - margin || up > y {
                y = up
                above = true
            }
        }
        y = maxY >= minY ? min(max(y, minY), maxY) : v.y + (v.h - panelHeight) / 2
        return (x, y, above)
    }

    /// Ease-out glide progress.
    public static func glideProgress(_ t: Double) -> Double {
        let c = min(1, max(0, t))
        return 1 - pow(1 - c, 3)
    }

    // MARK: Per-app keyboard clones (shared identity & palette with mouse clones)

    public typealias CloneIdentity = CursorHighlightPolicy.CloneIdentity
    public typealias ClonePalette = CursorHighlightPolicy.ClonePalette

    public static let defaultCloneKey = CursorHighlightPolicy.defaultCloneKey
    public static let defaultCloneHoldSeconds: Double = 5.0
    public static let minCloneHoldSeconds: Double = 1.0
    public static let maxCloneHoldSeconds: Double = 60.0

    public static let headerPillGap: Double = 8
    public static let appBadgeMinWidth: Double = 48
    public static let appBadgeMaxWidth: Double = 120

    public static func cloneIdentity(bundleId: String?, appName: String?, pid: Int32?) -> CloneIdentity {
        CursorHighlightPolicy.cloneIdentity(bundleId: bundleId, appName: appName, pid: pid)
    }

    public static func clonePalette(for cloneKey: String) -> ClonePalette {
        CursorHighlightPolicy.clonePalette(for: cloneKey)
    }

    /// Parses XYZLCU_KEYBOARD_CLONE_TTL, falling back to defaultCloneHoldSeconds
    /// and clamping to [minCloneHoldSeconds, maxCloneHoldSeconds].
    public static func cloneHoldSeconds(env: String?) -> Double {
        guard let raw = env?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty,
              let v = Double(raw), v.isFinite, v > 0 else {
            return defaultCloneHoldSeconds
        }
        return min(maxCloneHoldSeconds, max(minCloneHoldSeconds, v))
    }

    public static func effectiveHoldSeconds(isAppClone: Bool, env: String?) -> Double {
        isAppClone ? cloneHoldSeconds(env: env) : holdSeconds
    }

    /// Non-overlapping frames for the optional App Name Badge pill and the
    /// optional typed-text / combo pill in the header row above the chassis
    /// (panel view coordinates, origin bottom-left).
    public static func headerPillFrames(appBadgeDesiredWidth: Double?, labelDesiredWidth: Double?)
        -> (appBadge: Rect?, label: Rect?) {
        let c = chassisRect
        let y = c.y + c.h + pillGap
        let h = pillHeight
        let hasBadge = (appBadgeDesiredWidth ?? 0) > 0
        let hasLabel = (labelDesiredWidth ?? 0) > 0
        if !hasBadge && !hasLabel { return (nil, nil) }

        if hasBadge && !hasLabel {
            let bw = min(min(appBadgeMaxWidth, c.w), max(appBadgeMinWidth, appBadgeDesiredWidth!))
            let bx = c.x + (c.w - bw) / 2
            return (Rect(x: bx, y: y, w: bw, h: h), nil)
        }
        if !hasBadge && hasLabel {
            let lw = min(pillMaxWidth, max(44, labelDesiredWidth!))
            let lx = c.x + (c.w - lw) / 2
            return (nil, Rect(x: lx, y: y, w: lw, h: h))
        }

        let maxBadge = min(appBadgeMaxWidth, c.w - headerPillGap - 44)
        let bw = min(maxBadge, max(appBadgeMinWidth, appBadgeDesiredWidth!))
        let maxLabel = max(44, c.w - bw - headerPillGap)
        let lw = min(maxLabel, max(44, labelDesiredWidth!))
        let total = bw + headerPillGap + lw
        let startX = c.x + max(0, (c.w - total) / 2)
        return (
            Rect(x: startX, y: y, w: bw, h: h),
            Rect(x: startX + bw + headerPillGap, y: y, w: lw, h: h)
        )
    }

    /// Serializable state for a keyboard highlight (default or per-app clone).
    public struct State: Equatable, Sendable {
        public var seq: Int
        public var kind: Kind
        public var label: String
        public var steps: [[String]]
        public var x: Double
        public var y: Double
        public var ax: Double
        public var ay: Double
        public var aw: Double
        public var ah: Double
        public var anchorSource: String?
        public var cloneKey: String
        public var appLabel: String?

        public var isAppClone: Bool { cloneKey != CursorHighlightPolicy.defaultCloneKey }

        public init(seq: Int, kind: Kind, label: String, steps: [[String]],
                    x: Double, y: Double, ax: Double, ay: Double, aw: Double, ah: Double,
                    anchorSource: String? = nil,
                    cloneKey: String = CursorHighlightPolicy.defaultCloneKey,
                    appLabel: String? = nil) {
            self.seq = seq
            self.kind = kind
            self.label = label
            self.steps = steps
            self.x = x; self.y = y
            self.ax = ax; self.ay = ay; self.aw = aw; self.ah = ah
            self.anchorSource = anchorSource
            self.cloneKey = CursorHighlightPolicy.sanitizeCloneKey(cloneKey)
            self.appLabel = appLabel
        }

        public func encodeJSON() -> Data? {
            var o: [String: Any] = [
                "seq": seq,
                "kind": kind.rawValue,
                "label": label,
                "steps": steps,
                "x": x, "y": y,
                "ax": ax, "ay": ay, "aw": aw, "ah": ah
            ]
            if let anchorSource, !anchorSource.isEmpty { o["anchorSource"] = anchorSource }
            let key = CursorHighlightPolicy.sanitizeCloneKey(cloneKey)
            if key != CursorHighlightPolicy.defaultCloneKey {
                o["cloneKey"] = key
            }
            if let appLabel, !appLabel.isEmpty {
                o["appLabel"] = appLabel
            }
            return try? JSONSerialization.data(withJSONObject: o)
        }

        public static func decodeJSON(_ data: Data) -> State? {
            guard let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let seq = o["seq"] as? Int,
                  let kindRaw = o["kind"] as? String, let kind = Kind(rawValue: kindRaw),
                  let steps = o["steps"] as? [[String]],
                  let x = o["x"] as? Double, let y = o["y"] as? Double,
                  x.isFinite, y.isFinite else { return nil }
            var ax = x, ay = y, aw = 1.0, ah = 1.0
            if let rx = o["ax"] as? Double, let ry = o["ay"] as? Double,
               let rw = o["aw"] as? Double, let rh = o["ah"] as? Double,
               [rx, ry, rw, rh].allSatisfy({ $0.isFinite }), rw >= 0, rh >= 0 {
                ax = rx; ay = ry; aw = rw; ah = rh
            }
            let cloneKey = CursorHighlightPolicy.sanitizeCloneKey(o["cloneKey"] as? String)
            let rawLabel = (o["appLabel"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let appLabel = (rawLabel?.isEmpty == false) ? rawLabel : nil
            return State(seq: seq, kind: kind, label: (o["label"] as? String) ?? "", steps: steps,
                         x: x, y: y, ax: ax, ay: ay, aw: aw, ah: ah,
                         anchorSource: o["anchorSource"] as? String,
                         cloneKey: cloneKey, appLabel: appLabel)
        }
    }
}

public typealias KeyboardHighlightState = KeyboardHighlightPolicy.State
