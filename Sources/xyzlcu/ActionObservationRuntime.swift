import ApplicationServices
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// Captured immediately after the provider returns, before any follow-up
/// metadata, cursor overlay or verification can fail. Never store the value.
struct GuardedDispatch {
    let action: String
    let status: AXError?
    var dispatched: Bool { status != nil }

    var metadata: [String: Any] {
        var result: [String: Any] = ["action": action, "dispatched": dispatched,
                                     "retrySafe": false, "businessEffectVerified": false]
        if let status {
            result["providerStatus"] = status.rawValue
            result["providerAccepted"] = status == .success
        }
        return result
    }
}

/// Preserve the original exit status and typed reason, including exit 75.
/// This supplements a failed command, never turns it into a success.
func reportGuardedFailure(_ error: Error) {
    guard let generation = axRefGeneration, generation.usedForMutation else { return }
    lastObservationBaseline = nil
    guard let dispatch = generation.dispatch, !inputResultEmitted else { return }
    let failure = error as? XErr
    let reason = failure?.policyCode ?? "GUARDED_ACTION_UNVERIFIED"
    var result = dispatch.metadata
    result["ok"] = false
    result["verified"] = false
    result["verificationScope"] = "target_identity"
    result["code"] = reason
    result["error"] = failure?.msg ?? "Guarded action outcome uncertain. Inspect the target."
    result["globalEventsCreated"] = globalEventsCreated
    result["globalEventsPosted"] = globalEventsPosted
    if generation.postObservationRequested {
        result["postObservation"] = ActionObservation.unavailableFields(reason)
    }
    out(result)
    inputResultEmitted = true
}

/// Only an already complete, matching, explicitly requested projection may
/// be read again as part of an action. No fallback observation of another app.
struct ActionObservation {
    private let focus: LockInfo
    private let base: FocusedObservationBaseline

    init?(requested: Bool, ref: CompactElementRef) throws {
        guard requested else { return nil }
        guard let generation = ref.generation, generation == axRefGeneration?.id,
              axRefGeneration?.usedForMutation == false,
              let base = lastObservationBaseline, base.generation == generation,
              let focus = commandFocusLock, activeFocusMutationFD != nil, activeAppMutationFD != nil else {
            try failPolicy("act --observe needs a fresh ref from observe --guard-refs --delta.",
                           code: 4, policy: "OBSERVATION_BASE_REQUIRED")
        }
        try verifyFocusTarget(focus)
        self.focus = focus
        self.base = base
    }

    /// Never restore a consumed ref after an incomplete or failed read. Only
    /// the secondary observation fails here. The action already has a receipt.
    static func unavailableFields(_ code: String) -> [String: Any] {
        return ["delta": ["mode": "unavailable", "reason": code], "refsAvailable": false,
                "unchanged": false, "retrySafe": false]
    }

    func unavailable(_ code: String) -> [String: Any] {
        resetCompactRefs(pid: 0)
        lastObservationBaseline = nil
        return Self.unavailableFields(code)
    }

    func capture() -> [String: Any] {
        guard axRefGeneration?.id == base.generation, axRefGeneration?.usedForMutation == true,
              lastObservationBaseline?.token == base.token,
              activeFocusMutationFD != nil, activeAppMutationFD != nil else {
            return unavailable("OBSERVATION_BASE_LOST")
        }
        do {
            try verifyFocusTarget(focus)
            // A click may have moved the window. Resolve its current frame and
            // AX handle without inheriting any special input route or fallback.
            bgCache = nil
            bgMode = true
            commandTargetPid = focus.pid
            coordOrigin = nil
            bgAllowOffscreenAX = false
            bgCaptureOnly = false
            let view = try observeWindow(appName: "pid:\(focus.pid)", limit: base.limit, snapshot: true,
                                         prior: base.token, guarded: true, delta: true, profile: base.profile)
            try verifyFocusTarget(focus)
            try checkCommandDeadline()
            guard view["snapshot"] is String, let generation = axRefGeneration?.id,
                  generation == lastObservationBaseline?.generation, generation != base.generation else {
                return unavailable("OBSERVATION_INCOMPLETE")
            }
            return view
        } catch let error as XErr {
            return unavailable(error.policyCode ?? "OBSERVATION_READ_FAILED")
        } catch {
            return unavailable("OBSERVATION_READ_FAILED")
        }
    }
}

/// Guarded numbering identifies exactly one element. Neither an ancestor nor
/// a nearby hit can substitute for an unadvertised, disabled or stale press.
func pressGuardedReference(_ ref: CompactElementRef, element: AXUIElement,
                           target: BGTarget, session: LockInfo) throws -> String {
    try requireScopedPressCapability(element, target: target, session: session)
    let checked = try resolveCheckedCompactRef(ref.token, requireEnabled: true)
    guard CFEqual(checked.1, element), sameWindow(element, target) else {
        try refuseFocusScope("The guarded press target changed.")
    }
    try verifyFocusTarget(session)
    let status = try deadlineAXPerform(element, kAXPressAction as CFString)
    axRefGeneration?.dispatch = GuardedDispatch(action: "press", status: status)
    guard status == .success else {
        try failPolicy("Guarded AXPress returned \(status.rawValue). Inspect the target. No fallback sent.",
                       code: 5, policy: "GUARDED_PRESS_UNVERIFIED")
    }
    return "ax-press"
}

