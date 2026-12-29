import Foundation
import CoreGraphics
import CoreMedia
import CoreVideo
import ImageIO
import ScreenCaptureKit
import VideoToolbox
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// Resident continuous capture used by `xyzlcu stream` and `xyzlcu live`.
/// Frames stay in a process-local ring buffer; nothing is written to disk.
final class ContinuousLiveCapture: NSObject, SCStreamOutput, SCStreamDelegate {
    let config: LiveStreamPolicy.Config
    let ring: FrameRingBuffer
    private let queue = DispatchQueue(label: "xyzlcu.live-stream")
    private var stream: SCStream?
    private var lastHash: UInt64?
    private var lastEmit = Date.distantPast
    private(set) var failed = false
    private(set) var bounds = LiveFrameBounds(x: 0, y: 0, w: 0, h: 0)
    private let lock = NSLock()

    init(config: LiveStreamPolicy.Config) {
        self.config = config
        self.ring = FrameRingBuffer(capacity: config.ringCapacity)
    }

    func start(filter: SCContentFilter, configuration: SCStreamConfiguration, bounds: LiveFrameBounds) throws {
        self.bounds = bounds
        configuration.minimumFrameInterval = CMTime(seconds: config.frameIntervalSeconds, preferredTimescale: 600)
        configuration.queueDepth = 3
        configuration.pixelFormat = kCVPixelFormatType_32BGRA
        configuration.showsCursor = false
        let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        self.stream = stream
        stream.startCapture { [weak self] error in
            if error != nil { self?.failed = true }
        }
    }

    func stop() {
        let active = stream
        stream = nil
        active?.stopCapture { _ in }
        ring.reset()
        lastHash = nil
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        failed = true
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, !failed,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let raw = attachments.first?[.status] as? Int, SCFrameStatus(rawValue: raw) == .complete,
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let now = Date()
        if now.timeIntervalSince(lastEmit) + 0.000_5 < config.frameIntervalSeconds { return }
        guard let hash = hashPixelBuffer(pixelBuffer) else { return }
        lock.lock()
        let duplicate = FrameChangeDetector.isDuplicate(previous: lastHash, current: hash)
        if duplicate {
            lock.unlock()
            ring.noteSkippedIdentical()
            return
        }
        lastHash = hash
        lastEmit = now
        lock.unlock()
        var image: CGImage?
        VTCreateCGImageFromCVPixelBuffer(pixelBuffer, options: nil, imageOut: &image)
        guard let image, let jpeg = encodeImage(image, format: .jpeg, quality: config.quality) else { return }
        let timestamp = Int64(now.timeIntervalSince1970 * 1000)
        ring.push(jpeg: jpeg, width: image.width, height: image.height, bounds: bounds,
                  hash: hash, timestampMs: timestamp)
    }
}

var continuousLiveCapture: ContinuousLiveCapture? = nil

func stopContinuousLiveStream() {
    continuousLiveCapture?.stop()
    continuousLiveCapture = nil
}

func hashPixelBuffer(_ buffer: CVPixelBuffer) -> UInt64? {
    CVPixelBufferLockBaseAddress(buffer, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
    guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
    let width = CVPixelBufferGetWidth(buffer)
    let height = CVPixelBufferGetHeight(buffer)
    let bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)
    let format = CVPixelBufferGetPixelFormatType(buffer)
    guard format == kCVPixelFormatType_32BGRA, width > 0, height > 0 else { return nil }
    let count = bytesPerRow * height
    let bytes = Array(UnsafeBufferPointer(start: base.assumingMemoryBound(to: UInt8.self), count: count))
    guard let gray = FrameChangeDetector.grayscaleBGRA(bytes, width: width, height: height, bytesPerRow: bytesPerRow) else {
        return nil
    }
    return FrameChangeDetector.averageHash(gray: gray, width: width, height: height)
}

func resolveLiveStreamTarget(_ config: LiveStreamPolicy.Config) throws -> (SCContentFilter, SCStreamConfiguration, LiveFrameBounds) {
    guard screenTrusted() else {
        try fail("Screen Recording permission is required for live stream.", code: 3)
    }
    let request = SCKCaptureRequest()
    guard let content = shareableContent(maxAge: 0, request: request) else {
        try fail(request.errorMessage ?? "ScreenCaptureKit content unavailable", code: 4)
    }
    if let windowId = config.windowId {
        guard let window = content.windows.first(where: { Int($0.windowID) == windowId }) else {
            try fail("stream window \(windowId) is not available", code: 4)
        }
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let cfg = SCStreamConfiguration()
        let pps: Double
        if #available(macOS 14.0, *) {
            pps = Double(filter.pointPixelScale)
        } else {
            pps = pixelsPerPoint(CGMainDisplayID())
        }
        cfg.width = max(1, Int(window.frame.width * pps))
        cfg.height = max(1, Int(window.frame.height * pps))
        if #available(macOS 14.0, *) { cfg.ignoreShadowsSingleWindow = true }
        cfg.scalesToFit = true
        let bounds = LiveFrameBounds(x: window.frame.minX, y: window.frame.minY,
                                     w: window.frame.width, h: window.frame.height,
                                     windowId: windowId)
        return (filter, cfg, bounds)
    }
    if let appName = config.app {
        guard let app = findApp(appName) else { try fail("找不到应用: \(appName)", code: 4) }
        let pid = app.processIdentifier
        guard let window = content.windows.first(where: {
            $0.owningApplication?.processID == pid && $0.frame.width >= 40 && $0.frame.height >= 40
        }) else {
            try fail("stream found no capturable window for \(appName)", code: 4)
        }
        var next = config
        next.windowId = Int(window.windowID)
        return try resolveLiveStreamTarget(next)
    }
    let displayID = CGDirectDisplayID(config.displayId ?? Int(CGMainDisplayID()))
    guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
        try fail("stream display \(displayID) is not available", code: 4)
    }
    let filter = displayCaptureFilter(display: display, content: content)
    let boundsRect = CGDisplayBounds(displayID)
    let pps = pixelsPerPoint(displayID)
    let cfg = SCStreamConfiguration()
    cfg.width = max(1, Int(boundsRect.width * pps))
    cfg.height = max(1, Int(boundsRect.height * pps))
    let bounds = LiveFrameBounds(x: boundsRect.minX, y: boundsRect.minY,
                                 w: boundsRect.width, h: boundsRect.height,
                                 displayId: Int(displayID))
    return (filter, cfg, bounds)
}

