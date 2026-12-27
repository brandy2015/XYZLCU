import AppKit
import ApplicationServices
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

func checkedClickElement(from ax: AXUIElement, target: BGTarget) -> CheckedClickPolicy.Element? {
    guard let rect = bgElementRect(ax) else { return nil }
    let title = str(ax, kAXTitleAttribute) ?? ""
    let desc = str(ax, kAXDescriptionAttribute) ?? ""
    let value = axStringValue(ax) ?? ""
    let labelText = [title, desc, value].first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? label(ax)
    return CheckedClickPolicy.Element(
        label: labelText,
        role: str(ax, kAXRoleAttribute) ?? "",
        identifier: str(ax, "AXIdentifier") ?? "",
        source: .ax,
        x: Double(rect.minX),
        y: Double(rect.minY),
        w: Double(rect.width),
        h: Double(rect.height),
        enabled: (attr(ax, kAXEnabledAttribute) as? Bool) == true
    )
}

func checkedClickCandidates(_ target: BGTarget) throws -> [CheckedClickPolicy.Element] {
    let origin = bgLiveFrame(target)
    let ax = try collectAXGroundingCandidates(target).map { candidate in
        CheckedClickPolicy.Element(
            label: candidate.text, role: candidate.role, identifier: candidate.identifier, source: .ax,
            x: origin.minX + candidate.x, y: origin.minY + candidate.y,
            w: candidate.w, h: candidate.h, enabled: candidate.enabled
        )
    }
    return ax
}

func checkedClickOCRCandidates(_ target: BGTarget) throws -> [CheckedClickPolicy.Element] {
    let origin = bgLiveFrame(target)
    return try collectOCRGroundingCandidates(target).map { candidate in
        CheckedClickPolicy.Element(
            label: candidate.text, role: candidate.role, identifier: candidate.identifier, source: .ocr,
            x: origin.minX + candidate.x, y: origin.minY + candidate.y,
            w: candidate.w, h: candidate.h, enabled: candidate.enabled
        )
    }
}

func executeCheckedClickCommand() throws {
    let targetLabel = option("--target") ?? option("--verify-target") ?? option("--title")
    let role = option("--role")
    let windowTitle = option("--window-title") ?? option("--window")
    let windowId = try groundingWindowID(option("--window-id"))
    let appHint = option("--app") ?? explicitGlobalApp
    let right = flag("--right")
    let double = flag("--double")
    let backgroundRequested = bgMode || flag("--background")
    switch CheckedClickPolicy.parseMaxDrift(option("--max-drift-pt")) {
    case .failure(let error):
        try failPolicy("checked-click refused: \(error.rawValue)", code: 4, policy: error.rawValue)
    case .success(let maxDrift):
        try need(2, "checked-click x y --target LABEL [--role R] [--app App] [--window-id N] [--background] [--max-drift-pt N]")
        let rawX = try dbl(args[0])
        let rawY = try dbl(args[1])
        try rejectUnknownOptions("checked-click")
        guard let targetLabel, !targetLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            try failPolicy("checked-click requires --target", code: 4, policy: CheckedClickPolicy.Failure.targetRequired.rawValue)
        }
        if !bgMode {
            bgFront0 = frontPid()
            bgCur0 = cursorPos()
            bgBt0 = Date()
        }
        bgMode = true
        bgCaptureOnly = false
        bgAllowOffscreenAX = true
        let target = try groundingTarget(app: appHint, title: windowTitle, windowID: windowId)
        let birth = try groundingBirth(target)
        try withGroundingTransaction(target, click: true, birth: birth) {
            try withBackgroundWindowRestore(target) {
                let origin = bgLiveFrame(target)
                let requestedGlobal: CGPoint
                if backgroundRequested || target.locked || commandFocusLock != nil {
                    requestedGlobal = try bgGlobal(target, rawX, rawY)
                } else {
                    requestedGlobal = CGPoint(x: rawX, y: rawY)
                }
                let requested = CheckedClickPolicy.Point(x: Double(requestedGlobal.x), y: Double(requestedGlobal.y))
                guard origin.contains(requestedGlobal) else { try groundingChanged() }
                let direct = try bgHit(target, requestedGlobal)
                let hit = direct.flatMap { checkedClickElement(from: $0, target: target) }
                let decision = try CheckedClickPolicy.resolve(
                    requested: requested, target: targetLabel, role: role, hit: hit, maxDriftPt: maxDrift,
                    ax: { try checkedClickCandidates(target) }, ocr: { try checkedClickOCRCandidates(target) })
                switch decision {
                case .failure(let error):
                    try failPolicy("checked-click refused: \(error.rawValue)", code: 4, policy: error.rawValue)
                case .success(let plan):
                    let point = CGPoint(x: plan.actual.x, y: plan.actual.y)
                    guard origin.contains(point) else { try groundingChanged() }
                    let route: String
                    let info: [String: Any]
                    if plan.source == .ax {
                        guard let node = try bgHit(target, point), sameWindow(node, target),
                              let current = checkedClickElement(from: node, target: target),
                              current.enabled, current.contains(plan.actual), current.role == plan.role,
                              current.label == plan.matchedLabel,
                              plan.snapped ? current.center == plan.actual : direct.map({ CFEqual(node, $0) }) == true
                        else { try groundingChanged() }
                        if !right && !double && axActions(node).contains(kAXPressAction) {
                            if let focus = commandFocusLock {
                                try requireScopedPressCapability(node, target: target, session: focus)
                            }
                            try guardGroundingDispatch(target, birth: birth, origin: origin)
                            guard try performOptionalAXAction(kAXPressAction, on: node) else {
                                try failPolicy("AXPress unavailable.", code: 4, policy: "LOCATE_ACTION_UNAVAILABLE")
                            }
                            route = "ax-press"
                            info = ["effectVerified": false]
                        } else {
                            try guardGroundingDispatch(target, birth: birth, origin: origin)
                            (route, info) = try bgClick(target, point, right: right, double: double, via: "auto") {
                                guard sameWindow(node, target), checkedClickElement(from: node, target: target) == current
                                else { try groundingChanged() }
                                try guardGroundingDispatch(target, birth: birth, origin: origin)
                            }
                        }
                    } else {
                        try guardGroundingDispatch(target, birth: birth, origin: origin)
                        (route, info) = try bgClick(target, point, right: right, double: double, via: "auto") {
                            try guardGroundingDispatch(target, birth: birth, origin: origin)
                        }
                    }
                    var receipt = plan.object
                    receipt["coords"] = "global"
                    receipt["effectVerified"] = false
                    receipt["clickRoute"] = route
                    receipt.merge(info) { current, _ in current }
                    receipt["pid"] = Int(target.pid)
                    receipt["windowId"] = Int(target.windowId)
                    receipt["lane"] = activeLane
                    receipt["background"] = true
                    receipt["globalEventsCreated"] = globalEventsCreated
                    receipt["globalEventsPosted"] = globalEventsPosted
                    out(receipt)
                }
            }
        }
    }
}
