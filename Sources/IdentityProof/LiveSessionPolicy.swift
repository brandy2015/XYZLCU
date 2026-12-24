import Foundation

/// Live multimodal session guards: duration, abort, and sensitive actions.
/// Secrets are never stored here; callers read API keys from the environment.
public enum LiveSessionPolicy {
    public static let schema = "xyzlcu-live-session-v1"
    public static let defaultMaxDurationSec = 120.0
    public static let minMaxDurationSec = 5.0
    public static let maxMaxDurationSec = 1_800.0
    public static let defaultMouseAbortPx = 30.0

    public enum Provider: String, Equatable, Sendable, CaseIterable {
        case openai
        case gemini
    }

    public enum AbortReason: String, Equatable, Sendable {
        case mouseMoved = "LIVE_MOUSE_ABORT"
        case doubleEscape = "LIVE_DOUBLE_ESCAPE"
        case duration = "LIVE_DURATION_EXPIRED"
        case userStop = "LIVE_USER_STOP"
        case sensitiveRefused = "LIVE_SENSITIVE_REFUSED"
    }

    public enum Failure: String, Equatable, Error, Sendable {
        case invalidProvider = "LIVE_INVALID_PROVIDER"
        case missingAPIKey = "LIVE_MISSING_API_KEY"
        case invalidDuration = "LIVE_INVALID_DURATION"
        case invalidFPS = "LIVE_INVALID_FPS"
        case invalidQuality = "LIVE_INVALID_QUALITY"
    }

    public struct Config: Equatable, Sendable {
        public var provider: Provider
        public var fps: Double
        public var quality: Double
        public var maxDurationSec: Double
        public var confirmSensitive: Bool
        public var audio: Bool
        public var windowId: Int?
        public var app: String?

        public init(provider: Provider, fps: Double = LiveStreamPolicy.defaultFPS,
                    quality: Double = LiveStreamPolicy.defaultQuality,
                    maxDurationSec: Double = defaultMaxDurationSec,
                    confirmSensitive: Bool = true, audio: Bool = false,
                    windowId: Int? = nil, app: String? = nil) {
            self.provider = provider
            self.fps = fps
            self.quality = quality
            self.maxDurationSec = maxDurationSec
            self.confirmSensitive = confirmSensitive
            self.audio = audio
            self.windowId = windowId
            self.app = app
        }
    }

    public static func parseProvider(_ raw: String?) -> Result<Provider, Failure> {
        let value = (raw ?? "openai").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let provider = Provider(rawValue: value) else { return .failure(.invalidProvider) }
        return .success(provider)
    }

    /// Environment variable that must hold the provider API key. Never returns the secret.
    public static func apiKeyVariable(for provider: Provider) -> String {
        switch provider {
        case .openai: return "OPENAI_API_KEY"
        case .gemini: return "GEMINI_API_KEY"
        }
    }

    public static func hasAPIKey(provider: Provider, environment: [String: String]) -> Bool {
        let key = environment[apiKeyVariable(for: provider)]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return !key.isEmpty
    }

    public static func parseDuration(_ raw: String?) -> Result<Double, Failure> {
        guard let raw, !raw.isEmpty else { return .success(defaultMaxDurationSec) }
        guard let value = Double(raw), value.isFinite,
              value >= minMaxDurationSec, value <= maxMaxDurationSec else {
            return .failure(.invalidDuration)
        }
        return .success(value)
    }

    public static func parse(provider: String?, fps: String?, quality: String?, duration: String?,
                             confirmSensitive: Bool, audio: Bool, windowId: String?,
                             app: String?) -> Result<Config, Failure> {
        switch parseProvider(provider) {
        case .failure(let error): return .failure(error)
        case .success(let provider):
            switch LiveStreamPolicy.clampFPS(fps.flatMap(Double.init) ?? (fps == nil || fps?.isEmpty == true ? nil : Double.nan)) {
            case .failure: return .failure(.invalidFPS)
            case .success(let fpsValue):
                switch LiveStreamPolicy.clampQuality(quality.flatMap(Double.init) ?? (quality == nil || quality?.isEmpty == true ? nil : Double.nan)) {
                case .failure: return .failure(.invalidQuality)
                case .success(let qualityValue):
                    switch parseDuration(duration) {
                    case .failure(let error): return .failure(error)
                    case .success(let durationValue):
                        var window: Int? = nil
                        if let windowId, let parsed = Int(windowId), parsed > 0 { window = parsed }
                        let trimmed = app?.trimmingCharacters(in: .whitespacesAndNewlines)
                        return .success(Config(provider: provider, fps: fpsValue, quality: qualityValue,
                                               maxDurationSec: durationValue, confirmSensitive: confirmSensitive,
                                               audio: audio, windowId: window,
                                               app: (trimmed?.isEmpty == false) ? trimmed : nil))
                    }
                }
            }
        }
    }

    public static func durationExpired(startedAt: TimeInterval, now: TimeInterval, maxDurationSec: Double) -> Bool {
        now - startedAt >= maxDurationSec
    }

    public static func mouseAborted(startX: Double, startY: Double, currentX: Double, currentY: Double,
                                    threshold: Double = defaultMouseAbortPx) -> Bool {
        UserTakeoverPolicy.mouseMovedBeyond(fromX: startX, fromY: startY, toX: currentX, toY: currentY,
                                            threshold: threshold)
    }

    /// Labels / typed text that should pause for confirmation when the hook is on.
    public static let sensitiveNeedles: [String] = [
        "delete", "remove", "erase", "trash", "pay", "purchase", "buy", "send",
        "submit", "confirm", "password", "passwd", "secret", "token",
        "删除", "移除", "支付", "购买", "发送", "提交", "密码",
    ]

    public static func isSensitive(action: String, text: String?) -> Bool {
        let blob = ((text ?? "") + " " + action).lowercased()
        return sensitiveNeedles.contains { blob.contains($0) }
    }

    public static func admitSensitive(action: String, text: String?, confirmSensitive: Bool,
                                      confirmed: Bool) -> AbortReason? {
        guard confirmSensitive, isSensitive(action: action, text: text) else { return nil }
        return confirmed ? nil : .sensitiveRefused
    }
}
