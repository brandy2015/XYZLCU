import AppKit
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

func executePlanCommand(_ argv: [String]) throws {
    var rest = argv
    var stopOnError = true
    if let i = rest.firstIndex(of: "--continue-on-error") {
        stopOnError = false
        rest.remove(at: i)
    }
    let raw: String
    if let i = rest.firstIndex(of: "--json"), i + 1 < rest.count {
        raw = rest[i + 1]
    } else if let file = rest.first, !file.hasPrefix("-") {
        guard let text = try? String(contentsOfFile: file, encoding: .utf8) else {
            try fail("读不到 plan: \(file)", code: 4)
        }
        raw = text
    } else if !rest.isEmpty, rest[0].hasPrefix("{") || rest[0].hasPrefix("[") {
        raw = rest.joined(separator: " ")
    } else {
        try fail("用法: xyzlcu plan [--json JSON | FILE] [--continue-on-error]", code: 1)
    }
    switch LocalPlanPolicy.parseJSON(raw) {
    case .failure(let error):
        try failPolicy("plan refused: \(error.rawValue)", code: 4, policy: error.rawValue)
    case .success(var plan):
        if !stopOnError { plan = LocalPlanPolicy.Plan(steps: plan.steps, stopOnError: false) }
        try runLocalPlan(plan)
    }
}

func runLocalPlan(_ plan: LocalPlanPolicy.Plan) throws {
    var results: [[String: Any]] = []
    var lastFailure: XErr?
    let planPID = commandTargetPid
    let planNoLock = noLock
    let planRestore = unminimizeRestoreFlag
    let planFocus = commandFocusLock
    for (index, step) in plan.steps.enumerated() {
        let started = ProcessInfo.processInfo.systemUptime
        var row: [String: Any] = ["index": index + 1, "op": step.op, "kind": step.kind.rawValue]
        do {
            try guardTaskControl(checkPointer: false)
            switch step.kind {
            case .action:
                // An individual action can have its own PID and options.
                // Preserve the outer observation scope for later predicates.
                defer {
                    commandTargetPid = planPID
                    noLock = planNoLock
                    unminimizeRestoreFlag = planRestore
                    commandFocusLock = planFocus
                    bgCache = nil
                }
                try execute([step.op] + step.argv)
                row["ok"] = true
            case .waitForText, .assertText:
                let matched = try pollPlan(step) { try planTextVisible(step) }
                row["ok"] = matched
                row["matched"] = matched
                if !matched {
                    throw XErr(msg: step.isAssert ? "assert_text failed" : "wait_for_text timed out",
                               code: 4, policyCode: step.isAssert
                               ? LocalPlanPolicy.Failure.assertionFailed.rawValue
                               : LocalPlanPolicy.Failure.timeout.rawValue)
                }
            case .waitForElement, .assertElement:
                let matched = try pollPlan(step) { try planElementVisible(step) }
                row["ok"] = matched
                row["matched"] = matched
                if !matched {
                    throw XErr(msg: step.isAssert ? "assert_element failed" : "wait_for_element timed out",
                               code: 4, policyCode: step.isAssert
                               ? LocalPlanPolicy.Failure.assertionFailed.rawValue
                               : LocalPlanPolicy.Failure.timeout.rawValue)
                }
            case .waitForWindow:
                let matched = try pollPlan(step) { try planWindowVisible(step) }
                row["ok"] = matched
                row["matched"] = matched
                if !matched {
                    throw XErr(msg: "wait_for_window timed out", code: 4,
                               policyCode: LocalPlanPolicy.Failure.timeout.rawValue)
                }
            }
        } catch let error as XErr {
            lastFailure = error
            row["ok"] = false
            row["error"] = error.msg
            if let code = error.policyCode { row["code"] = code }
            row["ms"] = Int((ProcessInfo.processInfo.systemUptime - started) * 1_000)
            results.append(row)
            if !EmergencyStopPolicy.canContinue(after: error.code, continueOnError: !plan.stopOnError) { break }
            continue
        }
        row["ms"] = Int((ProcessInfo.processInfo.systemUptime - started) * 1_000)
        results.append(row)
    }
    out(LocalPlanPolicy.receipt(plan: plan, results: results, ok: lastFailure == nil))
    // A partial plan must also fail at the CLI and MCP boundary. Avoid a
    // second top-level error object when the final step emitted no input.
    if let lastFailure {
        inputResultEmitted = true
        throw lastFailure
    }
}

