import AppKit
import CoreGraphics
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

func executeStrokeCommand(dragShorthand: Bool) throws {
    let pointsRaw = option("--points")
    let steps: Int
    switch StrokePathPolicy.parseSteps(option("--steps")) {
    case .failure(let error): try failPolicy("stroke refused: \(error.rawValue)", code: 4, policy: error.rawValue)
    case .success(let value): steps = value
    }
    let duration: Int
    switch StrokePathPolicy.parseDuration(option("--duration-ms") ?? option("--duration")) {
    case .failure(let error): try failPolicy("stroke refused: \(error.rawValue)", code: 4, policy: error.rawValue)
    case .success(let value): duration = value
    }
    let appHint = option("--app") ?? explicitGlobalApp
    let windowTitle = option("--window-title")
    let waypoints: [StrokePathPolicy.Point]
    if dragShorthand && pointsRaw == nil {
        try need(4, "drag x1 y1 x2 y2 | drag --background --points \"x1,y1;x2,y2\"")
        switch StrokePathPolicy.parseDrag(x1: try dbl(args[0]), y1: try dbl(args[1]),
                                          x2: try dbl(args[2]), y2: try dbl(args[3])) {
        case .failure(let error): try failPolicy("drag refused: \(error.rawValue)", code: 4, policy: error.rawValue)
        case .success(let value): waypoints = value
        }
        args.removeFirst(min(4, args.count))
    } else {
        switch StrokePathPolicy.parsePoints(pointsRaw ?? args.first) {
        case .failure(let error): try failPolicy("stroke refused: \(error.rawValue)", code: 4, policy: error.rawValue)
        case .success(let value): waypoints = value
        }
        if pointsRaw == nil, !args.isEmpty { args.removeFirst() }
    }
    try rejectUnknownOptions(dragShorthand ? "drag" : "stroke")
    switch StrokePathPolicy.plan(points: waypoints, steps: steps, durationMs: duration) {
    case .failure(let error):
        try failPolicy("stroke refused: \(error.rawValue)", code: 4, policy: error.rawValue)
    case .success(let plan):
        if bgMode {
            let t = try bgTarget(appHint: appHint, titleHint: windowTitle)
            try withBackgroundWindowRestore(t) {
                try postBackgroundStroke(t, plan)
            }
            bgOut(t, "pid-stroke", [
                "points": plan.waypoints.map(\.object),
                "samples": plan.samples.count,
                "steps": plan.steps,
                "durationMs": plan.durationMs,
                "cursorMoved": false,
                "lane": activeLane,
            ])
            return
        }
        try guardUnlocked()
        try guardGlobalInput()
        try postForegroundStroke(plan)
        out(["ok": true, "route": "events-hid", "samples": plan.samples.count, "steps": plan.steps])
    }
}

func postBackgroundStroke(_ t: BGTarget, _ plan: StrokePathPolicy.Plan) throws {
    if namedAgentSession != nil || commandFocusLock != nil {
        try failPolicy("Named/focus sessions refuse PID stroke fallback", code: 4,
                       policy: BackgroundControlPolicy.Failure.namedAXOnly.rawValue)
    }
    try bgEnsureKeyWindow(t)
    let delay = plan.durationMs > 0 ? max(1, plan.durationMs / max(plan.samples.count, 1)) : max(stepDelay, 1)
    func point(_ sample: StrokePathPolicy.Point) throws -> CGPoint {
        try bgGlobal(t, sample.x, sample.y)
    }
    func ev(_ type: CGEventType, _ g: CGPoint) {
        guard let e = CGEvent(mouseEventSource: bgSource, mouseType: type, mouseCursorPosition: g, mouseButton: .left) else { return }
        stampPIDTarget(e, pid: t.pid, windowId: t.windowId)
        lastInputAt = Date()
        e.postToPid(t.pid)
    }
    try guardUserTakeover(mutating: true)
    let start = try point(plan.samples[0])
    ev(.mouseMoved, start)
    ev(.leftMouseDown, start)
    for sample in plan.samples.dropFirst() {
        try checkCommandDeadline()
        ev(.leftMouseDragged, try point(sample))
        sleepMs(delay)
    }
    ev(.leftMouseUp, try point(plan.samples.last!))
}

func postForegroundStroke(_ plan: StrokePathPolicy.Plan) throws {
    let delay = plan.durationMs > 0 ? max(1, plan.durationMs / max(plan.samples.count, 1)) : SpeedProfile.dragStepDelay(profile: activeSpeedProfile, stepDelay: stepDelay)
    let start = CGPoint(x: plan.samples[0].x, y: plan.samples[0].y)
    try mouse(.mouseMoved, start)
    try mouse(.leftMouseDown, start)
    var last = start
    do {
        for sample in plan.samples.dropFirst() {
            let next = CGPoint(x: sample.x, y: sample.y)
            try mouse(.leftMouseDragged, next)
            last = next
            sleepMs(delay)
        }
    } catch let error as XErr where error.policyCode == "COMMAND_DEADLINE_EXPIRED" {
        try mouse(.leftMouseUp, last)
        throw error
    }
    try mouse(.leftMouseUp, CGPoint(x: plan.samples.last!.x, y: plan.samples.last!.y))
}
