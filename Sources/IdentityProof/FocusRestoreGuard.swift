import Foundation

/// Focus-session availability for Dock-minimized windows. Default policy still
/// requires an on-screen window. `--unminimize-restore` may admit a minimized
/// window that still exists so the command can restore, act, and re-minimize.
public enum FocusRestoreGuard {
    public static let schema = "xyzlcu-focus-restore-guard-v1"

    public enum Decision: String, Equatable, Sendable {
        case available
        case restoreThenAct
        case unavailable
    }

    public struct WindowSample: Equatable, Sendable {
        public var exists: Bool
        public var ownerMatches: Bool
        public var processBirthMatches: Bool
        public var layerZero: Bool
        public var onscreen: Bool
        public var minimized: Bool
        public var emptyBounds: Bool
        public init(exists: Bool, ownerMatches: Bool, processBirthMatches: Bool, layerZero: Bool,
                    onscreen: Bool, minimized: Bool, emptyBounds: Bool) {
            self.exists = exists
            self.ownerMatches = ownerMatches
            self.processBirthMatches = processBirthMatches
            self.layerZero = layerZero
            self.onscreen = onscreen
            self.minimized = minimized
            self.emptyBounds = emptyBounds
        }
    }

    /// Identity must still match. Off-screen is allowed only when restore was
    /// explicitly requested and the window is Dock-minimized (or otherwise
    /// off-screen solely because it is minimized).
    public static func decide(sample: WindowSample, restoreRequested: Bool) -> Decision {
        guard sample.exists, sample.ownerMatches, sample.processBirthMatches,
              sample.layerZero, !sample.emptyBounds else {
            return .unavailable
        }
        if sample.onscreen && !sample.minimized { return .available }
        if restoreRequested && (sample.minimized || !sample.onscreen) { return .restoreThenAct }
        return .unavailable
    }

    public static func admitsAction(sample: WindowSample, restoreRequested: Bool) -> Bool {
        decide(sample: sample, restoreRequested: restoreRequested) != .unavailable
    }
}