func pollPlan(_ step: LocalPlanPolicy.Step, _ check: () throws -> Bool) throws -> Bool {
    let started = try taskClockMs()
    let activity = SharedWaitActivity()
    var checked = false
    while true {
        try checkCommandDeadline()
        try guardTaskControl(checkPointer: false)
        try activity?.check()
        if checked, try taskClockMs() - started >= Int64(step.timeoutMs) { return false }
        // A previous observation may refer to a window that has closed.
        bgCache = nil
        let matched: Bool
        do {
            matched = try check()
        } catch let error as XErr where error.code == 4 {
            // Poll predicates return false for a confirmed miss. A failed
            // observation cannot safely admit the next action.
            throw XErr(msg: error.msg, code: 5, hint: error.hint,
                       policyCode: error.policyCode ?? "PLAN_OBSERVATION_INCOMPLETE")
        }
        try guardTaskControl(checkPointer: false)
        try activity?.check()
        try checkCommandDeadline()
        checked = true
        let remaining = Int64(step.timeoutMs) - (try taskClockMs() - started)
        // An assertion or a zero timeout requests one immediate observation.
        // For a timed wait a late match must not unlock the next action.
        if matched { return step.timeoutMs == 0 || remaining >= 0 }
        guard remaining > 0 else { return false }
        try waitForTask(min(step.pollMs, Int(remaining)), activity: activity)
    }
}

func planTextVisible(_ step: LocalPlanPolicy.Step) throws -> Bool {
    bgCaptureOnly = true
    bgAllowOffscreenAX = true
    let t = try bgTarget(appHint: step.app, titleHint: step.windowTitle)
    var hay = ""
    if step.source != "ocr" {
        hay += try collectWindowAXText(t)
    }
    if step.source != "ax" || hay.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        let blocks = try recognizeWindowText(t, languages: VisionOCRPolicy.defaultLanguages, region: nil,
                                             minConfidence: VisionOCRPolicy.defaultMinConfidence, privateMode: true,
                                             requireComplete: step.gone)
        hay += "\n" + blocks.map(\.text).joined(separator: "\n")
    }
    return LocalPlanPolicy.textMatches(hay, text: step.text, regex: step.regex, gone: step.gone)
}

func planElementVisible(_ step: LocalPlanPolicy.Step) throws -> Bool {
    bgCaptureOnly = true
    bgAllowOffscreenAX = true
    let t = try bgTarget(appHint: step.app, titleHint: step.windowTitle)
    do {
        let el = try resolveBackgroundClickSelector(t, role: step.role, title: step.title,
                                                    identifier: step.identifier, ref: step.ref,
                                                    index: 1, contains: true)
        if let enabled = step.enabled {
            let values = try checkedAXValues(el, names: [kAXEnabledAttribute] as CFArray)
            guard let actual = values[0] as? Bool else {
                try failPolicy("Cannot verify enabled state.", code: 5, policy: "AX_OBSERVATION_INCOMPLETE")
            }
            if actual != enabled { return step.gone }
        }
        return !step.gone
    } catch let error as XErr where step.ref == nil &&
        error.policyCode == BackgroundClickSelectorPolicy.Failure.notFound.rawValue {
        return step.gone
    }
}

func planWindowVisible(_ step: LocalPlanPolicy.Step) throws -> Bool {
    if step.gone, step.windowTitle != nil, !screenTrusted() { throw screenCapturePermissionFailure() }
    guard let list = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]],
          !list.isEmpty else {
        try failPolicy("Window list unavailable. Cannot verify absence.", code: 5, policy: "PLAN_WINDOW_LIST_UNAVAILABLE")
    }
    let targetPID = step.app.flatMap { findApp($0)?.processIdentifier }
    let found = list.contains { row in
        let title = row[kCGWindowName as String] as? String ?? ""
        let owner = row[kCGWindowOwnerName as String] as? String ?? ""
        let pid = row[kCGWindowOwnerPID as String] as? Int ?? 0
        if let app = step.app {
            let appHit = owner.localizedCaseInsensitiveContains(app) || targetPID.map { Int($0) == pid } == true
            if !appHit { return false }
        }
        if let titleWanted = step.windowTitle, !title.localizedCaseInsensitiveContains(titleWanted) { return false }
        return (row[kCGWindowLayer as String] as? Int ?? 0) == 0
    }
    if step.gone, step.windowTitle != nil, !screenTrusted() { throw screenCapturePermissionFailure() }
    return step.gone ? !found : found
}

func collectWindowAXText(_ t: BGTarget) throws -> String {
    var parts: [String] = [t.title]
    let names = [kAXTitleAttribute, kAXValueAttribute, kAXDescriptionAttribute] as CFArray
    try visitTargetWindow(t, limit: 3_000) { el in
        let values = try checkedAXValues(el, names: names)
        if let title = axs(clean(values[0])) { parts.append(title) }
        if let value = clean(values[1]) as? String, !value.isEmpty { parts.append(value) }
        if let desc = axs(clean(values[2])) { parts.append(desc) }
    }
    return parts.joined(separator: "\n")
}
