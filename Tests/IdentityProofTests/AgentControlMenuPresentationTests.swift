import XCTest
@testable import IdentityProof

final class AgentControlMenuPresentationTests: XCTestCase {
    func testDaemonPillStates() {
        XCTAssertEqual(AgentControlMenuPresentation.daemonPill(.running).text, "运行中")
        XCTAssertEqual(AgentControlMenuPresentation.daemonPill(.running).tone, .green)
        XCTAssertEqual(AgentControlMenuPresentation.daemonPill(.restarting).text, "重启中…")
        XCTAssertEqual(AgentControlMenuPresentation.daemonPill(.restarting).tone, .orange)
        XCTAssertEqual(AgentControlMenuPresentation.daemonPill(.stopped).tone, .red)
        XCTAssertEqual(AgentControlMenuPresentation.daemonPill(.stopped, keepalive: false).tone, .gray)
        XCTAssertEqual(AgentControlMenuPresentation.daemonPill(.checking).tone, .gray)
        XCTAssertEqual(AgentControlMenuPresentation.daemonPill(.stopped).text, "已停止")
        XCTAssertEqual(AgentControlMenuPresentation.sessionBadge(mode: .stopped, allowOnce: false).text, "已停")
        // Header pills stay short so they never truncate next to the title.
        for state in [AgentDaemonDisplayState.checking, .running, .restarting, .stopped] {
            XCTAssertLessThanOrEqual(AgentControlMenuPresentation.daemonPill(state).text.count, 4)
        }
    }

    func testSessionBadges() {
        XCTAssertEqual(AgentControlMenuPresentation.sessionBadge(mode: .open, allowOnce: false).text, "开放")
        XCTAssertEqual(AgentControlMenuPresentation.sessionBadge(mode: .confirm, allowOnce: false).text, "待确认")
        XCTAssertEqual(AgentControlMenuPresentation.sessionBadge(mode: .confirm, allowOnce: true).text, "已允许")
        XCTAssertEqual(AgentControlMenuPresentation.sessionBadge(mode: .takeover, allowOnce: false).text, "接管")
        XCTAssertEqual(AgentControlMenuPresentation.sessionBadge(mode: .stopped, allowOnce: false).tone, .red)
    }

    func testIdleRecordShowsNoRowsAndActiveRecordShowsCompactRows() {
        let idle = AgentControlRecord()
        XCTAssertTrue(AgentControlMenuPresentation.isIdle(idle))
        XCTAssertTrue(AgentControlMenuPresentation.detailRows(idle).isEmpty)
        let active = AgentControlRecord(session: "demo", windowID: 42, app: "Safari",
                                        lastAction: "scroll", lastResult: "ok", lastRef: "#3")
        XCTAssertFalse(AgentControlMenuPresentation.isIdle(active))
        XCTAssertEqual(AgentControlMenuPresentation.detailRows(active), [
            .init(label: "会话", value: "demo"),
            .init(label: "窗口", value: "Safari #42"),
            .init(label: "动作", value: "scroll #3"),
            .init(label: "结果", value: "ok"),
        ])
        let partial = AgentControlRecord(lastResult: "uncertain")
        XCTAssertEqual(AgentControlMenuPresentation.detailRows(partial), [.init(label: "结果", value: "uncertain")])
    }

    func testSpeedTitlesAndHintsCoverEveryTier() {
        XCTAssertEqual(AgentControlMenuPresentation.speedOrder, SpeedProfile.allCases)
        XCTAssertEqual(AgentControlMenuPresentation.speedOrder.map(AgentControlMenuPresentation.speedTitle),
                       ["常规", "快速", "极速", "瞬时", "超瞬"])
        XCTAssertEqual(AgentControlMenuPresentation.speedHint(.turbo), "极速 · 高频操作与低延迟")
        XCTAssertEqual(AgentControlMenuPresentation.speedHint(.hyper), "超瞬 · 机器速度，零等待")
        XCTAssertEqual(Set(SpeedProfile.allCases.map(AgentControlMenuPresentation.speedHint)).count, 5)
    }

    func testRelaunchArgumentsKeepBundlePathAsSeparateArgument() {
        let path = "/tmp/Some Dir/XYZLCU Agent.app"
        let args = AgentControlMenuPresentation.relaunchArguments(bundlePath: path)
        XCTAssertEqual(AgentControlMenuPresentation.relaunchShell, "/bin/sh")
        XCTAssertEqual(args.last, path)
        XCTAssertTrue(args[1].contains("sleep 0.4"))
        XCTAssertTrue(args[1].contains("/usr/bin/open -n \"$1\""))
        XCTAssertFalse(args[1].contains(path), "the path is never interpolated into the shell script")
    }
}