func executeStreamCommand(_ argv: [String]) throws {
    let sub = argv.first ?? "status"
    switch sub {
    case "start":
        if continuousLiveCapture != nil {
            try failPolicy("stream already running", code: 4, policy: LiveStreamPolicy.Failure.alreadyRunning.rawValue)
        }
        switch LiveStreamPolicy.parse(fps: option("--fps"), quality: option("--quality") ?? option("--jpeg-quality"),
                                      windowId: option("--window-id"), displayId: option("--display"),
                                      app: option("--app")) {
        case .failure(let error):
            try failPolicy("stream start refused: \(error.rawValue)", code: 4, policy: error.rawValue)
        case .success(let config):
            try rejectUnknownOptions("stream")
            let capture = ContinuousLiveCapture(config: config)
            let (filter, cfg, bounds) = try resolveLiveStreamTarget(config)
            try capture.start(filter: filter, configuration: cfg, bounds: bounds)
            continuousLiveCapture = capture
            var payload = LiveStreamPolicy.statusObject(running: true, config: config, buffer: capture.ring.status())
            payload["bounds"] = bounds.object
            out(payload)
        }
    case "stop":
        try rejectUnknownOptions("stream")
        let wasRunning = continuousLiveCapture != nil
        stopContinuousLiveStream()
        out(["ok": true, "schema": LiveStreamPolicy.schema, "running": false, "stopped": wasRunning])
    case "status":
        try rejectUnknownOptions("stream")
        out(LiveStreamPolicy.statusObject(running: continuousLiveCapture != nil,
                                          config: continuousLiveCapture?.config,
                                          buffer: continuousLiveCapture?.ring.status()))
    case "frame":
        let stdoutMode = flag("--stdout")
        let base64Mode = flag("--base64")
        try rejectUnknownOptions("stream")
        guard let capture = continuousLiveCapture else {
            try failPolicy("stream is not running", code: 4, policy: LiveStreamPolicy.Failure.notRunning.rawValue)
        }
        guard let frame = capture.ring.latest() else {
            try failPolicy("stream has no frame yet", code: 4, policy: LiveStreamPolicy.Failure.noFrame.rawValue)
        }
        var meta = frame.metadata
        meta["ok"] = true
        meta["schema"] = LiveStreamPolicy.schema
        meta["running"] = true
        if stdoutMode {
            binOut = frame.jpeg
            binMeta = jsonText(meta)
            return
        }
        if base64Mode {
            meta["jpegBase64"] = frame.jpeg.base64EncodedString()
        }
        out(meta)
    default:
        try fail("用法: xyzlcu stream start|stop|status|frame [--fps 2-10] [--quality 0.3-0.9] [--window-id N | --display N | --app App]")
    }
}

func executeSpeedCommand(_ argv: [String]) throws {
    let sub = argv.first ?? "get"
    switch sub {
    case "get", "status":
        try rejectUnknownOptions("speed")
        let ui = agentControlUISpeed()
        let resolved = SpeedProfile.resolve(cli: nil, inherited: batchSpeedProfile, env: envv("XYZLCU_SPEED"), ui: ui) ?? .normal
        out([
            "ok": true,
            "speed": resolved.rawValue,
            "ui": ui?.rawValue as Any,
            "env": envv("XYZLCU_SPEED") as Any,
            "profiles": SpeedProfile.allCases.map(\.rawValue),
        ])
    case "set":
        guard argv.count >= 2, let profile = SpeedProfile.parse(argv[1]) else {
            try fail("speed set requires one of \(SpeedProfile.names)")
        }
        try executeAgentControlSpeed(["speed", profile.rawValue])
    default:
        if let profile = SpeedProfile.parse(sub) {
            try executeAgentControlSpeed(["speed", profile.rawValue])
            return
        }
        try fail("用法: xyzlcu speed get | xyzlcu speed set \(SpeedProfile.names)")
    }
}

func executeStatusCommand() throws {
    try rejectUnknownOptions("status")
    var payload: [String: Any] = [
        "ok": true,
        "version": version,
        "speed": (SpeedProfile.resolve(cli: nil, inherited: nil, env: envv("XYZLCU_SPEED"), ui: agentControlUISpeed()) ?? .normal).rawValue,
        "profiles": SpeedProfile.allCases.map(\.rawValue),
        "stream": LiveStreamPolicy.statusObject(running: continuousLiveCapture != nil,
                                                config: continuousLiveCapture?.config,
                                                buffer: continuousLiveCapture?.ring.status()),
        "guideMode": try currentGuideMode(),
    ]
    if daemonMode {
        payload["daemon"] = true
        payload["pid"] = Int(getpid())
    } else if let result = daemonRequest(["__status"]), result.code == 0,
              let data = result.out.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
        payload["daemon"] = object
    } else {
        payload["daemon"] = ["running": false]
    }
    out(payload)
}
