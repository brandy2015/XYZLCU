import AppKit
import ApplicationServices
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

func collectAXGroundingCandidates(_ t: BGTarget) throws -> [GroundingPolicy.Candidate] {
    guard let window = t.axWin else { return [] }
    var out: [GroundingPolicy.Candidate] = []
    var queue: [AXUIElement] = [window]
    var seen = Set<AXUIElement>()
    var visited = 0
    while !queue.isEmpty && visited < 4_000 {
        try checkCommandDeadline()
        let el = queue.removeFirst()
        guard seen.insert(el).inserted else { continue }
        visited += 1
        if sameWindow(el, t) {
            let title = str(el, kAXTitleAttribute) ?? ""
            let desc = str(el, kAXDescriptionAttribute) ?? ""
            let value = axStringValue(el) ?? ""
            let text = [title, desc, value].first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? ""
            if !text.isEmpty, let rect = bgElementRect(el) {
                let origin = bgLiveFrame(t)
                out.append(.init(
                    source: .ax, text: text, role: str(el, kAXRoleAttribute) ?? "",
                    identifier: str(el, "AXIdentifier") ?? "", confidence: 1,
                    x: Double(rect.minX - origin.minX), y: Double(rect.minY - origin.minY),
                    w: Double(rect.width), h: Double(rect.height),
                    enabled: (attr(el, kAXEnabledAttribute) as? Bool) ?? true
                ))
            }
        }
        let kids = (try? boundedLegacyAttribute(el, kAXChildrenAttribute, remaining: 4_000 - visited,
                                                width: LegacyAXBudget.children, operation: "AX locate")) ?? []
        queue.append(contentsOf: kids)
    }
    return out
}

func collectOCRGroundingCandidates(_ t: BGTarget) throws -> [GroundingPolicy.Candidate] {
    let blocks = try recognizeWindowText(t, languages: VisionOCRPolicy.defaultLanguages, region: nil,
                                         minConfidence: VisionOCRPolicy.defaultMinConfidence, privateMode: true)
    return blocks.map {
        .init(source: .ocr, text: $0.text, confidence: $0.confidence,
              x: $0.window.x, y: $0.window.y, w: $0.window.w, h: $0.window.h)
    }
}

func locateTarget(query: GroundingPolicy.Query, target: BGTarget) throws -> GroundingPolicy.Candidate {
    switch GroundingPolicy.admit(query) {
    case .failure(let error):
        try failPolicy("locate refused: \(error.rawValue)", code: 4, policy: error.rawValue)
    case .success:
        break
    }
    var candidates = try collectAXGroundingCandidates(target)
    switch GroundingPolicy.pick(candidates, query: query) {
    case .success(let hit):
        return hit
    case .failure(let error) where error == .ambiguous:
        try failPolicy("locate refused: \(error.rawValue)", code: 4, policy: error.rawValue)
    case .failure:
        break
    }
    candidates.append(contentsOf: try collectOCRGroundingCandidates(target))
    switch GroundingPolicy.pick(candidates, query: query) {
    case .success(let hit): return hit
    case .failure(let error):
        try failPolicy("locate found no unique target: \(error.rawValue)", code: 4, policy: error.rawValue)
    }
}

func executeLocateCommand(click: Bool) throws {
    let text = option("--text") ?? option("--query")
    let title = option("--title")
    let role = option("--role")
    let identifier = option("--id")
    let containsFlag = flag("--contains")
    let windowTitle = option("--window-title")
    let appHint = option("--app") ?? explicitGlobalApp
    try rejectUnknownOptions(click ? "locate-click" : "locate")
    if !bgMode {
        bgFront0 = frontPid()
        bgCur0 = cursorPos()
        bgBt0 = Date()
    }
    bgMode = true
    bgCaptureOnly = true
    bgAllowOffscreenAX = true
    let t = try bgTarget(appHint: appHint, titleHint: windowTitle)
    let query = GroundingPolicy.Query(text: text ?? title, role: role, title: title ?? text,
                                      identifier: identifier, contains: containsFlag || (text ?? title) != nil)
    let hit = try withBackgroundWindowRestore(t) { try locateTarget(query: query, target: t) }
    var receipt: [String: Any] = [
        "ok": true,
        "schema": GroundingPolicy.schema,
        "source": hit.source.rawValue,
        "confidence": hit.confidence,
        "text": hit.text,
        "role": hit.role,
        "id": hit.identifier,
        "window": ["x": hit.x, "y": hit.y, "w": hit.w, "h": hit.h, "cx": hit.centerX, "cy": hit.centerY],
        "global": ["x": bgLiveFrame(t).minX + hit.centerX, "y": bgLiveFrame(t).minY + hit.centerY],
        "pid": Int(t.pid),
        "windowId": Int(t.windowId),
        "lane": activeLane,
    ]
    if click {
        let (route, info) = try withBackgroundWindowRestore(t) {
            let origin = bgLiveFrame(t)
            let g = CGPoint(x: origin.minX + hit.centerX, y: origin.minY + hit.centerY)
            if hit.source == .ax, let role = Optional(hit.role), !role.isEmpty {
                if let el = try? resolveBackgroundClickSelector(t, role: hit.role, title: hit.text, identifier: hit.identifier.isEmpty ? nil : hit.identifier,
                                                                ref: nil, index: 1, contains: true) {
                    return try backgroundClickElement(t, el, right: false, confirm: false)
                }
            }
            return try bgClick(t, g, right: false, double: false, via: "auto")
        }
        receipt["clicked"] = true
        receipt["route"] = route
        receipt.merge(info) { _, new in new }
        bgOut(t, route, receipt)
        return
    }
    out(receipt)
}
