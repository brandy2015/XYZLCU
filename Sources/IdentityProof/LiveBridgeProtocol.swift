import Foundation

/// Normalized desktop action returned by a live multimodal model.
public struct LiveDesktopAction: Equatable, Sendable {
    public enum Kind: String, Equatable, Sendable {
        case click, type, key, scroll, drag, checkedClick = "checked_click", wait, screenshot, abort
    }

    public var kind: Kind
    public var x: Double?
    public var y: Double?
    public var x2: Double?
    public var y2: Double?
    public var text: String?
    public var keys: [String]
    public var dx: Double?
    public var dy: Double?
    public var target: String?
    public var role: String?

    public init(kind: Kind, x: Double? = nil, y: Double? = nil, x2: Double? = nil, y2: Double? = nil,
                text: String? = nil, keys: [String] = [], dx: Double? = nil, dy: Double? = nil,
                target: String? = nil, role: String? = nil) {
        self.kind = kind
        self.x = x
        self.y = y
        self.x2 = x2
        self.y2 = y2
        self.text = text
        self.keys = keys
        self.dx = dx
        self.dy = dy
        self.target = target
        self.role = role
    }

    /// CLI argv executed against the resident daemon. Live sessions force hyper.
    public func argv(background: Bool) -> [String] {
        var args: [String]
        switch kind {
        case .click:
            args = ["click", format(x), format(y)]
        case .checkedClick:
            args = ["checked-click", format(x), format(y), "--target", target ?? text ?? ""]
            if let role, !role.isEmpty { args += ["--role", role] }
        case .type:
            args = ["type", "--", text ?? ""]
        case .key:
            args = ["key"] + (keys.isEmpty ? [text ?? ""] : keys)
        case .scroll:
            args = ["scroll", format(dx ?? 0), format(dy ?? 0)]
        case .drag:
            args = ["drag", format(x), format(y), format(x2), format(y2)]
        case .wait:
            args = ["sleep", text ?? "50"]
        case .screenshot:
            args = ["stream", "frame", "--stdout"]
        case .abort:
            args = ["emergency-stop"]
        }
        if background && kind != .wait && kind != .screenshot && kind != .abort {
            args.append("--background")
        }
        if kind != .screenshot && kind != .abort && kind != .wait {
            args += ["--speed", "hyper"]
        }
        return args
    }

    private func format(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "0" }
        if value.rounded() == value { return String(Int(value)) }
        return String(value)
    }
}

/// Encode / decode OpenAI Realtime and Gemini Live JSON events.
/// Network sockets stay outside this module so Linux unit tests can run.
public enum LiveBridgeProtocol {
    public static let openaiDefaultModel = "gpt-4o-realtime-preview"
    public static let geminiDefaultModel = "models/gemini-2.0-flash-live-001"

