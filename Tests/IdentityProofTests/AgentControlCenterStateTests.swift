import XCTest
@testable import IdentityProof

final class AgentControlCenterStateTests: XCTestCase {
    func testDefaultOpenAdmitsMutations() {
        let record = AgentControlRecord()
        XCTAssertEqual(AgentControlCenterState.admit(mutation: true, record: record), .allow)
        XCTAssertEqual(AgentControlCenterState.admit(mutation: false, record: record), .allow)
    }

    func testConfirmRequiresOneShotAllow() throws {
        var record = try XCTUnwrap(AgentControlCenterState.apply("confirm-on", to: AgentControlRecord(), now: 1))
        XCTAssertEqual(AgentControlCenterState.admit(mutation: true, record: record), .refuse("AGENT_CONFIRMATION_REQUIRED"))
        record = try XCTUnwrap(AgentControlCenterState.apply("allow", to: record, now: 2))
        XCTAssertEqual(AgentControlCenterState.admit(mutation: true, record: record), .allow)
        record = AgentControlCenterState.consumeAllow(record)
        XCTAssertEqual(AgentControlCenterState.admit(mutation: true, record: record), .refuse("AGENT_CONFIRMATION_REQUIRED"))
    }

    func testDenyTakeoverAndStopRefuseMutationsButReadsPass() throws {
        for command in ["deny", "takeover", "stop"] {
            let record = try XCTUnwrap(AgentControlCenterState.apply(command, to: AgentControlRecord(), now: 3))
            XCTAssertNotEqual(AgentControlCenterState.admit(mutation: true, record: record), .allow)
            XCTAssertEqual(AgentControlCenterState.admit(mutation: false, record: record), .allow)
        }
        let stopped = try XCTUnwrap(AgentControlCenterState.apply("emergency-stop", to: AgentControlRecord(), now: 4))
        XCTAssertEqual(AgentControlCenterState.admit(mutation: true, record: stopped), .refuse("AGENT_EMERGENCY_STOP"))
        let resumed = try XCTUnwrap(AgentControlCenterState.apply("resume", to: stopped, now: 5))
        XCTAssertEqual(resumed.mode, .open)
    }

    func testParseRejectsUnknownSchemaAndClipsMetadata() {
        XCTAssertNil(AgentControlRecord.parse(["schema": "other", "mode": "open"]))
        let parsed = AgentControlRecord.parse([
            "schema": AgentControlCenterState.schema,
            "mode": "stopped",
            "session": String(repeating: "s", count: 120),
            "lastAction": "press",
            "lastResult": "uncertain",
            "lastRef": "#3",
        ])
        XCTAssertEqual(parsed?.mode, .stopped)
        XCTAssertEqual(parsed?.session.count, 80)
        XCTAssertEqual(parsed?.lastRef, "#3")
    }
}
