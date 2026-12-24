import Foundation

/// Non-foreground background key / click / scroll admission, AX action
/// selection, and the opt-in Dock-unminimize restore plan. Pure decisions
/// only; AX walks and PID event delivery live in the command implementation.
public enum BackgroundControlPolicy {
    public static let schema = "xyzlcu-background-control-v1"

    public enum Failure: String, Equatable, Error, Sendable {
        case missingTarget = "BACKGROUND_TARGET_REQUIRED"
        case minimized = "BACKGROUND_WINDOW_MINIMIZED"
        case unminimizeRequired = "BACKGROUND_UNMINIMIZE_REQUIRED"
        case actionUnavailable = "BACKGROUND_ACTION_UNAVAILABLE"
        case namedPIDRefused = "NAMED_SESSION_PID_REFUSED"
        case selectorAmbiguous = "BACKGROUND_SELECTOR_AMBIGUOUS"
        case restoreFailed = "BACKGROUND_UNMINIMIZE_FAILED"
        case reminimizeFailed = "BACKGROUND_REMINIMIZE_FAILED"
        case hidRefused = "BACKGROUND_HID_REFUSED"
        case namedAXOnly = "NAMED_SESSION_AX_ONLY"
    }

    public enum Command: String, Equatable, Sendable {
        case key, click, scroll, type
    }

    public enum ClickAction: String, Equatable, Sendable {
        case press = "AXPress"
        case showMenu = "AXShowMenu"
        case confirm = "AXConfirm"
        case unavailable
    }

    public enum ScrollRoute: String, Equatable, Sendable {
        case axScrollbar = "ax-scrollbar"
        case pidWheel = "pid-scroll"
        case refused
    }

    public struct Selector: Equatable, Sendable {
        public var role: String?
        public var title: String?
        public var identifier: String?
        public var contains: Bool
        public var ref: String?
        public init(role: String? = nil, title: String? = nil, identifier: String? = nil,
                    contains: Bool = false, ref: String? = nil) {
            self.role = role
            self.title = title
            self.identifier = identifier
            self.contains = contains
            self.ref = ref
        }
        public var isEmpty: Bool {
            (role ?? "").isEmpty && (title ?? "").isEmpty && (identifier ?? "").isEmpty && (ref ?? "").isEmpty
        }
    }

    public struct RestorePlan: Equatable, Sendable {
        public var minimized: Bool
        public var restoreRequested: Bool
        public var needsRestore: Bool
        public var reMinimizeAfter: Bool
        public init(minimized: Bool, restoreRequested: Bool, needsRestore: Bool, reMinimizeAfter: Bool) {
            self.minimized = minimized
            self.restoreRequested = restoreRequested
            self.needsRestore = needsRestore
            self.reMinimizeAfter = reMinimizeAfter
        }
    }

    /// Dock-minimized windows stay refused unless `--unminimize-restore` is set.
    public static func planRestore(minimized: Bool, restoreRequested: Bool) -> Result<RestorePlan, Failure> {
        if !minimized {
            return .success(RestorePlan(minimized: false, restoreRequested: restoreRequested,
                                        needsRestore: false, reMinimizeAfter: false))
        }
        if !restoreRequested { return .failure(.minimized) }
        return .success(RestorePlan(minimized: true, restoreRequested: true,
                                    needsRestore: true, reMinimizeAfter: true))
    }

    public static func admitTarget(hasApp: Bool, hasPID: Bool, hasWindowID: Bool, hasLock: Bool) -> Result<Void, Failure> {
        (hasApp || hasPID || hasWindowID || hasLock) ? .success(()) : .failure(.missingTarget)
    }

    public static func clickAction(right: Bool, confirm: Bool, actions: [String]) -> ClickAction {
        let set = Set(actions)
        if right { return set.contains("AXShowMenu") ? .showMenu : .unavailable }
        if confirm { return set.contains("AXConfirm") ? .confirm : (set.contains("AXPress") ? .press : .unavailable) }
        if set.contains("AXPress") { return .press }
        if set.contains("AXConfirm") { return .confirm }
        return .unavailable
    }

    /// Named sessions never receive PID / HID fallback. Background auto order
    /// is AX then PID. `--via pid` is refused for named sessions.
    public static func admitRoute(via: String, namedSession: Bool, background: Bool) -> Result<[String], Failure> {
        let route = via.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if namedSession {
            if ["pid", "hid", "events", "paste"].contains(route) { return .failure(.namedPIDRefused) }
            return .success(["ax"])
        }
        if ["hid", "events"].contains(route) {
            return background ? .failure(.hidRefused) : .success(["hid"])
        }
        if route == "ax" { return .success(["ax"]) }
        if route == "pid" { return .success(["pid"]) }
        if route == "menu" { return .success(["menu"]) }
        if background { return .success(["ax", "pid"]) }
        return .success(["hid"])
    }

    public static func scrollRoute(axWritable: Bool, namedSession: Bool, via: String) -> ScrollRoute {
        let route = via.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if namedSession {
            return axWritable ? .axScrollbar : .refused
        }
        if route == "ax" { return axWritable ? .axScrollbar : .refused }
        if route == "pid" { return .pidWheel }
        if axWritable { return .axScrollbar }
        return .pidWheel
    }

    public static func uniqueMatchCount(_ count: Int) -> Result<Void, Failure> {
        count == 1 ? .success(()) : .failure(count == 0 ? .actionUnavailable : .selectorAmbiguous)
    }

    public static func receipt(command: Command, background: Bool, namedSession: Bool,
                               restore: RestorePlan, route: [String]) -> [String: Any] {
        [
            "schema": schema,
            "command": command.rawValue,
            "background": background,
            "namedSession": namedSession,
            "minimized": restore.minimized,
            "unminimizeRestore": restore.restoreRequested,
            "needsRestore": restore.needsRestore,
            "reMinimizeAfter": restore.reMinimizeAfter,
            "routes": route,
            "stealsForeground": false,
            "movesCursor": false,
        ]
    }
}
