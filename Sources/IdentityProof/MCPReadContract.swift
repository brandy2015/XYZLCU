import CoreFoundation
import Foundation

/// The two small read receipts that support structured MCP results.
/// The same field definitions drive the advertised schema and the checks
/// before returning a result. Never convert arbitrary CLI output to JSON.
public enum MCPReadContract: String, CaseIterable, Sendable {
    case focusStatus = "focus_status"
    case verifyText = "verify_text"

    public static let maximumBytes = 256 * 1024

    public static func supported(protocolVersion: String?) -> Bool {
        protocolVersion == "2025-06-18"
    }

    public static func describe(_ tool: [String: Any]) -> [String: Any] {
        guard let name = tool["name"] as? String, let contract = Self(rawValue: name) else { return tool }
        var described = tool
        described["outputSchema"] = contract.shape.schema
        return described
    }

    /// Keep old text verbatim on success and never manufacture structured
    /// success from an error, image, mixed content or non-JSON diagnostic.
    public func checked(_ result: [String: Any]) -> [String: Any] {
        if Self.boolean(result["isError"]) == true {
            return result.filter { $0.key != "structuredContent" }
        }
        guard Self.boolean(result["isError"]) == false,
              let parts = result["content"] as? [[String: Any]], parts.count == 1,
              let part = parts.first, part["type"] as? String == "text",
              let raw = part["text"] as? String, raw.utf8.count <= Self.maximumBytes,
              let object = (try? JSONSerialization.jsonObject(with: Data(raw.utf8))) as? [String: Any],
              shape.accepts(object), consistent(object) else {
            return ["isError": true, "content": [["type": "text", "text":
                "MCP_INVALID_READ_RESULT: The read did not return the expected receipt. No result is available."]]]
        }
        var response = result
        response["structuredContent"] = object
        return response
    }

    private func consistent(_ object: [String: Any]) -> Bool {
        switch self {
        case .focusStatus:
            if Self.boolean(object["active"]) == true {
                return ["available", "pid", "windowId", "session", "app", "window"].allSatisfy { object[$0] != nil }
                    && (object["session"] as? String)?.isEmpty == false
                    && object["state"] == nil && object["hint"] == nil
            }
            return Set(object.keys).isSubset(of: ["active", "state", "hint"])
        case .verifyText:
            guard let status = object["status"] as? String,
                  let outcome = GuardedTextComparison.Outcome(rawValue: status) else { return false }
            return Self.boolean(object["matches"]) == (outcome == .matched)
                && Self.boolean(object["verified"]) == (outcome == .matched)
                && Self.boolean(object["stable"]) == (outcome != .unstable)
        }
    }

    private static func boolean(_ value: Any?) -> Bool? {
        guard let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else { return nil }
        return number.boolValue
    }

    private var shape: Shape {
        switch self {
        case .focusStatus:
            return Shape(required: ["active": .boolean], optional: [
                "available": .boolean, "pid": .positive, "windowId": .positive, "session": .string,
                "app": .string, "window": .string, "agentSession": .string, "inputPolicy": .string,
                "borderRequested": .boolean, "borderRunning": .boolean, "borderPID": .positive,
                "borderStatus": .oneOf(["running", "stopped", "unavailable", "disabled"]),
                "state": .oneOf(["focus-failed"]), "hint": .string
            ])
        case .verifyText:
            let front = Shape(required: ["pid": .integer, "name": .string, "bundleId": .string])
            let pointer = Shape(required: ["x": .number, "y": .number])
            return Shape(required: [
                "schema": .oneOf(["xyzlcu-field-match-v1"]), "pid": .positive, "windowId": .positive,
                "status": .oneOf(["matched", "different", "unstable"]), "samples": .exact(GuardedTextComparison.sampleCount),
                "stable": .boolean, "verified": .boolean, "matches": .boolean,
                "comparison": .oneOf(["exact_utf16"]), "verificationScope": .oneOf(["field_value"]),
                "dispatched": .neverTrue, "businessEffectVerified": .neverTrue, "retrySafe": .neverTrue
            ], optional: [
                "contention": .boolean, "contentionKind": .string,
                "frontmostBefore": .object(front), "frontmostAfter": .object(front),
                "pointerBefore": .object(pointer), "pointerAfter": .object(pointer),
                "locked": .boolean, "coords": .oneOf(["window"])
            ])
        }
    }

    private struct Shape {
        let required: [String: Field]
        var optional: [String: Field] = [:]

        var schema: [String: Any] {
            let fields = required.merging(optional) { first, _ in first }
            return ["type": "object", "required": required.keys.sorted(),
                    "properties": fields.mapValues(\.schema), "additionalProperties": false]
        }

        func accepts(_ object: [String: Any]) -> Bool {
            required.keys.allSatisfy { object[$0] != nil } && object.allSatisfy { key, value in
                (required[key] ?? optional[key])?.accepts(value) == true
            }
        }
    }

    private enum Field {
        case boolean, neverTrue, integer, positive, number, string
        case oneOf([String]), exact(Int), object(Shape)

        var schema: [String: Any] {
            switch self {
            case .boolean: return ["type": "boolean"]
            case .neverTrue: return ["type": "boolean", "enum": [false]]
            case .integer: return ["type": "integer"]
            case .positive: return ["type": "integer", "minimum": 1]
            case .number: return ["type": "number"]
            case .string: return ["type": "string"]
            case .oneOf(let values): return ["type": "string", "enum": values]
            case .exact(let value): return ["type": "integer", "enum": [value]]
            case .object(let shape): return shape.schema
            }
        }

        func accepts(_ value: Any) -> Bool {
            switch self {
            case .boolean: return MCPReadContract.boolean(value) != nil
            case .neverTrue: return MCPReadContract.boolean(value) == false
            case .string: return value is String
            case .oneOf(let allowed):
                guard let text = value as? String else { return false }
                return allowed.contains(text)
            case .object(let shape):
                guard let object = value as? [String: Any] else { return false }
                return shape.accepts(object)
            case .integer, .positive, .number, .exact:
                guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
                      number.doubleValue.isFinite else { return false }
                if case .number = self { return true }
                guard let integer = Int(number.stringValue) else { return false }
                if case .positive = self { return integer > 0 }
                if case .exact(let required) = self { return integer == required }
                return true
            }
        }
    }
}