/// Reuse the existing exact whole-field writer. The guarded route never
/// changes keyboard focus, moves a selection, or tries another input method.
func replaceGuardedText(_ ref: CompactElementRef, element: AXUIElement, text: String,
                        target: BGTarget, session: LockInfo) throws -> [String: Any] {
    guard let node = observationNode(element, includeValue: false), textRoles.contains(node.role),
          node.sub != "AXSecureTextField" else {
        try failPolicy("A guarded write needs an ordinary text field.", code: 4, policy: "GUARDED_FIELD_REQUIRED")
    }
    func validate() throws {
        let checked = try resolveCheckedCompactRef(ref.token, requireEnabled: true)
        guard CFEqual(checked.1, element) else { try refuseFocusScope("The guarded text field changed.") }
    }
    try validate()
    let result = try namedAXWrite(element, text: text, replaceAll: true, target: target, session: session,
                                  recheckBeforeSet: validate) { status in
        axRefGeneration?.dispatch = GuardedDispatch(action: "set_text", status: status)
    }
    if result["changed"] as? Bool == false {
        axRefGeneration?.dispatch = GuardedDispatch(action: "set_text", status: nil)
    }
    return result
}

/// Read the original AX handle once, never a replacement with a similar name.
/// Verify ownership before exposing any metadata returned by that read.
private func checkedActionTarget(_ planned: CompactElementSnapshot) throws -> CompactElementSnapshot {
    try checkCommandDeadline()
    if let focus = commandFocusLock { try verifyFocusTarget(focus) }
    let index = planned.ref.index - 1
    let live = axRefs.indices.contains(index)
        ? liveCompactSnapshot(axRefs[index], ref: planned.ref, planned: planned)
        : nil
    if let focus = commandFocusLock { try verifyFocusTarget(focus) }
    try checkCommandDeadline()
    if let failure = CompactElementContract.recheck(planned: planned, live: live, requireEnabled: false) {
        try failPolicy("Cannot confirm the same target after dispatch.", code: 5, policy: failure.rawValue)
    }
    guard let live else { try failPolicy("Target unavailable.", code: 5, policy: "ELEMENT_MISSING") }
    return live
}

func actionReadback(plan: AgentPreviewPlan, planned: CompactElementSnapshot, nested: String,
                    observation: ActionObservation?) -> [String: Any] {
    var failure: String?, readback: [String: Any]?
    do {
        let live = try checkedActionTarget(planned)
        var details: [String: Any] = ["role": live.role, "title": live.title]
        if let frame = live.frame { details["frame"] = frame.object }
        if let enabled = live.enabled { details["enabled"] = enabled }
        readback = details
    } catch let error as XErr {
        failure = error.policyCode ?? "TARGET_READ_FAILED"
    } catch {
        failure = "TARGET_READ_FAILED"
    }

    let dispatch = nested.trimmingCharacters(in: .whitespacesAndNewlines)
    let evidence = axRefGeneration?.dispatch
    let dispatched: Bool? = plan.ref.generation == nil ? true : evidence?.dispatched
    let guardedText = plan.action == .setText && plan.ref.generation != nil
    var receipt = CompactElementContract.actionReceipt(ref: plan.ref, action: plan.action.rawValue, planned: planned,
                                                       recheck: nil, dispatched: dispatched == true,
                                                       readback: readback, verified: failure == nil)
    if let evidence { receipt.merge(evidence.metadata) { _, new in new } }
    if dispatched == nil {
        receipt.removeValue(forKey: "dispatched")
        receipt["dispatchState"] = "unknown"
    }
    receipt["verificationScope"] = "target_identity"
    receipt["businessEffectVerified"] = false
    receipt["retrySafe"] = false
    if let failure { receipt["verificationFailure"] = failure }
    if !dispatch.isEmpty { receipt["dispatch"] = dispatch }
    if guardedText, let dispatched {
        receipt["fieldVerification"] = dispatched ? "exact_utf16_stable" : "exact_utf16_noop"
    }
    if let observation {
        if let failure, ["COMMAND_DEADLINE_EXPIRED", "FOCUS_TARGET_UNAVAILABLE",
                         "FOCUS_SCOPE_REFUSED"].contains(failure) {
            receipt["postObservation"] = observation.unavailable(failure)
        } else {
            receipt["postObservation"] = observation.capture()
        }
    }
    return receipt
}
