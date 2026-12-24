import Foundation

/// Optional, opt-in browser DOM bridge policy. Chrome / Electron use a local
/// DevTools Protocol endpoint. Safari uses AppleScript JavaScript or WebDriver
/// only after an explicit enable. Named sessions stay AX-only for mutations.
public enum BrowserDOMPolicy {
    public static let schema = "xyzlcu-browser-dom-v1"
    public static let defaultCDPPorts = [9222, 9229, 9333]
    public static let chromeBundleIds: Set<String> = [
        "com.google.Chrome", "com.google.Chrome.canary", "com.microsoft.edgemac",
        "com.brave.Browser", "org.chromium.Chromium", "company.thebrowser.Browser",
    ]
    public static let safariBundleIds: Set<String> = [
        "com.apple.Safari", "com.apple.SafariTechnologyPreview",
    ]
    public static let electronHint = "electron"

    public enum Failure: String, Equatable, Error, Sendable {
        case unknownSubcommand = "DOM_UNKNOWN_SUBCOMMAND"
        case guideRefused = "GUIDE_REFUSES_MUTATION"
        case namedMutation = "NAMED_SESSION_DOM_MUTATION"
        case scopeDenied = "SESSION_SCOPE_APP_DENIED"
        case invalidPort = "DOM_INVALID_CDP_PORT"
        case remoteHost = "DOM_CDP_HOST_NOT_LOOPBACK"
        case safariDisabled = "DOM_SAFARI_JS_DISABLED"
        case evalDisabled = "DOM_EVAL_REQUIRES_ALLOW"
        case missingSelector = "DOM_SELECTOR_REQUIRED"
        case missingText = "DOM_TEXT_REQUIRED"
        case missingExpression = "DOM_EXPRESSION_REQUIRED"
        case endpointMissing = "DOM_ENDPOINT_UNAVAILABLE"
    }

    public enum Subcommand: String, Equatable, Sendable, CaseIterable {
        case status, query, text, click, type, eval
        public var readOnly: Bool {
            switch self {
            case .status, .query, .text: return true
            case .click, .type, .eval: return false
            }
        }
    }

    public enum Browser: String, Equatable, Sendable {
        case chrome, safari, electron, unknown
    }

    public static func parseSubcommand(_ raw: String?) -> Result<Subcommand, Failure> {
        guard let raw, let value = Subcommand(rawValue: raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) else {
            return .failure(.unknownSubcommand)
        }
        return .success(value)
    }

    public static func parsePort(_ raw: String?) -> Result<Int?, Failure> {
        guard let raw, !raw.isEmpty else { return .success(nil) }
        guard let port = Int(raw), (1...65535).contains(port) else { return .failure(.invalidPort) }
        return .success(port)
    }

    public static func isLoopbackHost(_ host: String) -> Bool {
        let value = host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return value == "127.0.0.1" || value == "localhost" || value == "::1" || value == "[::1]"
    }

    public static func discoverPorts(explicit: Int?) -> [Int] {
        if let explicit { return [explicit] }
        return defaultCDPPorts
    }

    public static func classify(bundleId: String?, appName: String?) -> Browser {
        if let bundleId, safariBundleIds.contains(bundleId) { return .safari }
        if let bundleId, chromeBundleIds.contains(bundleId) { return .chrome }
        let name = (appName ?? "").lowercased()
        if name.contains("safari") { return .safari }
        if name.contains("chrome") || name.contains("chromium") || name.contains("edge") || name.contains("brave") {
            return .chrome
        }
        if name.contains(electronHint) { return .electron }
        return .unknown
    }

    public static func admit(subcommand: Subcommand, guideMode: Bool, namedSession: Bool,
                             safariEnabled: Bool, allowEval: Bool, browser: Browser,
                             bundleId: String?, allowedBundleIds: [String]) -> Result<Void, Failure> {
        if guideMode && !subcommand.readOnly { return .failure(.guideRefused) }
        if namedSession && !subcommand.readOnly { return .failure(.namedMutation) }
        if !allowedBundleIds.isEmpty {
            guard let bundleId, allowedBundleIds.contains(bundleId) else { return .failure(.scopeDenied) }
        }
        if browser == .safari && !safariEnabled { return .failure(.safariDisabled) }
        if subcommand == .eval && !allowEval { return .failure(.evalDisabled) }
        return .success(())
    }

    public static func requireSelector(_ selector: String?, subcommand: Subcommand) -> Result<String, Failure> {
        switch subcommand {
        case .status:
            return .success(selector ?? "")
        case .query, .text, .click, .type:
            guard let selector, !selector.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return .failure(.missingSelector)
            }
            return .success(selector)
        case .eval:
            return .success(selector ?? "")
        }
    }

    public static func safariEnabled(flag: Bool, env: String?) -> Bool {
        if flag { return true }
        guard let raw = env?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else { return false }
        return ["1", "true", "on", "yes"].contains(raw)
    }

    public static func receipt(subcommand: Subcommand, browser: Browser, port: Int?,
                               guideMode: Bool, namedSession: Bool) -> [String: Any] {
        [
            "schema": schema,
            "subcommand": subcommand.rawValue,
            "readOnly": subcommand.readOnly,
            "browser": browser.rawValue,
            "cdpPort": port ?? 0,
            "guideMode": guideMode,
            "namedSession": namedSession,
            "loopbackOnly": true,
        ]
    }
}
