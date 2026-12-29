import AppKit
import ApplicationServices
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// Keep the original AX object throughout a move, resize and raise. A
/// successful setter is not a readback and must not trigger a second setter
/// on an unexpected window or after a human has started dragging.
private struct WindowMoveTarget {
    let app: NSRunningApplication
    let window: AXUIElement
    let target: BGTarget
    let birth: String
    let title: String?

    static func select(_ root: AXUIElement, title: String?) throws -> AXUIElement {
        if title == nil {
            if let pinned = bgCache, pinned.locked {
                guard let window = pinned.axWin else { try groundingChanged() }
                return window
            }
            for attribute in [kAXFocusedWindowAttribute, kAXMainWindowAttribute] {
                if let window = try boundedLegacyOptionalElement(root, attribute, operation: "movewin") {
                    return window
                }
            }
        }
        let windows = try boundedLegacyAttribute(root, kAXWindowsAttribute, remaining: LegacyAXBudget.children,
                                                 width: LegacyAXBudget.children, operation: "movewin")
        var match: AXUIElement?
        for window in windows {
            try checkCommandDeadline()
            if let title {
                var raw: CFTypeRef?
                let status = AXUIElementCopyAttributeValue(window, kAXTitleAttribute as CFString, &raw)
                if status == .noValue || status == .attributeUnsupported { continue }
                guard status == .success, let text = raw as? String else {
                    try failPolicy("Window titles unavailable. No window moved.", code: 5, policy: "WINDOW_TITLE_UNAVAILABLE")
                }
                if !text.localizedCaseInsensitiveContains(title) { continue }
            }
            guard match == nil else {
                try failPolicy("Multiple windows match. Choose a unique title.", code: 4, policy: "WINDOW_AMBIGUOUS")
            }
            match = window
        }
        guard let match else { try fail("No matching window.", code: 4) }
        return match
    }

    init(root: AXUIElement, app: NSRunningApplication, title: String?) throws {
        self.app = app
        self.title = title
        window = try Self.select(root, title: title)
        guard let id = axWindowId(window), let original = bgElementRect(window),
              let info = cgWindowInfo(id), info[kCGWindowOwnerPID as String] as? Int32 == app.processIdentifier,
              WindowMovePolicy.matches(cgBounds(info), original) else { try groundingChanged() }
        let locked = bgCache?.locked == true
        if locked && bgCache?.windowId != id { try groundingChanged() }
        target = BGTarget(pid: app.processIdentifier, app: app, appName: app.xName ?? "", windowId: id,
                          frame: original, title: str(window, kAXTitleAttribute) ?? "", locked: locked)
        birth = try groundingBirth(target)
    }

    @discardableResult
    func check(_ expected: CGRect, after stage: String? = nil, previous: CGRect? = nil) throws -> (CGRect, Int) {
        func unverified(_ reason: String) throws -> Never {
            guard let stage else { try groundingChanged() }
            try failPolicy("Window \(reason) after \(stage). Inspect before continuing.", code: 5,
                           policy: "WINDOW_MOVE_UNVERIFIED")
        }
        // Read-only retries for the old frame only. The setter is outside
        // this loop and a third position or a missing identity is terminal.
        for sample in 1...5 {
            if sample > 1 { try waitForPointer(16) }
            try guardPointerFree()
            try guardGuideSession("movewin")
            try guardUnlocked()
            try guardOngoingAgentMutation()
            var owner: pid_t = 0
            guard !app.isTerminated, try groundingBirth(target) == birth,
                  AXUIElementGetPid(window, &owner) == .success, owner == target.pid,
                  axWindowId(window) == target.windowId,
                  title.map({ str(window, kAXTitleAttribute)?.localizedCaseInsensitiveContains($0) == true }) ?? true,
                  let actual = bgElementRect(window), let info = cgWindowInfo(target.windowId),
                  info[kCGWindowOwnerPID as String] as? Int32 == owner,
                  info[kCGWindowIsOnscreen as String] as? Bool == true else { try unverified("identity unavailable") }
            try guardActivation(app)
            try guardQuickActionReview()
            try checkCommandDeadline()
            switch WindowMovePolicy.readback(ax: actual, server: cgBounds(info), expected: expected, previous: previous) {
            case .verified: return (actual, sample)
            case .pending: continue
            case .changed: try unverified("geometry changed")
            }
        }
        try unverified("geometry still pending")
    }

