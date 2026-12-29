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
    guard args.isEmpty else {
        try failPolicy("Unexpected stroke coordinates or arguments.", code: 1, policy: "ARGUMENT_ERROR")
    }
    switch StrokePathPolicy.plan(points: waypoints, steps: steps, durationMs: duration) {
    case .failure(let error):
        try failPolicy("stroke refused: \(error.rawValue)", code: 4, policy: error.rawValue)
    case .success(let plan):
        if bgMode {
            try guardUnlocked()
            try guardPointerFree()
            let t = try bgTarget(appHint: appHint, titleHint: windowTitle)
            try guardPointerFree()
            try withBackgroundWindowRestore(t) {
                try postBackgroundStroke(t, plan)
            }
            bgOut(t, "pid-stroke", [
                "points": plan.waypoints.map(\.object),
                "samples": plan.samples.count,
                "steps": plan.steps,
                "durationMs": plan.durationMs,
                "verified": false,
                "reason": "PID event posting has no application acknowledgement",
                "lane": activeLane,
            ])
            return
        }
        try guardUnlocked()
        try guardGlobalInput()
        try postForegroundStroke(plan)
        out(["ok": true, "route": "events-hid", "samples": plan.samples.count, "steps": plan.steps,
             "verified": false, "reason": "HID event posting has no application acknowledgement"])
    }
}

/// Explicit duration is measured from the press. Schedule each sample against
/// the same clock so target validation time does not accumulate per step.
private func dispatchStroke(_ plan: StrokePathPolicy.Plan, fallbackMs: Int,
                            wait: (Int) throws -> Void = waitForPointer,
                            resolve: (StrokePathPolicy.Point) throws -> CGPoint,
                            press: (CGPoint) throws -> Void,
                            drag: (CGPoint) throws -> Void,
                            release: (CGPoint) throws -> Void) throws {
    var pressedAt: Int64?
    try plan.dispatch(resolve: resolve, press: { point in
        try press(point)
        pressedAt = SocketExchangeBudget.monotonicMilliseconds()
    }, beforeDrag: { step in
        if let offset = plan.dragOffsetMs(at: step) {
            guard let pressedAt else {
                try failPolicy("Monotonic clock unavailable.", code: 75, policy: "POINTER_CLOCK_UNAVAILABLE")
            }
            let elapsed = try pointerClockMs() - pressedAt
            try wait(Int(max(0, Int64(offset) - elapsed)))
        } else {
            try wait(fallbackMs)
        }
    }, drag: drag, mayReleaseAfter: mayReleasePointer, release: release)
    try checkCommandDeadline()
}

func postBackgroundStroke(_ t: BGTarget, _ plan: StrokePathPolicy.Plan) throws {
    let pointer = try PIDPointerTarget(t)
    func ev(_ type: CGEventType, _ g: CGPoint) throws {
        let e = CGEvent(mouseEventSource: bgSource, mouseType: type, mouseCursorPosition: g, mouseButton: .left)
        try pointer.send(e, release: type == .leftMouseUp)
    }
    try dispatchStroke(plan, fallbackMs: max(stepDelay, 1), wait: pointer.wait, resolve: { sample in
        try checkCommandDeadline()
        return try bgGlobal(in: pointer.frame, sample.x, sample.y)
    }, press: { start in
        try pointer.prepare()
        try ev(.mouseMoved, start)
        try ev(.leftMouseDown, start)
    }, drag: { next in
        try ev(.leftMouseDragged, next)
    }, release: { last in
        try ev(.leftMouseUp, last)
    })
}

func postForegroundStroke(_ plan: StrokePathPolicy.Plan) throws {
    let delay = SpeedProfile.dragStepDelay(profile: activeSpeedProfile, stepDelay: stepDelay)
    let displays = activeDisplays().map(CGDisplayBounds)
    try dispatchStroke(plan, fallbackMs: delay, wait: {
        try waitForPointer($0, ownedButtons: [CGMouseButton.left.rawValue])
    }, resolve: { sample in
        try checkCommandDeadline()
        return try pointerPosition(x: sample.x, y: sample.y, displays: displays)
    }, press: { start in
        try mouse(.mouseMoved, start)
        try mouse(.leftMouseDown, start)
    }, drag: { next in
        try mouse(.leftMouseDragged, next)
    }, release: { last in
        try mouse(.leftMouseUp, last)
    })
}
