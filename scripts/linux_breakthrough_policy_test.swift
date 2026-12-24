import Foundation

@main
enum LinuxBreakthroughPolicyTest {
    static var passed = 0
    static var failed = 0

    static func check(_ cond: Bool, _ name: String) {
        if cond { passed += 1 }
        else { failed += 1; fputs("FAIL \(name)\n", stderr) }
    }

    static func main() {
        switch BackgroundControlPolicy.planRestore(minimized: true, restoreRequested: false) {
        case .failure(let error): check(error == .minimized, "minimized refused")
        case .success: check(false, "minimized refused")
        }
        switch BackgroundControlPolicy.planRestore(minimized: true, restoreRequested: true) {
        case .success(let plan): check(plan.needsRestore && plan.reMinimizeAfter, "restore plan")
        case .failure: check(false, "restore plan")
        }
        check(BackgroundControlPolicy.clickAction(right: false, confirm: false, actions: ["AXPress"]) == .press, "ax press")
        check(BackgroundControlPolicy.clickAction(right: true, confirm: false, actions: ["AXShowMenu"]) == .showMenu, "ax menu")
        check(BackgroundControlPolicy.scrollRoute(axWritable: true, namedSession: true, via: "auto") == .axScrollbar, "named ax scroll")
        check(BackgroundControlPolicy.scrollRoute(axWritable: false, namedSession: true, via: "auto") == .refused, "named refuses pid scroll")
        switch BackgroundControlPolicy.admitRoute(via: "pid", namedSession: true, background: true) {
        case .failure(let error): check(error == .namedPIDRefused, "named pid refused")
        case .success: check(false, "named pid refused")
        }

        switch VisionOCRPolicy.parseLanguages(nil) {
        case .success(let langs): check(langs == ["zh-Hans", "en-US"], "default ocr langs")
        case .failure: check(false, "default ocr langs")
        }
        let box = VisionOCRPolicy.boxes(normalizedX: 0.1, normalizedY: 0.8, normalizedW: 0.2, normalizedH: 0.2,
                                        imageWidth: 100, imageHeight: 100, windowOriginX: 50, windowOriginY: 80,
                                        windowWidth: 100, windowHeight: 100)
        check(abs((box?.window.y ?? -1) - 0) < 0.001, "vision top-left y")
        check(abs((box?.global.x ?? -1) - 60) < 0.001, "global x")
        let save = VisionOCRPolicy.Block(text: "Save", confidence: 0.9,
                                         window: .init(x: 1, y: 2, w: 10, h: 8),
                                         global: .init(x: 11, y: 12, w: 10, h: 8))
        switch VisionOCRPolicy.uniqueHit([save], query: "Save", contains: false, minConfidence: 0.3) {
        case .success(let hit): check(hit.text == "Save", "ocr unique")
        case .failure: check(false, "ocr unique")
        }

        check(BrowserDOMPolicy.isLoopbackHost("127.0.0.1"), "loopback")
        check(!BrowserDOMPolicy.isLoopbackHost("1.1.1.1"), "remote refused")
        switch BrowserDOMPolicy.admit(subcommand: .click, guideMode: true, namedSession: false,
                                      safariEnabled: true, allowEval: false, browser: .chrome,
                                      bundleId: "com.google.Chrome", allowedBundleIds: []) {
        case .failure(let error): check(error == .guideRefused, "guide dom click")
        case .success: check(false, "guide dom click")
        }
        switch BrowserDOMPolicy.admit(subcommand: .query, guideMode: true, namedSession: false,
                                      safariEnabled: true, allowEval: false, browser: .chrome,
                                      bundleId: "com.google.Chrome", allowedBundleIds: []) {
        case .success: check(true, "guide dom query")
        case .failure: check(false, "guide dom query")
        }
        switch BrowserDOMPolicy.parsePort("9222") {
        case .success(let port): check(port == 9222, "cdp port")
        case .failure: check(false, "cdp port")
        }

        switch MobileControlPolicy.build(platform: .android, subcommand: .tap, device: "emulator-5554", x: 10, y: 20) {
        case .success(let invocation):
            check(invocation.argv == ["adb", "-s", "emulator-5554", "shell", "input", "tap", "10", "20"], "adb tap")
        case .failure: check(false, "adb tap")
        }
        switch MobileControlPolicy.build(platform: .ios, subcommand: .devices, device: nil) {
        case .success(let invocation):
            check(invocation.argv == ["xcrun", "simctl", "list", "devices", "--json"], "simctl devices")
        case .failure: check(false, "simctl devices")
        }
        switch MobileControlPolicy.build(platform: .ios, subcommand: .tap, device: "booted", x: 1, y: 2) {
        case .failure(let error): check(error == .iosInputUnavailable, "ios tap refused without idb")
        case .success: check(false, "ios tap refused without idb")
        }
        switch MobileControlPolicy.admit(subcommand: .tap, guideMode: true, namedSession: false) {
        case .failure(let error): check(error == .guideRefused, "guide mobile tap")
        case .success: check(false, "guide mobile tap")
        }
        switch MobileControlPolicy.admit(subcommand: .devices, guideMode: true, namedSession: false) {
        case .success: check(true, "guide mobile devices")
        case .failure: check(false, "guide mobile devices")
        }

        check(GuideSessionPolicy.permits(command: "ocr", guideMode: true), "guide ocr")
        check(!GuideSessionPolicy.permits(command: "key", guideMode: true), "guide key")
        check(GuideModeState.isEnabled(env: "guide", fileEnabled: false), "env guide")
        check(AgentUpgradePresentation.guideBadge(enabled: true).text == "Guide", "guide badge")
        check(AgentUpgradePresentation.latencySummary(p50: nil, p95: nil, samples: 0).contains("尚无样本"), "latency empty")
        check(CLIOptionValuePolicy.breakthroughValuedOptions.contains("--lang"), "lang option")

        if failed > 0 {
            fputs("breakthrough policy tests: \(passed) passed, \(failed) failed\n", stderr)
            exit(1)
        }
        print("breakthrough policy tests: \(passed) passed, 0 failed")
    }
}
