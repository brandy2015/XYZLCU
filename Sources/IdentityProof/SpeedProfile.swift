import Foundation

/// Input-timing speed profiles selected with `--speed normal|fast|turbo|instant|hyper`, `XYZLCU_SPEED`,
/// or the speed switch in the XYZLCU Agent control center.
///
/// A profile only supplies the *defaults* for one command. Explicit `--delay` /
/// `XYZLCU_DELAY` and `--hold` / `XYZLCU_CLICK_HOLD` still override their own values.
/// `replay --speed N` keeps its numeric playback multiplier.
///
/// `hyper` is the machine-speed reflex tier above `instant`: zero artificial
/// waits, coalesced type/key chunks, and no blocking overlay animation.
public enum SpeedProfile: String, CaseIterable, Equatable, Sendable {
    case normal, fast, turbo, instant, hyper

    public static let defaultProfile: SpeedProfile = .normal
    public static let names = "normal, fast, turbo, instant, hyper"

    /// Wait after moving the pointer onto the target, before pressing.
    public var hoverDelayMs: Int {
        switch self {
        case .normal: return 75
        case .fast: return 15
        case .turbo: return 5
        case .instant, .hyper: return 0
        }
    }
    /// Default mouse button hold (overridable by --hold / XYZLCU_CLICK_HOLD).
    public var clickHoldMs: Int {
        switch self {
        case .normal: return 60
        case .fast: return 20
        case .turbo: return 10
        case .instant: return 1
        case .hyper: return 0
        }
    }
    /// Default key hold (overridable by --hold).
    public var keyHoldMs: Int {
        switch self {
        case .normal: return 30
        case .fast: return 10
        case .turbo: return 5
        case .instant: return 1
        case .hyper: return 0
        }
    }
    /// Gap between the two clicks of a double click (never below the step delay).
    public var doubleClickGapMs: Int {
        switch self {
        case .normal: return 40
        case .fast: return 25
        case .turbo: return 15
        case .instant: return 3
        case .hyper: return 0
        }
    }
    /// Default delay between input events (overridable by --delay / XYZLCU_DELAY).
    public var stepDelayMs: Int {
        switch self {
        case .normal: return 2
        case .fast: return 1
        case .turbo, .instant, .hyper: return 0
        }
    }
    /// Delay between drag steps (move, press, each interpolated drag point).
    /// An explicit --delay / XYZLCU_DELAY larger than this still wins (see dragStepDelay).
    public var dragStepDelayMs: Int {
        switch self {
        case .normal: return 8
        case .fast: return 5
        case .turbo: return 3
        case .instant, .hyper: return 0
        }
    }
    /// Multiplier applied to the cursor highlight travel animation.
    public var highlightTravelScale: Double {
        switch self {
        case .normal: return 1.0
        case .fast: return 0.4
        case .turbo: return 0.25
        case .instant: return 0.05
        case .hyper: return 0
        }
    }
    /// Lower / upper bounds of the highlight travel animation, in seconds.
    public var highlightTravelBounds: (min: Double, max: Double) {
        switch self {
        case .normal: return (0.18, 0.60)
        case .fast: return (0.08, 0.22)
        case .turbo: return (0.05, 0.12)
        case .instant: return (0.008, 0.02)
        case .hyper: return (0, 0)
        }
    }

    /// Hyper skips visual overlay helpers so dispatch never waits on animation.
    public var skipsOverlayAnimation: Bool { self == .hyper }

    /// Hyper coalesces Unicode type chunks and consecutive keys.
    public var coalescesInput: Bool { self == .hyper }

    /// UTF-16 units posted in one type event.
    public var typeChunkUTF16: Int { coalescesInput ? 64 : 20 }

    /// Case-insensitive profile name; nil for anything else (including numbers).
    public static func parse(_ raw: String?) -> SpeedProfile? {
        guard let raw else { return nil }
        return SpeedProfile(rawValue: raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    /// True when the value is a plain number, e.g. the replay playback multiplier.
    public static func isNumeric(_ raw: String) -> Bool {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return !t.isEmpty && Double(t) != nil
    }

    public enum OptionDisposition: Equatable {
        /// A named profile: consume it as the global speed setting.
        case profile(SpeedProfile)
        /// A number on `replay`: leave it for the replay command.
        case replayMultiplier
        /// Anything else: reject with a clear message.
        case invalid
    }

    public static func disposition(of raw: String, commandIsReplay: Bool) -> OptionDisposition {
        if let p = parse(raw) { return .profile(p) }
        if commandIsReplay && isNumeric(raw) { return .replayMultiplier }
        return .invalid
    }

    public static func invalidMessage(_ raw: String) -> String {
        "--speed \(raw): 速度档位只能是 \(names)（replay --speed N 仍可用数字倍率）"
    }

    /// CLI profile > profile inherited from the enclosing batch > XYZLCU_SPEED >
    /// Agent control center UI setting > normal.
    /// Returns nil when XYZLCU_SPEED is set to an unknown, non-empty value.
    /// `ui` is the `speed` field of the shared agent-control record (nil when absent or unknown).
    public static func resolve(cli: SpeedProfile?, inherited: SpeedProfile?, env: String?, ui: SpeedProfile? = nil) -> SpeedProfile? {
        if let cli { return cli }
        if let inherited { return inherited }
        if let env, !env.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return parse(env) }
        if let ui { return ui }
        return .normal
    }

    /// Profile stored as the 11th field of the highlight state file; older files omit it.
    public static func parseStateField(_ raw: String?) -> SpeedProfile { parse(raw) ?? .normal }

    public struct Timing: Equatable {
        public var profile: SpeedProfile
        public var hoverDelayMs: Int
        public var clickHoldMs: Int
        public var keyHoldMs: Int
        public var doubleClickGapMs: Int
        public var stepDelayMs: Int
    }

    /// Resolve the timing for one command.
    /// - explicitDelay: `--delay` on the command, else the enclosing batch's `--delay`, else `XYZLCU_DELAY`.
    /// - explicitEnvHold: `XYZLCU_CLICK_HOLD` when it parses as an integer (affects the click hold only, as before).
    /// - explicitHold: `--hold` (affects click and key hold).
    public static func timing(profile: SpeedProfile, explicitDelay: Int?, explicitEnvHold: Int?, explicitHold: Int?) -> Timing {
        var clickHold = profile.clickHoldMs
        var keyHold = profile.keyHoldMs
        if let h = explicitEnvHold { clickHold = min(60_000, max(0, h)) }
        if let h = explicitHold { clickHold = h; keyHold = h }
        return Timing(profile: profile, hoverDelayMs: profile.hoverDelayMs, clickHoldMs: clickHold,
                      keyHoldMs: keyHold, doubleClickGapMs: profile.doubleClickGapMs,
                      stepDelayMs: explicitDelay ?? profile.stepDelayMs)
    }

    /// Drag step delay for the active profile. Previously `max(stepDelay, 8)`; with the
    /// normal profile's drag delay of 8 this is unchanged unless an explicit --delay /
    /// XYZLCU_DELAY (which sets stepDelay) asks for more.
    public static func dragStepDelay(profile: SpeedProfile, stepDelay: Int) -> Int {
        max(stepDelay, profile.dragStepDelayMs)
    }
}
