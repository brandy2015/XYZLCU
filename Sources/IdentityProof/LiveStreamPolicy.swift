import Foundation

/// CLI / MCP live-stream configuration. Capture itself lives in the macOS
/// daemon; this module validates FPS, quality, and targeting.
public enum LiveStreamPolicy {
    public static let schema = "xyzlcu-live-stream-v1"
    public static let minFPS = 2.0
    public static let maxFPS = 10.0
    public static let defaultFPS = 5.0
    public static let defaultQuality = 0.6
    public static let minQuality = 0.3
    public static let maxQuality = 0.9
    public static let defaultRingCapacity = 8

    public enum Failure: String, Equatable, Error, Sendable {
        case invalidFPS = "STREAM_INVALID_FPS"
        case invalidQuality = "STREAM_INVALID_QUALITY"
        case invalidTarget = "STREAM_INVALID_TARGET"
        case notRunning = "STREAM_NOT_RUNNING"
        case alreadyRunning = "STREAM_ALREADY_RUNNING"
        case noFrame = "STREAM_NO_FRAME"
    }

    public struct Config: Equatable, Sendable {
        public var fps: Double
        public var quality: Double
        public var windowId: Int?
        public var displayId: Int?
        public var app: String?
        public var ringCapacity: Int

        public init(fps: Double = defaultFPS, quality: Double = defaultQuality,
                    windowId: Int? = nil, displayId: Int? = nil, app: String? = nil,
                    ringCapacity: Int = defaultRingCapacity) {
            self.fps = fps
            self.quality = quality
            self.windowId = windowId
            self.displayId = displayId
            self.app = app
            self.ringCapacity = ringCapacity
        }

        public var frameIntervalSeconds: Double { 1.0 / fps }

        public var object: [String: Any] {
            var result: [String: Any] = [
                "schema": LiveStreamPolicy.schema,
                "fps": fps,
                "quality": quality,
                "ringCapacity": ringCapacity,
            ]
            if let windowId { result["windowId"] = windowId }
            if let displayId { result["displayId"] = displayId }
            if let app, !app.isEmpty { result["app"] = app }
            return result
        }
    }

    public static func clampFPS(_ raw: Double?) -> Result<Double, Failure> {
        let value = raw ?? defaultFPS
        guard value.isFinite, value >= minFPS, value <= maxFPS else { return .failure(.invalidFPS) }
        return .success(value)
    }

    public static func clampQuality(_ raw: Double?) -> Result<Double, Failure> {
        let value = raw ?? defaultQuality
        guard value.isFinite, value >= minQuality, value <= maxQuality else { return .failure(.invalidQuality) }
        return .success(value)
    }

    public static func parse(fps: String?, quality: String?, windowId: String?,
                             displayId: String?, app: String?) -> Result<Config, Failure> {
        let fpsValue: Double?
        if let fps, !fps.isEmpty {
            guard let parsed = Double(fps) else { return .failure(.invalidFPS) }
            fpsValue = parsed
        } else {
            fpsValue = nil
        }
        let qualityValue: Double?
        if let quality, !quality.isEmpty {
            guard let parsed = Double(quality) else { return .failure(.invalidQuality) }
            qualityValue = parsed
        } else {
            qualityValue = nil
        }
        switch (clampFPS(fpsValue), clampQuality(qualityValue)) {
        case (.failure(let error), _): return .failure(error)
        case (_, .failure(let error)): return .failure(error)
        case (.success(let fps), .success(let quality)):
            var window: Int? = nil
            if let windowId, !windowId.isEmpty {
                guard let parsed = Int(windowId), parsed > 0 else { return .failure(.invalidTarget) }
                window = parsed
            }
            var display: Int? = nil
            if let displayId, !displayId.isEmpty {
                guard let parsed = Int(displayId), parsed >= 0 else { return .failure(.invalidTarget) }
                display = parsed
            }
            if window != nil && display != nil { return .failure(.invalidTarget) }
            let trimmedApp = app?.trimmingCharacters(in: .whitespacesAndNewlines)
            return .success(Config(fps: fps, quality: quality, windowId: window, displayId: display,
                                   app: (trimmedApp?.isEmpty == false) ? trimmedApp : nil))
        }
    }

    public static func statusObject(running: Bool, config: Config?, buffer: FrameRingBuffer.Status?) -> [String: Any] {
        var result: [String: Any] = [
            "ok": true,
            "schema": schema,
            "running": running,
        ]
        if let config { result["config"] = config.object }
        if let buffer {
            result["frames"] = buffer.count
            result["capacity"] = buffer.capacity
            result["published"] = buffer.published
            result["skippedIdentical"] = buffer.skippedIdentical
            result["latestBytes"] = buffer.latestBytes
            if let sequence = buffer.latestSequence { result["sequence"] = sequence }
            if let timestamp = buffer.latestTimestampMs { result["timestampMs"] = timestamp }
        }
        return result
    }
}
