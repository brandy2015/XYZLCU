import Foundation

@main
enum LinuxAbsorbedPolicyTest {
    static var passed = 0
    static var failed = 0

    static func check(_ cond: Bool, _ name: String) {
        if cond { passed += 1 }
        else { failed += 1; fputs("FAIL \(name)\n", stderr) }
    }

    static func main() {
        check(!OverlayCapturePolicy.includeInCapture(nil), "overlay default hidden")
        check(OverlayCapturePolicy.sharingTypeName(includeInCapture: false) == "none", "sharing none")
        check(OverlayCapturePolicy.includeInCapture("1"), "overlay debug visible")

        check(!UserTakeoverPolicy.mouseMovedBeyond(fromX: 0, fromY: 0, toX: 30, toY: 0), "30px exclusive")
        check(UserTakeoverPolicy.mouseMovedBeyond(fromX: 0, fromY: 0, toX: 31, toY: 0), "31px trips")
        let start = UserTakeoverPolicy.Sample(x: 0, y: 0)
        let moved = UserTakeoverPolicy.Sample(x: 40, y: 0)
        check(UserTakeoverPolicy.evaluate(enabled: true, background: true, agentMovedPointer: false,
                                          start: start, current: moved, lastAgent: nil) == .allow, "bg keeps user mouse")
        check(UserTakeoverPolicy.evaluate(enabled: true, background: false, agentMovedPointer: true,
                                          start: start, current: moved, lastAgent: start) == .mouseOverride, "fg override")
        check(OverlayCapturePolicy.excludeHelperWindowsFromDisplayCapture(includeInCapture: false), "exclude helpers")

        var detector = DoubleEscapeDetector(windowMilliseconds: 600)
        check(!detector.noteEscape(at: 1000), "first esc")
        check(detector.noteEscape(at: 1400), "double esc")

        var breaker = ActionLoopBreaker()
        check(breaker.admit(.init(kind: "click", x: 10, y: 10)) == .allow, "click 1")
        check(breaker.admit(.init(kind: "click", x: 11, y: 10)) == .allow, "click 2")
        check(breaker.admit(.init(kind: "click", x: 10, y: 11)) == .identicalClick, "click 3")
        var typer = ActionLoopBreaker()
        check(typer.admit(.init(kind: "type", text: "hello")) == .allow, "type 1")
        check(typer.admit(.init(kind: "type", text: "hello")) == .duplicateType, "type dup")

        let samples = [
            LatencyTelemetry.Sample(command: "observe", observeMs: 10, transportMs: 2, dispatchMs: 3, appResponseMs: 4, verifyMs: 1, totalMs: 20),
            LatencyTelemetry.Sample(command: "click", observeMs: 12, transportMs: 2, dispatchMs: 8, appResponseMs: 5, verifyMs: 2, totalMs: 29),
        ]
        check(LatencyTelemetry.aggregate(samples).count == 2, "aggregate count")
        check(LatencyTelemetry.formatTable(samples).contains("appResponse"), "table stages")

        if case .failure(.missingTarget) = PrivateCapturePolicy.admit(privateMode: true, hasWindowTarget: false, hasDisplay: false, hasRegion: false, usedDisplayFallback: false) {
            check(true, "private needs window")
        } else { check(false, "private needs window") }
        if case .success(let receipt) = PrivateCapturePolicy.admit(privateMode: true, hasWindowTarget: true, hasDisplay: false, hasRegion: false, usedDisplayFallback: false) {
            check(receipt["private"] as? Bool == true, "private ok")
        } else { check(false, "private ok") }

        let scoped = SessionScopePolicy.Scope(allowedBundleIds: ["com.apple.TextEdit"])
        check(SessionScopePolicy.permitsApp(bundleId: "com.apple.TextEdit", scope: scoped), "scope allow")
        check(!SessionScopePolicy.permitsApp(bundleId: "com.apple.Safari", scope: scoped), "scope deny")
        if case .failure(.namedClipboard) = SessionScopePolicy.admitClipboard(write: true, namedSession: true, strictLock: false, allowGlobal: false, scope: .init()) {
            check(true, "named clipboard")
        } else { check(false, "named clipboard") }

        let named = HybridRoutePolicy.Request(namedSession: true, background: true, strictLock: true, via: "auto")
        check(HybridRoutePolicy.plan(named) == [.accessibility], "named ax only")
        let bg = HybridRoutePolicy.Request(namedSession: false, background: true, strictLock: true, via: "auto")
        check(HybridRoutePolicy.plan(bg) == [.accessibility, .pid], "bg ax then pid")
        check(HybridRoutePolicy.containsCJK("你好"), "cjk detect")

        check(!GuideSessionPolicy.permits(command: "click", guideMode: true), "guide refuses click")
        check(GuideSessionPolicy.permits(command: "guide", guideMode: true), "guide allows point")

        if failed > 0 {
            fputs("absorbed policy tests: \(passed) passed, \(failed) failed\n", stderr)
            exit(1)
        }
        print("absorbed policy tests: \(passed) passed, 0 failed")
    }
}
