import XCTest
@testable import IdentityProof

final class AgentUpgradePresentationTests: XCTestCase {
    func testGuideScopeTakeoverAndLatencyStrings() {
        XCTAssertEqual(AgentUpgradePresentation.guideBadge(enabled: true).text, "Guide")
        XCTAssertEqual(AgentUpgradePresentation.guideBadge(enabled: false).tone, .green)
        XCTAssertEqual(AgentUpgradePresentation.scopeSummary(allowedCount: 0, clipboardRead: true, clipboardWrite: true),
                       "不限制应用 · 剪贴板读写开")
        XCTAssertEqual(AgentUpgradePresentation.scopeSummary(allowedCount: 2, clipboardRead: false, clipboardWrite: false),
                       "允许 2 个应用 · 剪贴板关闭")
        XCTAssertEqual(AgentUpgradePresentation.takeoverSummary(takeoverPending: false, loopHistory: 0, agentMode: .open).text, "可派发")
        XCTAssertEqual(AgentUpgradePresentation.takeoverSummary(takeoverPending: true, loopHistory: 0, agentMode: .open).text, "用户接管中")
        XCTAssertEqual(AgentUpgradePresentation.takeoverSummary(takeoverPending: false, loopHistory: 3, agentMode: .open).text, "循环熔断")
        XCTAssertEqual(AgentUpgradePresentation.takeoverSummary(takeoverPending: false, loopHistory: 0, agentMode: .stopped).tone, .red)
        XCTAssertEqual(AgentUpgradePresentation.latencySummary(p50: nil, p95: nil, samples: 0), "延迟 · 尚无样本")
        let samples = [
            LatencyTelemetry.Sample(command: "click", totalMs: 10),
            LatencyTelemetry.Sample(command: "type", totalMs: 30),
        ]
        let line = AgentUpgradePresentation.compactLatency(from: samples)
        XCTAssertTrue(line.contains("p50"))
        XCTAssertTrue(line.contains("p95"))
    }

    func testGuideModeFileAndSessionPolicy() {
        XCTAssertTrue(GuideModeState.isEnabled(env: "guide", fileEnabled: false))
        XCTAssertTrue(GuideModeState.isEnabled(env: nil, fileEnabled: true))
        XCTAssertFalse(GuideModeState.isEnabled(env: "live", fileEnabled: false))
        let on = GuideModeState.apply("on", to: GuideModeState.Record(), now: 9)
        XCTAssertEqual(on?.enabled, true)
        XCTAssertEqual(GuideModeState.parse(on!.object)?.enabled, true)
        XCTAssertTrue(GuideSessionPolicy.permits(command: "ocr", guideMode: true))
        XCTAssertTrue(GuideSessionPolicy.permits(command: "dom", subcommand: "query", guideMode: true))
        XCTAssertFalse(GuideSessionPolicy.permits(command: "dom", subcommand: "click", guideMode: true))
        XCTAssertTrue(GuideSessionPolicy.permits(command: "mobile", subcommand: "devices", guideMode: true))
        XCTAssertFalse(GuideSessionPolicy.permits(command: "mobile", subcommand: "tap", guideMode: true))
        XCTAssertFalse(GuideSessionPolicy.permits(command: "key", guideMode: true))
    }
}