    public static func openaiURL(model: String?) -> String {
        let name = (model?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
            ?? openaiDefaultModel
        return "wss://api.openai.com/v1/realtime?model=\(name)"
    }

    public static func geminiURL(model: String?) -> String {
        _ = model
        return "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent"
    }

    public static func openaiSessionUpdate(instructions: String) -> [String: Any] {
        [
            "type": "session.update",
            "session": [
                "modalities": ["text"],
                "instructions": instructions,
                "tool_choice": "auto",
                "tools": openaiTools(),
            ] as [String: Any],
        ]
    }

    public static func openaiTools() -> [[String: Any]] {
        [
            tool("click", "Click a screen point.", ["x": "number", "y": "number", "target": "string"]),
            tool("checked_click", "AX-checked click that snaps to the labelled target.",
                 ["x": "number", "y": "number", "target": "string", "role": "string"]),
            tool("type", "Type Unicode text.", ["text": "string"]),
            tool("key", "Press a key combo.", ["keys": "string"]),
            tool("scroll", "Scroll by line deltas.", ["dx": "number", "dy": "number"]),
            tool("drag", "Drag from one point to another.", ["x": "number", "y": "number", "x2": "number", "y2": "number"]),
        ]
    }

    public static func openaiImageEvent(jpegBase64: String) -> [String: Any] {
        [
            "type": "conversation.item.create",
            "item": [
                "type": "message",
                "role": "user",
                "content": [
                    ["type": "input_image", "image_url": "data:image/jpeg;base64,\(jpegBase64)"],
                ],
            ] as [String: Any],
        ]
    }

    public static func openaiAudioAppend(pcm16Base64: String) -> [String: Any] {
        ["type": "input_audio_buffer.append", "audio": pcm16Base64]
    }

    public static func openaiResponseCreate() -> [String: Any] {
        ["type": "response.create"]
    }

    public static func geminiSetup(model: String?, instructions: String) -> [String: Any] {
        let name = (model?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
            ?? geminiDefaultModel
        return [
            "setup": [
                "model": name.hasPrefix("models/") ? name : "models/\(name)",
                "generationConfig": ["responseModalities": ["TEXT"]],
                "systemInstruction": ["parts": [["text": instructions]]],
                "tools": [["functionDeclarations": geminiFunctions()]],
            ] as [String: Any],
        ]
    }

    public static func geminiImageChunk(jpegBase64: String) -> [String: Any] {
        [
            "realtimeInput": [
                "mediaChunks": [
                    ["mimeType": "image/jpeg", "data": jpegBase64],
                ],
            ],
        ]
    }

    public static func geminiAudioChunk(pcm16Base64: String) -> [String: Any] {
        [
            "realtimeInput": [
                "mediaChunks": [
                    ["mimeType": "audio/pcm;rate=16000", "data": pcm16Base64],
                ],
            ],
        ]
    }

    /// Decode provider JSON into zero or more desktop actions.
    public static func decodeActions(provider: LiveSessionPolicy.Provider, object: [String: Any]) -> [LiveDesktopAction] {
        switch provider {
        case .openai: return decodeOpenAI(object)
        case .gemini: return decodeGemini(object)
        }
    }

    public static func decodeOpenAI(_ object: [String: Any]) -> [LiveDesktopAction] {
        if let action = decodeNormalized(object) { return [action] }
        let type = object["type"] as? String ?? ""
        if type == "response.function_call_arguments.done" {
            let name = object["name"] as? String ?? ""
            let arguments = parseArguments(object["arguments"])
            if let action = action(name: name, arguments: arguments) { return [action] }
        }
        if let item = object["item"] as? [String: Any] {
            return decodeOpenAI(item)
        }
        if let output = object["output"] as? [[String: Any]] {
            return output.flatMap(decodeOpenAI)
        }
        if type == "response.output_item.done", let item = object["item"] as? [String: Any] {
            return decodeOpenAI(item)
        }
        if (object["type"] as? String) == "function_call" {
            let name = object["name"] as? String ?? ""
            if let action = action(name: name, arguments: parseArguments(object["arguments"])) { return [action] }
        }
        return []
    }

    public static func decodeGemini(_ object: [String: Any]) -> [LiveDesktopAction] {
        if let action = decodeNormalized(object) { return [action] }
        if let toolCall = object["toolCall"] as? [String: Any],
           let calls = toolCall["functionCalls"] as? [[String: Any]] {
            return calls.compactMap { call in
                action(name: call["name"] as? String ?? "", arguments: parseArguments(call["args"] ?? call["arguments"]))
            }
        }
        if let server = object["serverContent"] as? [String: Any],
           let turn = server["modelTurn"] as? [String: Any],
           let parts = turn["parts"] as? [[String: Any]] {
            return parts.compactMap { part in
                guard let call = part["functionCall"] as? [String: Any] else { return nil }
                return action(name: call["name"] as? String ?? "", arguments: parseArguments(call["args"]))
            }
        }
        return []
    }

    public static func decodeNormalized(_ object: [String: Any]) -> LiveDesktopAction? {
        let raw = (object["action"] as? String) ?? (object["kind"] as? String) ?? ""
        guard let kind = LiveDesktopAction.Kind(rawValue: raw) ?? alias(raw) else { return nil }
        return LiveDesktopAction(
            kind: kind,
            x: number(object["x"]),
            y: number(object["y"]),
            x2: number(object["x2"]),
            y2: number(object["y2"]),
            text: object["text"] as? String,
            keys: keys(object["keys"]),
            dx: number(object["dx"]),
            dy: number(object["dy"]),
            target: (object["target"] as? String) ?? (object["label"] as? String),
            role: object["role"] as? String
        )
    }

    public static func action(name: String, arguments: [String: Any]) -> LiveDesktopAction? {
        var merged = arguments
        merged["action"] = canonicalName(name)
        return decodeNormalized(merged)
    }

    public static func jsonLine(_ object: [String: Any]) -> String? {
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]),
              let text = String(data: data, encoding: .utf8) else { return nil }
        return text
    }

    private static func tool(_ name: String, _ description: String, _ properties: [String: String]) -> [String: Any] {
        var props: [String: Any] = [:]
        for (key, type) in properties { props[key] = ["type": type] }
        return [
            "type": "function",
            "name": name,
            "description": description,
            "parameters": ["type": "object", "properties": props] as [String: Any],
        ]
    }

    private static func geminiFunctions() -> [[String: Any]] {
        openaiTools().map { tool in
            [
                "name": tool["name"] as? String ?? "",
                "description": tool["description"] as? String ?? "",
                "parameters": tool["parameters"] as? [String: Any] ?? [:],
            ]
        }
    }

    private static func parseArguments(_ raw: Any?) -> [String: Any] {
        if let object = raw as? [String: Any] { return object }
        if let text = raw as? String, let data = text.data(using: .utf8),
           let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            return object
        }
        return [:]
    }

    private static func number(_ raw: Any?) -> Double? {
        if let value = raw as? Double { return value }
        if let value = raw as? Int { return Double(value) }
        if let value = raw as? NSNumber { return value.doubleValue }
        if let value = raw as? String { return Double(value) }
        return nil
    }

    private static func keys(_ raw: Any?) -> [String] {
        if let list = raw as? [String] { return list }
        if let text = raw as? String, !text.isEmpty {
            return text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        }
        return []
    }

    private static func canonicalName(_ raw: String) -> String {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            .replacingOccurrences(of: "-", with: "_")
        switch name {
        case "click", "left_click", "mouse_click": return "click"
        case "checked_click", "checkedclick", "verify_click": return "checked_click"
        case "type", "type_text", "input_text": return "type"
        case "key", "keypress", "hotkey": return "key"
        case "scroll": return "scroll"
        case "drag": return "drag"
        case "wait", "sleep": return "wait"
        case "screenshot", "frame": return "screenshot"
        case "abort", "stop": return "abort"
        default: return name
        }
    }

    private static func alias(_ raw: String) -> LiveDesktopAction.Kind? {
        LiveDesktopAction.Kind(rawValue: canonicalName(raw))
    }
}
