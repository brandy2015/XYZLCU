import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// Keep one focused read transaction. Intermediate projections never leave
/// the process. publishFocusedRead checks the binding once more before output.
func waitForObservationChange(appName: String?, limit: Int, prior: String, guarded: Bool,
                              profile: ObservationProfile, milliseconds: Int) throws -> [String: Any] {
    guard daemonMode, let focus = commandFocusLock, bgMode, !noLock, !unminimizeRestoreFlag,
          !allowGlobalInput, !allowForeground else {
        try failPolicy("observe --wait-change-ms needs a focused read in this MCP process or daemon.",
                       code: 4, policy: "REF_FOCUS_REQUIRED")
    }
    try verifyFocusTarget(focus)
    let scope = try observationDeltaScope(focus: focus, limit: limit, guarded: guarded, profile: profile)
    guard let base = lastObservationBaseline, base.scope == scope, base.token == prior else {
        try failPolicy("Use the latest complete focused delta snapshot and identical observation options.",
                       code: 4, policy: "OBSERVATION_BASE_REQUIRED")
    }
    guard let start = SocketExchangeBudget.monotonicMilliseconds(),
          var wait = ObservationChangeWait(milliseconds: milliseconds, start: start) else {
        try fail("Cannot start observation clock.", code: 75)
    }
    while true {
        try checkCommandDeadline()
        // Never carry a cached window handle or frame across the pause.
        bgCache = nil
        coordOrigin = nil
        var sample = try autoreleasepool {
            try observeWindow(appName: appName, limit: limit, snapshot: true, prior: prior,
                              guarded: guarded, delta: true, profile: profile)
        }
        try verifyFocusTarget(focus)
        let changed: Bool?
        if let current = lastObservationBaseline {
            guard current.scope == scope, sample["snapshot"] as? String == current.token else {
                try refuseFocusScope("Observation scope changed while waiting.")
            }
            changed = current.token != prior
        } else {
            // addObservationDelta already stripped refs and cleared the slots.
            changed = nil
        }
        guard let now = SocketExchangeBudget.monotonicMilliseconds(),
              let step = wait.record(at: now, changed: changed) else {
            try fail("Cannot establish observation elapsed time.", code: 75)
        }
        switch step {
        case let .pause(duration):
            try deadlineSleep(String(duration))
        case let .finish(outcome):
            sample["wait"] = ["status": outcome.rawValue, "samples": wait.samples,
                              "requestedMs": wait.requestedMilliseconds, "elapsedMs": wait.elapsedMilliseconds]
            // A small projection may be cheaper in full even if identical.
            sample["unchanged"] = changed == false
            try checkCommandDeadline()
            return sample
        }
    }
}
