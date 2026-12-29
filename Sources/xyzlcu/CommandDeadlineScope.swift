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
    try guardOngoingAgentMutation()
    try checkCommandDeadline()
    return AXUIElementPerformAction(element, action)
}

func deadlineAXSet(_ element: AXUIElement, _ attribute: CFString, _ value: CFTypeRef) throws -> AXError {
    try guardOngoingAgentMutation()
    try checkCommandDeadline()
    return AXUIElementSetAttributeValue(element, attribute, value)
}

/// Explicit sleep/wait command, not event-pair timing or cleanup delays.
func deadlineSleep(_ raw: String) throws {
    guard let ms = Double(raw), ms.isFinite, ms >= 0, ms <= Double(Int32.max) else {
        try fail("sleep/wait requires finite nonnegative milliseconds <= Int32.max.", code: 4)
    }
    try waitForTask(Int(ms), activity: SharedWaitActivity())
}

func taskClockMs() throws -> Int64 {
    guard let now = SocketExchangeBudget.monotonicMilliseconds() else {
        try failPolicy("Monotonic clock unavailable.", code: 75, policy: "COMMAND_CLOCK_UNAVAILABLE")
    }
    return now
}

/// Use an absolute monotonic interval. The time spent checking the user's
/// stop request counts towards both the requested wait and the deadline.
func waitForCommand(_ milliseconds: Int, clock: () throws -> Int64,
                    checkpoint: () throws -> Void) throws {
    try checkCommandDeadline()
    guard milliseconds > 0 else { return }
    let start = try clock()
    var now = start
    while now - start < Int64(milliseconds) {
        let left = Int64(milliseconds) - (now - start)
        let remaining = activeCommandDeadline?.remaining(at: now) ?? left
        let slice = min(50, left, remaining)
        if slice > 0 { Thread.sleep(forTimeInterval: Double(slice) / 1_000) }
        try checkCommandDeadline()
        now = try clock()
        if now - start < Int64(milliseconds) {
            try checkpoint()
            now = try clock()
        }
    }
    try checkCommandDeadline()
}

/// Check only explicit waits after this task moved the shared pointer. A click
/// can finish between two button-state samples. WindowServer counts also
/// include other senders, so a change stops this sequence without attributing
/// an event to a person or publishing a persistent emergency stop.
struct SharedWaitActivity {
    private static let events: [CGEventType] = [
        .keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel
    ]
    private let initial: [UInt32]

    private static func count(_ type: CGEventType) -> UInt32 {
        CGEventSource.counterForEventType(.combinedSessionState, eventType: type)
    }

    init?(active: Bool = lastAgentPostedPointer != nil && UserTakeoverPolicy.isEnabled(envv("XYZLCU_TAKEOVER_GUARD")),
          counter: (CGEventType) -> UInt32 = SharedWaitActivity.count) {
        guard active else { return nil }
        initial = Self.events.map(counter)
    }

    func check(counter: (CGEventType) -> UInt32 = SharedWaitActivity.count) throws {
        for (event, value) in zip(Self.events, initial) where counter(event) != value {
            try failPolicy("Input changed during a shared-pointer wait. Remaining steps refused. Inspect earlier effects.",
                           code: 6, policy: "INPUT_DURING_WAIT")
        }
    }
}

func waitForTask(_ milliseconds: Int, activity: SharedWaitActivity? = nil) throws {
    func checkpoint() throws {
        try guardTaskControl(checkPointer: false)
        try activity?.check()
    }
    try checkpoint()
    try waitForCommand(milliseconds, clock: taskClockMs, checkpoint: checkpoint)
    try checkpoint()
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
