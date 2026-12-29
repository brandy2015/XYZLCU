import Foundation
import CoreGraphics
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// Local live-session loop. Frames come from the resident stream ring buffer;
/// desktop actions go back through the daemon in hyper mode.
func executeLiveCommand() throws {
    let providerRaw = option("--provider")
    let fps = option("--fps")
    let quality = option("--quality") ?? option("--jpeg-quality")
    let duration = option("--max-duration")
    let windowId = option("--window-id")
    let app = option("--app")
    let audio = flag("--audio")
    let confirmSensitive = !flag("--no-confirm-sensitive")
    let confirmed = flag("--yes")
    let background = flag("--background") || bgMode
    try rejectUnknownOptions("live")

    switch LiveSessionPolicy.parse(provider: providerRaw, fps: fps, quality: quality, duration: duration,
                                   confirmSensitive: confirmSensitive, audio: audio,
                                   windowId: windowId, app: app) {
    case .failure(let error):
        try failPolicy("live refused: \(error.rawValue)", code: 4, policy: error.rawValue)
    case .success(let config):
        let env = ProcessInfo.processInfo.environment
        guard LiveSessionPolicy.hasAPIKey(provider: config.provider, environment: env) else {
            try failPolicy("live requires \(LiveSessionPolicy.apiKeyVariable(for: config.provider)) in the environment",
                           code: 4, policy: LiveSessionPolicy.Failure.missingAPIKey.rawValue)
        }
        try runLiveSession(config: config, background: background, confirmed: confirmed, environment: env)
    }
}

private func runLiveSession(config: LiveSessionPolicy.Config, background: Bool, confirmed: Bool,
                            environment: [String: String]) throws {
    var startArgs = ["stream", "start", "--fps", String(config.fps), "--quality", String(config.quality)]
    if let windowId = config.windowId { startArgs += ["--window-id", String(windowId)] }
    if let app = config.app { startArgs += ["--app", app] }
    let started = mcpRunSelf(startArgs)
    if started.code != 0 {
        try fail("live could not start the frame stream: \(started.err.isEmpty ? started.out : started.err)", code: started.code)
    }

    let key = environment[LiveSessionPolicy.apiKeyVariable(for: config.provider)] ?? ""
    let model: String?
    let urlString: String
    var request: URLRequest
    switch config.provider {
    case .openai:
        model = environment["OPENAI_REALTIME_MODEL"]
        urlString = LiveBridgeProtocol.openaiURL(model: model)
        request = URLRequest(url: URL(string: urlString)!)
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("realtime=v1", forHTTPHeaderField: "OpenAI-Beta")
    case .gemini:
        model = environment["GEMINI_LIVE_MODEL"]
        urlString = LiveBridgeProtocol.geminiURL(model: model)
        var components = URLComponents(string: urlString)!
        components.queryItems = [URLQueryItem(name: "key", value: key)]
        request = URLRequest(url: components.url!)
    }

    let socket = URLSession.shared.webSocketTask(with: request)
    socket.resume()
    defer {
        socket.cancel(with: .goingAway, reason: nil)
        _ = mcpRunSelf(["stream", "stop"])
    }

    let instructions = "You drive a Mac through XYZLCU. Prefer checked_click with the visible label. Use hyper speed. Do not invent coordinates when a label is visible."
    switch config.provider {
    case .openai:
        try sendJSON(socket, LiveBridgeProtocol.openaiSessionUpdate(instructions: instructions))
    case .gemini:
        try sendJSON(socket, LiveBridgeProtocol.geminiSetup(model: model, instructions: instructions))
    }

    let startedAt = Date().timeIntervalSince1970
    let startPointer = cursorPos()
    var escapeDetector = DoubleEscapeDetector()
    var lastSequence: UInt64 = 0
    var actionsExecuted = 0
    let interval = 1.0 / config.fps

    while true {
        if LiveSessionPolicy.durationExpired(startedAt: startedAt, now: Date().timeIntervalSince1970,
                                             maxDurationSec: config.maxDurationSec) {
            out(liveReceipt(ok: true, reason: LiveSessionPolicy.AbortReason.duration.rawValue,
                            actions: actionsExecuted, provider: config.provider))
            return
        }
        let nowPointer = cursorPos()
        if LiveSessionPolicy.mouseAborted(startX: Double(startPointer.x), startY: Double(startPointer.y),
                                          currentX: Double(nowPointer.x), currentY: Double(nowPointer.y)) {
            out(liveReceipt(ok: false, reason: LiveSessionPolicy.AbortReason.mouseMoved.rawValue,
                            actions: actionsExecuted, provider: config.provider))
            return
        }
        if escapeDetector.sampleEscape(isDown: liveEscapePressed(),
                                       at: Int64(ProcessInfo.processInfo.systemUptime * 1_000)) {
            out(liveReceipt(ok: false, reason: LiveSessionPolicy.AbortReason.doubleEscape.rawValue,
                            actions: actionsExecuted, provider: config.provider))
            return
        }

        let frame = mcpRunSelf(["stream", "frame", "--base64"])
        if frame.code == 0, let data = frame.out.data(using: .utf8),
           let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let sequence = (object["sequence"] as? NSNumber)?.uint64Value,
           sequence != lastSequence,
           let jpeg = object["jpegBase64"] as? String {
            lastSequence = sequence
            switch config.provider {
            case .openai:
                try sendJSON(socket, LiveBridgeProtocol.openaiImageEvent(jpegBase64: jpeg))
                try sendJSON(socket, LiveBridgeProtocol.openaiResponseCreate())
            case .gemini:
                try sendJSON(socket, LiveBridgeProtocol.geminiImageChunk(jpegBase64: jpeg))
            }
        }

        if let message = receiveJSON(socket, timeout: interval) {
            let actions = LiveBridgeProtocol.decodeActions(provider: config.provider, object: message)
            for action in actions {
                if action.kind == .abort {
                    out(liveReceipt(ok: false, reason: LiveSessionPolicy.AbortReason.userStop.rawValue,
                                    actions: actionsExecuted, provider: config.provider))
                    return
                }
                if let refused = LiveSessionPolicy.admitSensitive(action: action.kind.rawValue, text: action.text ?? action.target,
                                                                  confirmSensitive: config.confirmSensitive,
                                                                  confirmed: confirmed) {
                    out(liveReceipt(ok: false, reason: refused.rawValue, actions: actionsExecuted, provider: config.provider))
                    return
                }
                var argv = action.argv(background: background)
                if background, let app = config.app, !argv.contains("--app") { argv += ["--app", app] }
                let result = mcpRunSelf(argv)
                actionsExecuted += 1
                if result.code != 0 {
                    try fail("live action failed: \(result.err.isEmpty ? result.out : result.err)", code: result.code)
                }
            }
        }
        Thread.sleep(forTimeInterval: min(0.05, interval))
    }
}

