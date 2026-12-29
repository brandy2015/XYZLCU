import AppKit
import CoreGraphics
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// Only configure sources created by this process. Do not change the session's
/// global input settings or install an event filter.
func localInputSource(_ id: CGEventSourceStateID) -> CGEventSource? {
    guard let source = CGEventSource(stateID: id) else { return nil }
    let all: CGEventFilterMask = [.permitLocalMouseEvents, .permitLocalKeyboardEvents, .permitSystemDefinedEvents]
    source.setLocalEventsFilterDuringSuppressionState(all, state: .eventSuppressionStateSuppressionInterval)
    source.setLocalEventsFilterDuringSuppressionState(all, state: .eventSuppressionStateRemoteMouseDrag)
    source.localEventsSuppressionInterval = 0
    return source
}

/// Quartz uses global points. Displays to the left or above the primary
/// legitimately have negative origins. Reject gaps instead of clipping to an edge.
func pointerPosition(x: Double, y: Double, displays: [CGRect]? = nil) throws -> CGPoint {
    let point = CGPoint(x: x, y: y)
    guard x.isFinite, y.isFinite,
          (displays ?? activeDisplays().map(CGDisplayBounds)).contains(where: { $0.contains(point) }) else {
        try failPolicy("Pointer coordinate is outside the active displays.", code: 4, policy: "POINTER_OUT_OF_BOUNDS")
    }
    return point
}

/// A floating panel can cover an allowed foreground app. When an app list is
/// present, require the top AX element at the actual dispatch coordinate to
/// have an allowed owner as well. Do not prompt or query AX for an open list.
func guardPointerScope(_ point: CGPoint, scope: SessionScopePolicy.Scope,
                       owner: (CGPoint) -> String? = { point in
    guard AXIsProcessTrusted() else { return nil }
    var hit: AXUIElement?
    var pid: pid_t = 0
    guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(point.x), Float(point.y), &hit) == .success,
          let hit, AXUIElementGetPid(hit, &pid) == .success, pid > 0 else { return nil }
    return NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
}) throws {
    guard !scope.allowedBundleIds.isEmpty else { return }
    guard Float(point.x).isFinite, Float(point.y).isFinite, let bundle = owner(point), !bundle.isEmpty else {
        try failPolicy("Cannot verify the app under the pointer. Inspect accessibility and the target window.",
                       policy: "POINTER_OWNER_UNVERIFIED")
    }
    try guardSessionScope(bundleId: bundle, scope: scope)
}

func pointerClockMs() throws -> Int64 {
    guard let now = SocketExchangeBudget.monotonicMilliseconds() else {
        try failPolicy("Monotonic clock unavailable.", code: 75, policy: "POINTER_CLOCK_UNAVAILABLE")
    }
    return now
}

/// Do not block for the entire hold when the command has less time left.
/// Long waits also check for a user stop without consuming a second grant.
func waitForPointer(_ milliseconds: Int) throws {
    try waitForPointer(milliseconds, ownedButtons: [])
}

func waitForPointer(_ milliseconds: Int, ownedButtons: Set<UInt32>) throws {
    try guardPointerFree(excluding: ownedButtons)
    try waitForCommand(milliseconds, clock: pointerClockMs) {
        try guardPointerFree(excluding: ownedButtons)
        try guardOngoingAgentMutation()
    }
    try guardPointerFree(excluding: ownedButtons)
}

/// A policy refusal, including a consumed one-shot takeover signal, is final.
/// Never convert it into another attempt to dispatch a pointer event.
func mayReleasePointer(after error: Error) -> Bool {
    guard let code = (error as? XErr)?.policyCode else { return false }
    return ["COMMAND_DEADLINE_EXPIRED", "POINTER_CLOCK_UNAVAILABLE", "MOUSE_EVENT_CREATION_FAILED"].contains(code)
}

func holdPointer(wait: (Int) throws -> Void = waitForPointer,
                 press: () throws -> Void, release: () throws -> Void) throws {
    try press()
    do {
        try wait(clickHoldMs)
    } catch {
        if mayReleasePointer(after: error) { try release() }
        throw error
    }
    try release()
    try checkCommandDeadline()
}

/// Revalidate the original PID, process birth, window and scope on both sides
/// of a press. A paired release can skip only the deadline, never these checks.
struct PIDPointerTarget {
    let target: BGTarget
    let frame: CGRect
    private let birth: String

    init(_ target: BGTarget) throws {
        guard namedAgentSession == nil, commandFocusLock == nil else {
            try failPolicy("Named/focus sessions refuse PID pointer fallback", code: 4,
                           policy: BackgroundControlPolicy.Failure.namedAXOnly.rawValue)
        }
        self.target = target
        frame = bgLiveFrame(target)
        birth = try groundingBirth(target)
    }

    func check(release: Bool = false) throws {
        try guardLockFailure(checkDeadline: !release)
        try guardOngoingAgentMutation()
        try guardGuideSession("click")
        try guardSessionScope(bundleId: target.app?.bundleIdentifier)
        try guardUnlocked()
        let lock = readLock()
        guard commandFocusLock == nil, namedAgentSession == nil, lock?.focusSession == nil,
              target.locked ? lock?.pid == target.pid && lock?.windowId == target.windowId :
                  noLock || !FileManager.default.fileExists(atPath: lockPath()),
              try groundingBirth(target) == birth, let info = cgWindowInfo(target.windowId),
              info[kCGWindowOwnerPID as String] as? Int32 == target.pid,
              info[kCGWindowIsOnscreen as String] as? Bool == true,
              cgBounds(info) == frame else { try groundingChanged() }
        try guardQuickActionReview()
        if !release { try checkCommandDeadline() }
    }

    func prepare(beforeDispatch: () throws -> Void = {}) throws {
        try guardPointerFree()
        try check()
        try bgEnsureKeyWindow(target) {
            try beforeDispatch()
            try check()
            try guardPointerFree()
        }
    }

    /// A PID press never owns a shared button. A short drag on another
    /// window can start and finish between two scheduled PID samples.
    func wait(_ milliseconds: Int) throws {
        try waitForPointer(milliseconds, ownedButtons: [])
    }

    func send(_ event: CGEvent?, release: Bool = false) throws {
        guard let event, bgSource != nil else {
            try failPolicy("Could not create a private pointer event.", code: 4, policy: "MOUSE_EVENT_CREATION_FAILED")
        }
        stampPIDTarget(event, pid: target.pid, windowId: target.windowId)
        try check(release: release)
        // Recheck after potentially slow window/ownership lookups, including
        // for a paired release permitted past a cooperative deadline.
        try guardPointerFree()
        lastInputAt = Date()
        event.postToPid(target.pid)
    }
}
