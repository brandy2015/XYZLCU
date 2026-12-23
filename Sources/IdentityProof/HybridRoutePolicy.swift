import Foundation

/// Hybrid input routing. Named sessions stay AX-only. Background / lock mode
/// may use Accessibility then PID delivery. Visual / HID / AppleScript routes
/// are never auto-selected, and named sessions never receive them as fallback.
public enum HybridRoutePolicy {
    public static let schema = "xyzlcu-hybrid-route-v1"

    public enum Layer: String, Equatable, Sendable, CaseIterable {
        case accessibility
        case pid
        case clipboard
        case hid
        case script
        case visual
    }

    public struct Request: Equatable, Sendable {
        public var namedSession: Bool
        public var background: Bool
        public var strictLock: Bool
        public var via: String
        public var text: String?
        public var axWritable: Bool
        public var clipboardAllowed: Bool
        public init(namedSession: Bool, background: Bool, strictLock: Bool, via: String,
                    text: String? = nil, axWritable: Bool = true, clipboardAllowed: Bool = false) {
            self.namedSession = namedSession
            self.background = background
            self.strictLock = strictLock
            self.via = via
            self.text = text
            self.axWritable = axWritable
            self.clipboardAllowed = clipboardAllowed
        }
    }

    public static func containsCJK(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            let v = scalar.value
            return (v >= 0x2E80 && v <= 0x9FFF) || (v >= 0xAC00 && v <= 0xD7AF)
                || (v >= 0x3040 && v <= 0x30FF) || (v >= 0xF900 && v <= 0xFAFF)
        }
    }

    public static func containsNonASCII(_ text: String) -> Bool {
        text.unicodeScalars.contains { !$0.isASCII }
    }

    /// Ordered candidate layers. The first entry is the preferred route.
    public static func plan(_ request: Request) -> [Layer] {
        let via = request.via.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if request.namedSession {
            return [.accessibility]
        }
        if via == "ax" { return [.accessibility] }
        if via == "pid" { return request.background || request.strictLock ? [.pid] : [.accessibility, .pid] }
        if via == "paste" {
            return request.clipboardAllowed ? [.clipboard] : []
        }
        if via == "hid" || via == "events" {
            return (request.background || request.strictLock) ? [] : [.hid]
        }
        if via == "script" {
            // AppleScript/JXA is never an automatic fallback. An explicit
            // request is still refused in named / strict lock mode.
            return (request.namedSession || request.strictLock) ? [] : [.script]
        }

        var layers: [Layer] = [.accessibility]
        if request.background || request.strictLock {
            layers.append(.pid)
            if let text = request.text, containsNonASCII(text), request.clipboardAllowed, !request.axWritable {
                layers.append(.clipboard)
            }
            return layers
        }
        layers.append(.pid)
        if request.clipboardAllowed { layers.append(.clipboard) }
        layers.append(.hid)
        return layers
    }

    public static func permits(_ layer: Layer, request: Request) -> Bool {
        plan(request).contains(layer)
    }

    public static func receipt(_ request: Request) -> [String: Any] {
        [
            "schema": schema,
            "namedSession": request.namedSession,
            "background": request.background,
            "strictLock": request.strictLock,
            "via": request.via,
            "cjk": request.text.map(containsCJK) ?? false,
            "layers": plan(request).map(\.rawValue),
        ]
    }
}