    func apply(_ plan: WindowMovePolicy.Plan) throws {
        var pt = plan.positioned.origin
        var sz = plan.target.size
        // Preflight both requested attributes before the first write.
        guard let position = AXValueCreate(.cgPoint, &pt), let size = AXValueCreate(.cgSize, &sz),
              !plan.moves || axSettable(window, kAXPositionAttribute),
              !plan.resizes || axSettable(window, kAXSizeAttribute) else {
            try failPolicy("Cannot verify all requested window attributes are writable. No window moved.",
                           code: 4, policy: "WINDOW_GEOMETRY_UNAVAILABLE")
        }
        try check(plan.initial)
        let displays = activeDisplays().map(CGDisplayBounds)
        guard WindowMovePolicy.reachable(plan.positioned, on: displays),
              WindowMovePolicy.reachable(plan.target, on: displays) else {
            try failPolicy("Display layout changed. No window moved.", code: 4,
                           policy: WindowMovePolicy.Failure.unreachable.rawValue)
        }
        var positionSamples = 0, sizeSamples = 0
        if plan.moves {
            try guardPointerFree()
            guard try optionalDeadlineAXSet(window, kAXPositionAttribute as CFString, position) else {
                try failPolicy("Position was refused. Inspect the window.", code: 5, policy: "WINDOW_MOVE_UNVERIFIED")
            }
            positionSamples = try check(plan.positioned, after: "position", previous: plan.initial).1
        }
        if plan.resizes {
            guard WindowMovePolicy.reachable(plan.target, on: activeDisplays().map(CGDisplayBounds)),
                  axSettable(window, kAXSizeAttribute) else {
                try failPolicy("Cannot safely resize. Inspect the current position.", code: 5,
                               policy: "WINDOW_MOVE_UNVERIFIED")
            }
            try guardPointerFree()
            guard try optionalDeadlineAXSet(window, kAXSizeAttribute as CFString, size) else {
                try failPolicy("Size was refused. Inspect the current position.", code: 5, policy: "WINDOW_MOVE_UNVERIFIED")
            }
            sizeSamples = try check(plan.target, after: "resize", previous: plan.positioned).1
        }
        let raised = try performOptionalAXAction(kAXRaiseAction, on: window)
        try check(plan.target, after: "raise")
        let activated = app.activate(options: [])
        let last = try check(plan.target, after: "activation").0
        let measured = ["x": Int(last.minX), "y": Int(last.minY), "w": Int(last.width), "h": Int(last.height)]
        out(["app": target.appName, "windowId": Int(target.windowId), "title": str(window, kAXTitleAttribute) ?? "",
             "frame": measured, "verified": true, "verification": "window-geometry",
             "positionSamples": positionSamples, "sizeSamples": sizeSamples,
             "raiseAccepted": raised, "activationAccepted": activated])
    }
}

func moveWindow(_ name: String, x: Double, y: Double, width: Double?, height: Double?, title: String?) throws {
    guard [x, y].allSatisfy({ $0.isFinite && abs($0) <= Double(Int32.max) }),
          [width, height].compactMap({ $0 }).allSatisfy({ $0.isFinite && $0 >= 1 && $0 <= Double(Int32.max) }) else {
        try failPolicy("Invalid window position or dimensions.", code: 4, policy: WindowMovePolicy.Failure.invalid.rawValue)
    }
    try guardPointerFree()
    let (root, app) = try axRoot(name)
    try guardActivation(app)
    let selected = try WindowMoveTarget(root: root, app: app, title: title)
    let plan: WindowMovePolicy.Plan
    do {
        plan = try WindowMovePolicy.plan(from: selected.target.frame, x: x, y: y,
                                         width: width.map { CGFloat($0) }, height: height.map { CGFloat($0) },
                                         displays: activeDisplays().map(CGDisplayBounds))
    } catch let error as WindowMovePolicy.Failure {
        try failPolicy("Invalid geometry or unreachable window top. No window moved.", code: 4, policy: error.rawValue)
    }
    try withGroundingTransaction(selected.target, click: true, birth: selected.birth) {
        try selected.apply(plan)
    }
}
