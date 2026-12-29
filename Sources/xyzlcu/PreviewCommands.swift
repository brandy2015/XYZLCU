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
    var args = argv
    let webRead = try WebReadRuntime.parse(&args)
    func take(_ name: String) -> String? {
        let end = args.firstIndex(of: "--") ?? args.endIndex
        guard let index = args[..<end].firstIndex(of: name), index + 1 < end else { return nil }
        let value = args[index + 1]
        args.removeSubrange(index...index + 1)
        return value
    }
    let expectedTitle = take("--expected-title")
    guard let request = CompactActionRequest(args) else {
        try failPolicy("act requires one ref, one action and text only for set_text.", code: 4, policy: "ARGUMENT_ERROR")
    }
    let action = request.action, refRaw = request.refRaw, text = request.text
    switch ActionPreviewPolicy.plan(mode: .live, actionRaw: action, refRaw: refRaw, label: nil, circle: false) {
    case .failure(let error):
        throw XErr(msg: "act refused: \(error.rawValue)", code: 4, policyCode: error.rawValue)
    case .success(let plan):
        let observation = try ActionObservation(requested: request.observe, ref: plan.ref)
        let (ref, element, planned) = try resolveCheckedCompactRef(plan.ref.token, requireEnabled: true)
        let webFocus: LockInfo?
        if let webRead {
            guard plan.action == .press, let expectedTitle, !expectedTitle.isEmpty,
                  expectedTitle == planned.title, !compactObservationIncomplete else {
                try failPolicy("Use a complete observation and the exact --expected-title of a focused press.", code: 4, policy: "WEB_ACTION_TARGET_REQUIRED")
            }
            let focus = try WebReadRuntime.binding()
            let limit = try taskClockMs() + Int64(webRead.timeout)
            guard let baseline = try WebReadRuntime.collect(focus, end: limit, requiredElement: element),
                  try taskClockMs() < limit, !webRead.matches(baseline) else {
                try failPolicy("The marker already exists or the initial page cannot be checked. No press sent.", code: 4, policy: "WEB_BASELINE_UNAVAILABLE")
            }
            webFocus = focus
        } else { webFocus = nil }
        if let expectedTitle {
            guard let node = observationNode(element), let label = node.compactLabel,
                  !expectedTitle.isEmpty, label.utf8.elementsEqual(expectedTitle.utf8),
                  planned.title.utf8.elementsEqual(expectedTitle.utf8) else {
                try failPolicy("The current label does not match the reviewed target.", code: 4, policy: "WEB_TARGET_CHANGED")
            }
        }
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
        receipt["businessVerified"] = false
        receipt["verification"] = "element-readback"
        if let webRead, let webFocus {
            receipt["verification"] = "new-stable-web-text"
            receipt["verificationScope"] = "new_stable_web_text"
            do {
                receipt["web"] = try WebReadRuntime.wait(webRead, focus: webFocus)
                receipt["verified"] = true
            } catch {
                let reason = (error as? XErr)?.policyCode ?? "WEB_READ_UNAVAILABLE"
                let message = "Press dispatched, web result uncertain. Inspect the target. Do not replay."
                receipt["ok"] = false
                receipt["code"] = "WEB_RESULT_UNCERTAIN"
                receipt["cause"] = reason
                receipt["verified"] = false
                receipt["error"] = message
                receipt["retrySafe"] = false
                out(receipt)
                publishAgentStatus(session: webFocus.focusSession ?? "", windowID: planned.windowID,
                                   app: "", action: plan.action.rawValue, result: "uncertain", ref: "#\(ref.index)")
                throw XErr(msg: message, code: 75, policyCode: "WEB_RESULT_UNCERTAIN")
            }
        }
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
