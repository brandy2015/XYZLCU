import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

func executePreviewCommand(_ argv: [String], mode: AgentActionMode) throws {
    try guardUnlocked()
    var args = argv
    func take(_ name: String) -> String? {
        guard let index = args.firstIndex(of: name), index + 1 < args.count else { return nil }
        let value = args[index + 1]
        args.removeSubrange(index...index + 1)
        return value
    }
    func flag(_ name: String) -> Bool {
        guard let index = args.firstIndex(of: name) else { return false }
        args.remove(at: index)
        return true
    }
    let refRaw = take("--ref") ?? args.first
    let actionRaw = take("--action") ?? (mode == .guide ? "point" : "press")
    let label = take("--label") ?? take("--hint")
    let holdMs = Int(take("--hold-ms") ?? "") ?? (mode == .guide ? 4_000 : 2_500)
    let circle = flag("--circle")
    guard let refRaw else { try fail("\(mode.rawValue) requires --ref #N from the latest observe") }
    switch ActionPreviewPolicy.plan(mode: mode, actionRaw: actionRaw, refRaw: refRaw, label: label, circle: circle) {
    case .failure(let error):
        throw XErr(msg: "\(mode.rawValue) refused: \(error.rawValue)", code: 4, policyCode: error.rawValue)
    case .success(let plan):
        let requireEnabled = plan.action == .press || plan.action == .setText
        let (ref, _, planned) = try resolveCheckedCompactRef(plan.ref.token, requireEnabled: requireEnabled)
        highlightCompactTarget(planned, circle: plan.circle, label: plan.label, holdMs: holdMs)
        var payload = plan.object
        payload["target"] = planned.object
        payload["rechecked"] = true
        payload["ref"] = ref.token
        payload["schema"] = CompactElementContract.schema
        payload["expected"] = plan.action == .press ? "AXPress would be sent" :
            plan.action == .setText ? "AX text replacement would be sent" : "No input; highlight only"
        publishAgentStatus(session: commandFocusLock?.focusSession ?? "",
                           windowID: planned.windowID, app: "", action: mode.rawValue,
                           result: "preview", ref: "#\(ref.index)")
        out(payload)
    }
}

func executeActCommand(_ argv: [String]) throws {
    try guardUnlocked()
    guard let request = CompactActionRequest(argv) else {
        try failPolicy("act requires one ref, one action and text only for set_text.", code: 4, policy: "ARGUMENT_ERROR")
    }
    let action = request.action, refRaw = request.refRaw, text = request.text
    switch ActionPreviewPolicy.plan(mode: .live, actionRaw: action, refRaw: refRaw, label: nil, circle: false) {
    case .failure(let error):
        throw XErr(msg: "act refused: \(error.rawValue)", code: 4, policyCode: error.rawValue)
    case .success(let plan):
        let observation = try ActionObservation(requested: request.observe, ref: plan.ref)
        let (ref, _, planned) = try resolveCheckedCompactRef(plan.ref.token, requireEnabled: true)
        axRefGeneration?.postObservationRequested = request.observe
        var forwarded: [String]
        if plan.action == .setText {
            guard !text.isEmpty else { try fail("act --action set_text requires replacement text") }
            let route = ref.generation == nil ? [] : ["--via", "ax"]
            forwarded = ["set-text", "pid:\(axRefsPid)", "--ref", ref.token] + route + ["--", text]
        } else {
            forwarded = ["click-el", "--ref", ref.token]
        }
        skipAgentAdmission = true
        let previousOut = outBuf
        let previousResultEmitted = inputResultEmitted
        outBuf = ""
        defer { skipAgentAdmission = false }
        do {
            if let focus = commandFocusLock {
                // The outer act already owns both non-reentrant gates. Keep
                // its binding, admission, deadline and pointer baseline.
                guard activeFocusMutationFD != nil, activeAppMutationFD != nil,
                      planned.pid == Int(focus.pid), planned.windowID == Int(focus.windowId) else {
                    try refuseFocusScope("The reference must belong to the active focused window.")
                }
                try checkCommandDeadline()
                try guardGuideSession(forwarded.first, argv: forwarded)
                try guardUserTakeover(mutating: true)
                try guardActionLoop(verb: forwarded[0], argv: forwarded)
                try enforceNamedSession(forwarded, focus: focus)
                try verifyNamedMutationForeground()
                try verifyFocusTarget(focus)
                var baseline: PrevFrame?
                try executeCommand(forwarded, initialLock: focus, pendingBaseline: &baseline)
            } else {
                try execute(forwarded)
            }
        } catch {
            outBuf = previousOut
            inputResultEmitted = previousResultEmitted
            throw error
        }
        let nested = outBuf ?? ""
        outBuf = previousOut
        var receipt = actionReadback(plan: plan, planned: planned, nested: nested, observation: observation)
        publishAgentStatus(session: commandFocusLock?.focusSession ?? "", windowID: planned.windowID,
                           app: "", action: plan.action.rawValue,
                           result: receipt["verified"] as? Bool == true ? "readback" : "uncertain",
                           ref: "#\(ref.index)")
        do {
            try checkCommandDeadline()
        } catch let error as XErr {
            if let observation { receipt["postObservation"] = observation.unavailable("COMMAND_DEADLINE_EXPIRED") }
            receipt["ok"] = false
            receipt["code"] = error.policyCode ?? "COMMAND_DEADLINE_EXPIRED"
            receipt["error"] = error.msg
            out(receipt)
            throw error
        }
        out(receipt)
    }
}
