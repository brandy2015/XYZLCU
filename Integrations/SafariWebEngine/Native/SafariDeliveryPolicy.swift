import Foundation

/// A sanitized, Sendable snapshot of a provider error. Never retain NSError,
/// localized descriptions, userInfo, page data, or arbitrary error-domain text.
struct SafariDeliveryFailure: Sendable, Equatable {
    let domain: String
    let code: Int

    nonisolated init(_ error: any Error) {
        let systemError = error as NSError
        self.init(domain: systemError.domain, code: systemError.code)
    }

    nonisolated init(domain: String, code: Int) {
        let allowedDomains: Set<String> = [
            "SFErrorDomain", "NSCocoaErrorDomain", "NSPOSIXErrorDomain",
            "NSOSStatusErrorDomain", "NSMachErrorDomain", "NSURLErrorDomain",
            "NSXPCErrorDomain", "XYZLCUStateReadCancelled"
        ]
        self.domain = allowedDomains.contains(domain) ? domain : "OTHER_ERROR_DOMAIN"
        self.code = code
    }
}

/// Single-dispatch, command-local lifecycle. All admission and terminal
/// transitions happen on MainActor, using a monotonic clock. Completion is
/// delivery-only, never evidence of a browser receipt or webpage mutation.
@MainActor
struct SafariDeliveryPolicy {
    enum Operation: String, Sendable, Encodable {
        case probe, replaceText, verifyText
    }

    enum Phase: String, Sendable, Encodable {
        case stateDisabled, stateUnavailable, stateDeadline
        case callbackSuccess, callbackError, deliveryDeadline
    }

    struct Receipt: Sendable, Encodable {
        let code: String
        let phase: Phase
        let operation: Operation
        let requestId: String
        let dispatchAttempted: Bool
        let stateAttempts: Int?
        let stateEnabled: Bool?
        let elapsedMs: UInt64
        let dispatchElapsedMs: UInt64?
        let errorDomain: String?
        let errorCode: Int?
        let diagnosticSchema = 1
        let verified = false
    }

    private enum State {
        case checkingState, awaitingCallback, finished
    }

    private let operation: Operation
    private let requestId: String
    private let startedAt: UInt64
    private let budget: UInt64
    private var state: State = .checkingState
    private var dispatchAt: UInt64?
    private var stateAttempts: Int?
    private var stateEnabled: Bool?
    private(set) var receipt: Receipt?

    init(operation: Operation, requestId: String, startedAt: UInt64,
         budget: UInt64 = 10_000_000_000) {
        self.operation = operation
        self.requestId = requestId
        self.startedAt = startedAt
        self.budget = budget
    }

    private func elapsed(from start: UInt64, to now: UInt64) -> UInt64 {
        now >= start ? now - start : 0
    }

    private func deadlineReached(_ now: UInt64) -> Bool {
        // A broken/regressed clock must never enlarge the admission window.
        now < startedAt || elapsed(from: startedAt, to: now) >= budget
    }

    /// Returns true at most once. Call the provider immediately after this
    /// transition, without another await, retry, fallback, or authorization change.
    mutating func admit(_ outcome: SafariStateReadPolicy.Outcome, at now: UInt64) -> Bool {
        guard state == .checkingState else { return false }
        stateAttempts = outcome.attempts
        stateEnabled = outcome.enabled
        if deadlineReached(now) {
            finish(.stateDeadline, at: now)
            return false
        }
        guard outcome.enabled == true, outcome.failure == nil,
              (1...4).contains(outcome.attempts) else {
            let failure = outcome.failure.map {
                SafariDeliveryFailure(domain: $0.domain, code: $0.code)
            }
            finish(outcome.enabled == false ? .stateDisabled : .stateUnavailable,
                   at: now, failure: failure)
            return false
        }
        dispatchAt = now
        state = .awaitingCallback
        return true
    }

    /// Only the first timely callback can finish a dispatched command.
    /// A callback processed after the deadline cannot overwrite uncertainty.
    mutating func complete(_ failure: SafariDeliveryFailure?, at now: UInt64) {
        guard state == .awaitingCallback else { return }
        if deadlineReached(now) || now < (dispatchAt ?? startedAt) {
            finish(.deliveryDeadline, at: now)
            return
        }
        finish(failure == nil ? .callbackSuccess : .callbackError, at: now, failure: failure)
    }

    mutating func expire(at now: UInt64) {
        guard state != .finished, deadlineReached(now) else { return }
        finish(state == .checkingState ? .stateDeadline : .deliveryDeadline, at: now)
    }

    private mutating func finish(_ phase: Phase, at now: UInt64,
                                 failure: SafariDeliveryFailure? = nil) {
        guard state != .finished else { return }
        let code: String
        switch phase {
        case .stateDisabled, .stateUnavailable:
            code = "EXTENSION_DISABLED_OR_UNAVAILABLE"
        case .callbackSuccess:
            code = "DELIVERY_CALLBACK_ONLY"
        case .stateDeadline, .callbackError, .deliveryDeadline:
            code = "DELIVERY_OUTCOME_UNCERTAIN"
        }
        receipt = Receipt(
            code: code, phase: phase, operation: operation, requestId: requestId,
            dispatchAttempted: dispatchAt != nil, stateAttempts: stateAttempts,
            stateEnabled: stateEnabled, elapsedMs: elapsed(from: startedAt, to: now) / 1_000_000,
            dispatchElapsedMs: dispatchAt.map { elapsed(from: $0, to: now) / 1_000_000 },
            errorDomain: failure?.domain, errorCode: failure?.code
        )
        state = .finished
    }
}
