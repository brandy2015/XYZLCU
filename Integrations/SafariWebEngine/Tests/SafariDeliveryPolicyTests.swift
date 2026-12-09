import Foundation

@main
@MainActor
struct SafariDeliveryPolicyTests {
    static func main() throws {
        var passed = 0
        func check(_ name: String, _ condition: Bool) {
            precondition(condition, name)
            passed += 1
            print("PASS", name)
        }
        let id = "5ae5a776-3de0-4678-9c92-a0594f45a424"
        let start: UInt64 = 1_000_000_000
        let budget: UInt64 = 10_000_000_000
        let deadline = start + budget
        let enabled = SafariStateReadPolicy.Outcome(enabled: true, attempts: 1, failure: nil)
        let disabled = SafariStateReadPolicy.Outcome(enabled: false, attempts: 1, failure: nil)
        let unknown = SafariStateReadPolicy.Outcome(enabled: nil, attempts: 4,
            failure: .init(domain: "SFErrorDomain", code: 1))
        let failure = SafariDeliveryFailure(domain: "SFErrorDomain", code: 1)
        func policy(_ operation: SafariDeliveryPolicy.Operation = .probe) -> SafariDeliveryPolicy {
            .init(operation: operation, requestId: id, startedAt: start, budget: budget)
        }

        var p = policy()
        check("enabled state admits exactly once", p.admit(enabled, at: start+1_000_000) &&
              !p.admit(enabled, at: start+2_000_000) && p.receipt == nil)
        p.complete(nil, at: start+11_000_000)
        check("callback success is delivery only",
              p.receipt?.phase == .callbackSuccess && p.receipt?.code == "DELIVERY_CALLBACK_ONLY" &&
              p.receipt?.verified == false && p.receipt?.dispatchAttempted == true &&
              p.receipt?.elapsedMs == 11 && p.receipt?.dispatchElapsedMs == 10 &&
              p.receipt?.requestId == id && p.receipt?.stateAttempts == 1 &&
              p.receipt?.stateEnabled == true)
        p.complete(failure, at: start+12_000_000)
        p.expire(at: deadline)
        check("duplicate callback and deadline cannot overwrite terminal result",
              p.receipt?.phase == .callbackSuccess && p.receipt?.errorCode == nil &&
              !p.admit(enabled, at: start+13_000_000))

        p = policy(.replaceText)
        check("authoritative disabled state refuses before dispatch",
              !p.admit(disabled, at: start+1) && p.receipt?.phase == .stateDisabled &&
              p.receipt?.dispatchAttempted == false && p.receipt?.stateEnabled == false &&
              p.receipt?.code == "EXTENSION_DISABLED_OR_UNAVAILABLE")
        p.complete(nil, at: start+2)
        check("late callback cannot authorize a disabled request", p.receipt?.phase == .stateDisabled)

        p = policy(.verifyText)
        check("exhausted state error preserves sanitized discovery diagnostics",
              !p.admit(unknown, at: start+2_000_000) && p.receipt?.phase == .stateUnavailable &&
              p.receipt?.stateAttempts == 4 && p.receipt?.stateEnabled == nil &&
              p.receipt?.errorDomain == "SFErrorDomain" && p.receipt?.errorCode == 1 &&
              p.receipt?.dispatchAttempted == false && p.receipt?.operation == .verifyText)

        p = policy()
        p.expire(at: deadline-1)
        check("early timer cannot prematurely terminate discovery", p.receipt == nil)
        p.expire(at: deadline)
        check("discovery deadline does not claim dispatch",
              p.receipt?.phase == .stateDeadline && p.receipt?.dispatchAttempted == false &&
              p.receipt?.stateAttempts == nil && p.receipt?.elapsedMs == 10_000 &&
              p.receipt?.code == "DELIVERY_OUTCOME_UNCERTAIN")
        check("late discovery cannot reopen expired command", !p.admit(enabled, at: deadline+1))

        p = policy()
        check("admission checks deadline without relying on timer",
              !p.admit(enabled, at: deadline) && p.receipt?.phase == .stateDeadline &&
              p.receipt?.dispatchAttempted == false)

        p = policy()
        p.complete(nil, at: start)
        check("callback before admission cannot finish command", p.receipt == nil)
        precondition(p.admit(enabled, at: start+3_000_000))
        p.complete(failure, at: start+7_000_000)
        check("callback error preserves code, phase and elapsed durations",
              p.receipt?.phase == .callbackError && p.receipt?.code == "DELIVERY_OUTCOME_UNCERTAIN" &&
              p.receipt?.errorDomain == "SFErrorDomain" && p.receipt?.errorCode == 1 &&
              p.receipt?.dispatchAttempted == true && p.receipt?.elapsedMs == 7 &&
              p.receipt?.dispatchElapsedMs == 4 && p.receipt?.verified == false)

        p = policy()
        precondition(p.admit(enabled, at: start+2_000_000))
        p.expire(at: deadline)
        check("delivery deadline explicitly records attempted dispatch",
              p.receipt?.phase == .deliveryDeadline && p.receipt?.dispatchAttempted == true &&
              p.receipt?.dispatchElapsedMs == 9_998 && p.receipt?.errorDomain == nil)
        p.complete(nil, at: deadline+1)
        check("late success cannot turn uncertainty into success", p.receipt?.phase == .deliveryDeadline)

        p = policy()
        precondition(p.admit(enabled, at: start+1))
        p.complete(nil, at: deadline)
        check("late callback is deadline even if timer has not run", p.receipt?.phase == .deliveryDeadline)

        p = policy()
        check("regressed monotonic clock fails closed",
              !p.admit(enabled, at: start-1) && p.receipt?.phase == .stateDeadline)
        p = policy()
        precondition(p.admit(enabled, at: start+10))
        p.complete(nil, at: start+9)
        check("callback clock regression cannot prove delivery", p.receipt?.phase == .deliveryDeadline)

        p = policy()
        let impossible = SafariStateReadPolicy.Outcome(enabled: true, attempts: 0, failure: nil)
        check("invalid discovery receipt cannot authorize dispatch",
              !p.admit(impossible, at: start) && p.receipt?.phase == .stateUnavailable)

        let untrusted = NSError(domain: "private.example/user-secret", code: -5,
            userInfo: [NSLocalizedDescriptionKey: "sensitive page text", "url": "https://private.invalid/"])
        let sanitized = SafariDeliveryFailure(untrusted)
        check("unrecognized domain redacted and numeric code retained",
              sanitized.domain == "OTHER_ERROR_DOMAIN" && sanitized.code == -5)
        p = policy(.replaceText)
        precondition(p.admit(enabled, at: start+1))
        p.complete(sanitized, at: start+2)
        let encoded = try JSONEncoder().encode(p.receipt)
        let body = String(decoding: encoded, as: UTF8.self)
        guard let obj = try JSONSerialization.jsonObject(with: encoded) as? [String: Any] else {
            preconditionFailure("Expected a JSON object")
        }
        check("receipt preserves compatibility and excludes private error payload",
              obj["code"] as? String == "DELIVERY_OUTCOME_UNCERTAIN" &&
              obj["phase"] as? String == "callbackError" &&
              obj["diagnosticSchema"] as? Int == 1 &&
              obj["requestId"] as? String == id && obj["operation"] as? String == "replaceText" &&
              obj["verified"] as? Bool == false && obj["errorCode"] as? Int == -5 &&
              !body.contains("user-secret") && !body.contains("sensitive page text") &&
              !body.contains("private.invalid") && obj["userInfo"] == nil)
        precondition(passed == 20)
        print("SAFARI_DELIVERY_POLICY_RESULT", passed)
    }
}
