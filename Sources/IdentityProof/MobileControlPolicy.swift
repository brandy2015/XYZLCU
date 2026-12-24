import Foundation

/// Unified iOS Simulator (`xcrun simctl`) and Android (`adb`) command builders
/// and safety gates. Runtime execution lives outside this module so Linux can
/// unit-test every argument list and refusal.
public enum MobileControlPolicy {
    public static let schema = "xyzlcu-mobile-control-v1"

    public enum Failure: String, Equatable, Error, Sendable {
        case unknownSubcommand = "MOBILE_UNKNOWN_SUBCOMMAND"
        case unknownPlatform = "MOBILE_UNKNOWN_PLATFORM"
        case missingDevice = "MOBILE_DEVICE_REQUIRED"
        case invalidDevice = "MOBILE_INVALID_DEVICE"
        case invalidCoordinate = "MOBILE_INVALID_COORDINATE"
        case missingText = "MOBILE_TEXT_REQUIRED"
        case missingKey = "MOBILE_KEY_REQUIRED"
        case missingURL = "MOBILE_URL_REQUIRED"
        case missingApp = "MOBILE_APP_REQUIRED"
        case guideRefused = "GUIDE_REFUSES_MUTATION"
        case namedRefused = "NAMED_SESSION_MOBILE_REFUSED"
        case iosInputUnavailable = "MOBILE_IOS_INPUT_UNAVAILABLE"
        case toolMissing = "MOBILE_TOOL_MISSING"
        case invalidDuration = "MOBILE_INVALID_DURATION"
    }

    public enum Platform: String, Equatable, Sendable {
        case ios, android
    }

    public enum Subcommand: String, Equatable, Sendable, CaseIterable {
        case devices, screenshot, tap, swipe, type, key, openURL = "open-url", launch
        public var readOnly: Bool {
            switch self {
            case .devices, .screenshot: return true
            default: return false
            }
        }
    }

    public struct Invocation: Equatable, Sendable {
        public var executable: String
        public var arguments: [String]
        public var platform: Platform
        public var subcommand: Subcommand
        public init(executable: String, arguments: [String], platform: Platform, subcommand: Subcommand) {
            self.executable = executable
            self.arguments = arguments
            self.platform = platform
            self.subcommand = subcommand
        }
        public var argv: [String] { [executable] + arguments }
    }

    public static func parseSubcommand(_ raw: String?) -> Result<Subcommand, Failure> {
        guard let raw else { return .failure(.unknownSubcommand) }
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if value == "openurl" || value == "open-url" { return .success(.openURL) }
        guard let command = Subcommand(rawValue: value) else { return .failure(.unknownSubcommand) }
        return .success(command)
    }

