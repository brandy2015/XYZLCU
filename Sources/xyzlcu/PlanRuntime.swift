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
    var ok = true
    for (index, step) in plan.steps.enumerated() {
        let started = Date()
        var row: [String: Any] = ["index": index + 1, "op": step.op, "kind": step.kind.rawValue]
        do {
            switch step.kind {
            case .action:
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
                let matched = try pollPlan(step) { planWindowVisible(step) }
                row["ok"] = matched
                row["matched"] = matched
                if !matched {
                    throw XErr(msg: "wait_for_window timed out", code: 4,
                               policyCode: LocalPlanPolicy.Failure.timeout.rawValue)
                }
            }
        } catch let error as XErr {
            ok = false
            row["ok"] = false
            row["error"] = error.msg
            if let code = error.policyCode { row["code"] = code }
            row["ms"] = Int(Date().timeIntervalSince(started) * 1000)
            results.append(row)
            if plan.stopOnError { 
                out(LocalPlanPolicy.receipt(plan: plan, results: results, ok: false))
                throw error
            }
            continue
        }
        row["ms"] = Int(Date().timeIntervalSince(started) * 1000)
        results.append(row)
    }
    out(LocalPlanPolicy.receipt(plan: plan, results: results, ok: ok))
}

func pollPlan(_ step: LocalPlanPolicy.Step, _ check: () throws -> Bool) throws -> Bool {
    let deadline = Date().addingTimeInterval(Double(max(step.timeoutMs, 0)) / 1000)
    repeat {
        try checkCommandDeadline()
        if try check() { return true }
        if step.timeoutMs == 0 { return false }
        sleepMs(step.pollMs)
    } while Date() < deadline
    return try check()
}

func planTextVisible(_ step: LocalPlanPolicy.Step) throws -> Bool {
    bgCaptureOnly = true
    bgAllowOffscreenAX = true
    let t = try bgTarget(appHint: step.app, titleHint: step.windowTitle)
    var hay = ""
    if step.source != "ocr" {
        hay += collectWindowAXText(t)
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
            let actual = (attr(el, kAXEnabledAttribute) as? Bool) ?? true
            if actual != enabled { return step.gone }
        }
        return !step.gone
    } catch {
        return step.gone
    }
}

func planWindowVisible(_ step: LocalPlanPolicy.Step) -> Bool {
    let list = (CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]) ?? []
    let found = list.contains { row in
        let title = row[kCGWindowName as String] as? String ?? ""
        let owner = row[kCGWindowOwnerName as String] as? String ?? ""
        let pid = row[kCGWindowOwnerPID as String] as? Int ?? 0
        if let app = step.app {
            let appHit = owner.localizedCaseInsensitiveContains(app)
                || (findApp(app)?.processIdentifier == pid_t(pid))
            if !appHit { return false }
        }
        if let titleWanted = step.windowTitle, !title.localizedCaseInsensitiveContains(titleWanted) { return false }
        return (row[kCGWindowLayer as String] as? Int ?? 0) == 0
    }
    return step.gone ? !found : found
}

func collectWindowAXText(_ t: BGTarget) -> String {
    guard let window = t.axWin else { return t.title }
    var parts: [String] = [t.title]
    var queue: [AXUIElement] = [window]
    var seen = Set<AXUIElement>()
    var visited = 0
    while !queue.isEmpty && visited < 3_000 {
        let el = queue.removeFirst()
        guard seen.insert(el).inserted else { continue }
        visited += 1
        if let title = str(el, kAXTitleAttribute), !title.isEmpty { parts.append(title) }
        if let value = axStringValue(el), !value.isEmpty { parts.append(value) }
        if let desc = str(el, kAXDescriptionAttribute), !desc.isEmpty { parts.append(desc) }
        queue.append(contentsOf: children(el))
    }
    return parts.joined(separator: "\n")
}
