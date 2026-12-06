import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// A bounded, conservative observation of passive pointer and foreground
/// activity. Never authorizes HID, clipboard, PID events or unproven controls.
struct ScopedAXTransaction {
    let target: BGTarget
    let session: LockInfo
    let sample: ScopedInputActivity.Sample
    let initialBounds: [CGRect]
    let windowIDs: [CGWindowID]

    private static func snapshot() -> ScopedInputActivity.Sample {
        // Include discrete actions; mouse movement is intentionally excluded.
        // These system counters do not identify the event destination.
        let events: [CGEventType] = [.leftMouseDown, .leftMouseUp, .rightMouseDown,
            .rightMouseUp, .otherMouseDown, .otherMouseUp, .keyDown, .keyUp,
            .flagsChanged, .scrollWheel, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        return .init(frontPID: frontPid(), pointer: cursorPos(),
                     discreteEvents: events.map { CGEventSource.counterForEventType(.combinedSessionState, eventType: $0) })
    }

    private static func bounds(_ ids: [CGWindowID], pid: pid_t) throws -> [CGRect] {
        try ids.map { id in
            guard let info = cgWindowInfo(id),
                  info[kCGWindowOwnerPID as String] as? Int == Int(pid),
                  info[kCGWindowIsOnscreen as String] as? Bool == true,
                  !cgBounds(info).isEmpty else {
                try refuseFocusScope("AX transaction window is no longer verifiable.")
            }
            // Conservative margin for edge effects and transient controls.
            return cgBounds(info).insetBy(dx: -12, dy: -12)
        }
    }

    init(target: BGTarget, session: LockInfo, additionalWindows: [CGWindowID] = []) throws {
        try verifyFocusTarget(session)
        guard target.pid == session.pid, target.windowId == session.windowId,
              target.axWin.flatMap(axWindowId) == session.windowId else {
            try refuseFocusScope("AX transaction requires the exact original document window.")
        }
        self.target = target; self.session = session
        windowIDs = [target.windowId] + additionalWindows.filter { $0 != target.windowId }
        initialBounds = try Self.bounds(windowIDs, pid: target.pid)
        sample = Self.snapshot()
    }

    func check(additionalBounds: [CGRect] = []) throws -> String {
        try verifyFocusTarget(session)
        try guardLockFailure()
        let afterBounds = try Self.bounds(windowIDs, pid: target.pid)
        // Popup geometry is captured at both ends of the passive-activity check
        // as an extra exclusion zone, never used to prove menu ownership.
        let decision = ScopedInputActivity.evaluate(before: sample, after: Self.snapshot(),
            targetPID: target.pid, beforeBounds: initialBounds + additionalBounds,
            afterBounds: afterBounds + additionalBounds, strict: assertNoContention)
        guard decision != .uncertain else {
            try refuseFocusScope("Target or discrete input activity is uncertain; no AX mutation sent.")
        }
        return decision.rawValue
    }
}