private func liveReceipt(ok: Bool, reason: String, actions: Int, provider: LiveSessionPolicy.Provider) -> [String: Any] {
    [
        "ok": ok,
        "schema": LiveSessionPolicy.schema,
        "reason": reason,
        "actions": actions,
        "provider": provider.rawValue,
        "speed": "hyper",
    ]
}

private func sendJSON(_ socket: URLSessionWebSocketTask, _ object: [String: Any]) throws {
    guard let line = LiveBridgeProtocol.jsonLine(object) else {
        try fail("live could not encode a provider event", code: 6)
    }
    let group = DispatchGroup()
    group.enter()
    var sendError: Error?
    socket.send(.string(line)) { error in
        sendError = error
        group.leave()
    }
    _ = group.wait(timeout: .now() + 5)
    if let sendError { throw sendError }
}

private func receiveJSON(_ socket: URLSessionWebSocketTask, timeout: Double) -> [String: Any]? {
    let group = DispatchGroup()
    group.enter()
    var payload: [String: Any]?
    socket.receive { result in
        defer { group.leave() }
        guard case .success(let message) = result else { return }
        let data: Data?
        switch message {
        case .string(let text): data = text.data(using: .utf8)
        case .data(let raw): data = raw
        @unknown default: data = nil
        }
        if let data {
            payload = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        }
    }
    _ = group.wait(timeout: .now() + max(0.05, timeout))
    return payload
}

/// Best-effort Escape sample for the live loop. The daemon double-Esc tap
/// remains the authoritative halt; this is an additional local abort.
private func liveEscapePressed() -> Bool {
    CGEventSource.keyState(.hidSystemState, key: 53)
}