    public static func parsePlatform(_ raw: String?) -> Result<Platform?, Failure> {
        guard let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .success(nil)
        }
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if ["ios", "iphone", "simulator", "simctl"].contains(value) { return .success(.ios) }
        if ["android", "adb"].contains(value) { return .success(.android) }
        return .failure(.unknownPlatform)
    }

    public static func looksLikeDeviceId(_ raw: String) -> Bool {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...128).contains(value.utf8.count) else { return false }
        return value.utf8.allSatisfy { b in
            (b >= 0x41 && b <= 0x5A) || (b >= 0x61 && b <= 0x7A) || (b >= 0x30 && b <= 0x39)
                || b == 0x2D || b == 0x5F || b == 0x2E || b == 0x3A
        }
    }

    public static func admit(subcommand: Subcommand, guideMode: Bool, namedSession: Bool) -> Result<Void, Failure> {
        if namedSession { return .failure(.namedRefused) }
        if guideMode && !subcommand.readOnly { return .failure(.guideRefused) }
        return .success(())
    }

    public static func resolveDevice(explicit: String?, platform: Platform) -> Result<String, Failure> {
        if let explicit, !explicit.isEmpty {
            return looksLikeDeviceId(explicit) ? .success(explicit) : .failure(.invalidDevice)
        }
        return .success(platform == .ios ? "booted" : "")
    }

    public static func finiteCoordinate(_ raw: String?) -> Result<Double, Failure> {
        guard let raw, let value = Double(raw), value.isFinite else { return .failure(.invalidCoordinate) }
        return .success(value)
    }

    /// Build the exact argv for a mobile operation. iOS tap/swipe/type/key have
    /// no public simctl HID verb; those return `.iosInputUnavailable` unless
    /// `idbEnabled` is true, in which case the builder emits `idb ui …`.
    public static func build(platform: Platform, subcommand: Subcommand, device: String?,
                             x: Double? = nil, y: Double? = nil, x2: Double? = nil, y2: Double? = nil,
                             durationMs: Int? = nil, text: String? = nil, key: String? = nil,
                             url: String? = nil, app: String? = nil, output: String? = nil,
                             idbEnabled: Bool = false) -> Result<Invocation, Failure> {
        switch resolveDevice(explicit: device, platform: platform) {
        case .failure(let error): return .failure(error)
        case .success(let resolved):
            switch subcommand {
            case .devices:
                if platform == .ios {
                    return .success(Invocation(executable: "xcrun", arguments: ["simctl", "list", "devices", "--json"],
                                               platform: platform, subcommand: subcommand))
                }
                return .success(Invocation(executable: "adb", arguments: ["devices", "-l"],
                                           platform: platform, subcommand: subcommand))
            case .screenshot:
                let path = output ?? "-"
                if platform == .ios {
                    return .success(Invocation(executable: "xcrun",
                                               arguments: ["simctl", "io", resolved, "screenshot", path],
                                               platform: platform, subcommand: subcommand))
                }
                var args = androidPrefix(resolved)
                args += ["exec-out", "screencap", "-p"]
                return .success(Invocation(executable: "adb", arguments: args, platform: platform, subcommand: subcommand))
            case .tap:
                guard let x, let y, x.isFinite, y.isFinite else { return .failure(.invalidCoordinate) }
                if platform == .android {
                    var args = androidPrefix(resolved)
                    args += ["shell", "input", "tap", format(x), format(y)]
                    return .success(Invocation(executable: "adb", arguments: args, platform: platform, subcommand: subcommand))
                }
                guard idbEnabled else { return .failure(.iosInputUnavailable) }
                return .success(Invocation(executable: "idb",
                                           arguments: ["ui", "tap", "--udid", resolved, format(x), format(y)],
                                           platform: platform, subcommand: subcommand))
            case .swipe:
                guard let x, let y, let x2, let y2, [x, y, x2, y2].allSatisfy(\.isFinite) else {
                    return .failure(.invalidCoordinate)
                }
                let duration = durationMs ?? 300
                guard (1...10_000).contains(duration) else { return .failure(.invalidDuration) }
                if platform == .android {
                    var args = androidPrefix(resolved)
                    args += ["shell", "input", "swipe", format(x), format(y), format(x2), format(y2), String(duration)]
                    return .success(Invocation(executable: "adb", arguments: args, platform: platform, subcommand: subcommand))
                }
                guard idbEnabled else { return .failure(.iosInputUnavailable) }
                return .success(Invocation(executable: "idb",
                                           arguments: ["ui", "swipe", "--udid", resolved, format(x), format(y), format(x2), format(y2)],
                                           platform: platform, subcommand: subcommand))
            case .type:
                guard let text, !text.isEmpty else { return .failure(.missingText) }
                if platform == .android {
                    var args = androidPrefix(resolved)
                    args += ["shell", "input", "text", escapeAndroidText(text)]
                    return .success(Invocation(executable: "adb", arguments: args, platform: platform, subcommand: subcommand))
                }
                guard idbEnabled else { return .failure(.iosInputUnavailable) }
                return .success(Invocation(executable: "idb", arguments: ["ui", "text", "--udid", resolved, text],
                                           platform: platform, subcommand: subcommand))
            case .key:
                guard let key, looksLikeKey(key) else { return .failure(.missingKey) }
                if platform == .android {
                    var args = androidPrefix(resolved)
                    args += ["shell", "input", "keyevent", androidKey(key)]
                    return .success(Invocation(executable: "adb", arguments: args, platform: platform, subcommand: subcommand))
                }
                guard idbEnabled else { return .failure(.iosInputUnavailable) }
                return .success(Invocation(executable: "idb", arguments: ["ui", "key", "--udid", resolved, key],
                                           platform: platform, subcommand: subcommand))
            case .openURL:
                guard let url, looksLikeURL(url) else { return .failure(.missingURL) }
                if platform == .ios {
                    return .success(Invocation(executable: "xcrun", arguments: ["simctl", "openurl", resolved, url],
                                               platform: platform, subcommand: subcommand))
                }
                var args = androidPrefix(resolved)
                args += ["shell", "am", "start", "-a", "android.intent.action.VIEW", "-d", url]
                return .success(Invocation(executable: "adb", arguments: args, platform: platform, subcommand: subcommand))
            case .launch:
                guard let app, looksLikeAppId(app) else { return .failure(.missingApp) }
                if platform == .ios {
                    return .success(Invocation(executable: "xcrun", arguments: ["simctl", "launch", resolved, app],
                                               platform: platform, subcommand: subcommand))
                }
                var args = androidPrefix(resolved)
                args += ["shell", "monkey", "-p", app, "-c", "android.intent.category.LAUNCHER", "1"]
                return .success(Invocation(executable: "adb", arguments: args, platform: platform, subcommand: subcommand))
            }
        }
    }

    public static func androidPrefix(_ serial: String) -> [String] {
        serial.isEmpty ? [] : ["-s", serial]
    }

    public static func escapeAndroidText(_ text: String) -> String {
        text.replacingOccurrences(of: " ", with: "%s")
            .replacingOccurrences(of: "'", with: "\\'")
    }

    public static func looksLikeKey(_ raw: String) -> Bool {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...32).contains(value.utf8.count) else { return false }
        return value.utf8.allSatisfy { b in
            (b >= 0x41 && b <= 0x5A) || (b >= 0x61 && b <= 0x7A) || (b >= 0x30 && b <= 0x39)
                || b == 0x5F || b == 0x2D
        }
    }

    public static func androidKey(_ raw: String) -> String {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if value.hasPrefix("KEYCODE_") { return value }
        let aliases = [
            "ENTER": "KEYCODE_ENTER", "RETURN": "KEYCODE_ENTER", "TAB": "KEYCODE_TAB",
            "ESC": "KEYCODE_ESCAPE", "ESCAPE": "KEYCODE_ESCAPE", "HOME": "KEYCODE_HOME",
            "BACK": "KEYCODE_BACK", "DEL": "KEYCODE_DEL", "DELETE": "KEYCODE_DEL",
            "SPACE": "KEYCODE_SPACE",
        ]
        return aliases[value] ?? "KEYCODE_\(value)"
    }

    public static func looksLikeURL(_ raw: String) -> Bool {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.utf8.count <= 2048, let scheme = value.split(separator: ":").first else { return false }
        return ["http", "https", "xyzlcu"].contains(scheme.lowercased()) && value.contains("://")
    }

    public static func looksLikeAppId(_ raw: String) -> Bool {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...255).contains(value.utf8.count), value.contains(".") else { return false }
        return value.utf8.allSatisfy { b in
            (b >= 0x41 && b <= 0x5A) || (b >= 0x61 && b <= 0x7A) || (b >= 0x30 && b <= 0x39)
                || b == 0x2E || b == 0x2D || b == 0x5F
        }
    }

    static func format(_ value: Double) -> String {
        if value.rounded() == value { return String(Int(value)) }
        return String(value)
    }

    public static func receipt(_ invocation: Invocation, guideMode: Bool) -> [String: Any] {
        [
            "schema": schema,
            "platform": invocation.platform.rawValue,
            "subcommand": invocation.subcommand.rawValue,
            "argv": invocation.argv,
            "readOnly": invocation.subcommand.readOnly,
            "guideMode": guideMode,
        ]
    }
}
