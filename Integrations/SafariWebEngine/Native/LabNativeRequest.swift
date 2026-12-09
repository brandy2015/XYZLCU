import Foundation
import CoreFoundation

/// The native transport validates the same bounded, loopback-only request
/// before attempting delivery. Browser binding and DOM verification remain
/// independent requirements; this parser never authorizes a document.
struct LabNativeRequest: Sendable {
    enum Operation: String, Sendable {
        case replaceText, verifyText

        var messageName: String {
            self == .replaceText ? "xyzlcu.lab.replace.v1" : "xyzlcu.lab.verify.v1"
        }
    }

    let requestID: String
    let operation: Operation
    let json: String

    private static let commonKeys: Set<String> = [
        "version", "requestId", "operation", "target", "fieldId", "expected"
    ]
    private static let targetKeys: Set<String> = ["tabId", "windowId", "url", "documentToken"]

    private static func matches(_ value: String, _ pattern: String) -> Bool {
        value.range(of: pattern, options: .regularExpression) != nil
    }

    private static func validUUID(_ value: Any?) -> Bool {
        guard let value = value as? String, value.utf8.count == 36 else { return false }
        return matches(value, #"\A[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\z"#)
    }

    private static func safeInteger(_ value: Any?) -> Double? {
        guard let number = value as? NSNumber,
              CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        let double = number.doubleValue
        guard double.isFinite, double >= 0,
              double <= 9_007_199_254_740_991,
              double.rounded(.towardZero) == double else { return nil }
        return double
    }

    private static func validURL(_ value: Any?) -> Bool {
        guard let value = value as? String, value.utf16.count <= 512,
              matches(value, #"\Ahttp://127\.0\.0\.1:[1-9][0-9]{3,4}/xyzlcu-lab/[a-f0-9]{32}/index\.html\z"#),
              let components = URLComponents(string: value),
              let port = components.port, (1024...65535).contains(port),
              components.url?.absoluteString == value else { return false }
        return true
    }

    private static func validText(_ value: Any?) -> Bool {
        guard let value = value as? String else { return false }
        return value.utf16.count <= 4000 && !value.utf16.contains(0)
    }

    static func parse(base64: String) -> Self? {
        guard base64.utf8.count <= 48_000,
              let data = Data(base64Encoded: base64), data.count <= 24_000,
              String(data: data, encoding: .utf8) != nil,
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              safeInteger(object["version"]) == 1,
              let operationName = object["operation"] as? String,
              let operation = Operation(rawValue: operationName),
              Set(object.keys) == (operation == .replaceText ? commonKeys.union(["value"]) : commonKeys),
              validUUID(object["requestId"]), let requestID = object["requestId"] as? String,
              let target = object["target"] as? [String: Any],
              Set(target.keys) == targetKeys,
              safeInteger(target["tabId"]) != nil, safeInteger(target["windowId"]) != nil,
              validUUID(target["documentToken"]), validURL(target["url"]),
              let fieldID = object["fieldId"] as? String,
              matches(fieldID, #"\A[A-Za-z][A-Za-z0-9_-]{0,63}\z"#),
              validText(object["expected"]),
              operation != .replaceText || validText(object["value"]) else {
            return nil
        }
        // Send only the object that was actually validated. This avoids
        // divergent interpretations of duplicate JSON members across parsers.
        guard let normalized = try? JSONSerialization.data(withJSONObject: object,
                    options: [.sortedKeys, .withoutEscapingSlashes]),
              normalized.count <= 24_000,
              let json = String(data: normalized, encoding: .utf8) else { return nil }
        return Self(requestID: requestID, operation: operation, json: json)
    }

    enum Outcome: String, CaseIterable, Sendable {
        case validated, extensionUnavailable, discoveryTimeout, callbackOnly, callbackError, deliveryTimeout

        var code: String {
            switch self {
            case .validated: "REQUEST_VALIDATED"
            case .extensionUnavailable: "EXTENSION_DISABLED_OR_UNAVAILABLE"
            case .discoveryTimeout: "DISCOVERY_TIMEOUT"
            case .callbackOnly: "DELIVERY_CALLBACK_ONLY"
            case .callbackError, .deliveryTimeout: "DELIVERY_OUTCOME_UNCERTAIN"
            }
        }

        var stage: String {
            switch self {
            case .validated: "validation"
            case .extensionUnavailable, .discoveryTimeout: "discovery"
            case .callbackOnly, .callbackError: "nativeCallback"
            case .deliveryTimeout: "deliveryObservation"
            }
        }

        var dispatchAttempted: Bool {
            self == .callbackOnly || self == .callbackError || self == .deliveryTimeout
        }
        var callbackReceived: Bool { self == .callbackOnly || self == .callbackError }
        var success: Bool { self == .validated || self == .callbackOnly }
    }

    /// No target token, URL, field name or value is returned to the CLI.
    /// A native callback is transport evidence only, never DOM evidence.
    func receipt(_ outcome: Outcome) -> [String: Any] {
        [
            "code": outcome.code, "version": 1, "requestId": requestID,
            "operation": operation.rawValue, "stage": outcome.stage,
            "dispatchAttempted": outcome.dispatchAttempted, "callbackReceived": outcome.callbackReceived,
            "verified": false, "bindingVerified": false,
            "automaticRetry": false
        ]
    }
}
