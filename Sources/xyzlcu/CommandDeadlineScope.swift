import Foundation
import ApplicationServices
#if SWIFT_PACKAGE
import IdentityProof
#endif

// Core commands execute serially on the main thread. The worker is a separate
// process. Do not reuse this state from a concurrent command dispatcher.
var activeCommandDeadline: CommandDeadline?
var inheritedCommandDeadlineMs: Int64?

func checkCommandDeadline() throws {
    guard let deadline = activeCommandDeadline else { return }
    guard let now = SocketExchangeBudget.monotonicMilliseconds(), !deadline.expired(at: now) else {
        throw XErr(msg: "COMMAND_DEADLINE_EXPIRED; no further covered action sent. Earlier actions may have executed; inspect target before retrying.",
                   code: 75, policyCode: "COMMAND_DEADLINE_EXPIRED")
    }
}

func beginCommandDeadline() throws -> CommandDeadline {
    let timeout = SocketExchangeBudget.timeoutMs(envv("XYZLCU_COMMAND_TIMEOUT_MS"))
    // Standalone private worker inherits the parent's absolute deadline.
    let workerDeadline: Int64?
    if ProcessInfo.processInfo.environment["XYZLCU_AX_PRESS_WORKER"] == "1" {
        workerDeadline = ProcessInfo.processInfo.environment["XYZLCU_AX_WORKER_DEADLINE_MS"].flatMap(Int64.init)
    } else { workerDeadline = nil }
    let readerDeadline = ProcessInfo.processInfo.environment["XYZLCU_READ_WORKER_SESSION"] == nil ? nil :
        ProcessInfo.processInfo.environment["XYZLCU_READ_WORKER_DEADLINE_MS"].flatMap(Int64.init)
    let scheduledDeadline = ProcessInfo.processInfo.environment["XYZLCU_SCHEDULED_SESSION"] == nil ? nil :
        ProcessInfo.processInfo.environment["XYZLCU_SCHEDULED_DEADLINE_MS"].flatMap(Int64.init)
    let parents = [activeCommandDeadline?.milliseconds, inheritedCommandDeadlineMs, workerDeadline, readerDeadline, scheduledDeadline].compactMap { $0 }
    guard let now = SocketExchangeBudget.monotonicMilliseconds(),
          let deadline = CommandDeadline.make(now: now, timeout: timeout, inherited: parents.min()) else {
        try fail("Cannot establish command deadline; command refused.", code: 75)
    }
    return deadline
}

func deadlineAXPerform(_ element: AXUIElement, _ action: CFString) throws -> AXError {
    try checkCommandDeadline()
    return AXUIElementPerformAction(element, action)
}

func deadlineAXSet(_ element: AXUIElement, _ attribute: CFString, _ value: CFTypeRef) throws -> AXError {
    try checkCommandDeadline()
    return AXUIElementSetAttributeValue(element, attribute, value)
}

/// Explicit sleep/wait command, not event-pair timing or cleanup delays.
func deadlineSleep(_ raw: String) throws {
    guard let ms = Double(raw), ms.isFinite, ms >= 0, ms <= Double(Int32.max) else {
        try fail("sleep/wait requires finite nonnegative milliseconds <= Int32.max.", code: 4)
    }
    try checkCommandDeadline()
    let requested = Int64(ms)
    guard let now = SocketExchangeBudget.monotonicMilliseconds() else { try fail("Monotonic clock unavailable.", code: 75) }
    let remaining = activeCommandDeadline?.remaining(at: now) ?? requested
    let duration = min(requested, remaining)
    if duration > 0 { Thread.sleep(forTimeInterval: Double(duration) / 1_000) }
    try checkCommandDeadline()
}

/// Only explicit non-support permits another mutation route. A failed
/// transport or provider reply is not proof that the write did not occur.
func optionalDeadlineAXSet(_ element: AXUIElement, _ attribute: CFString, _ value: CFTypeRef) throws -> Bool {
    let status = try deadlineAXSet(element, attribute, value)
    switch AXFallbackDisposition.classify(status, operation: .attributeWrite) {
    case .accepted: return true
    case .unsupported: return false
    case .uncertain: try fail("AX write returned \(status.rawValue); outcome uncertain. Inspect before retrying.", code: 5)
    }
}
