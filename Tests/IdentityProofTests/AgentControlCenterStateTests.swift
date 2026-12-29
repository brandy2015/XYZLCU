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

    func testConfirmationCannotDowngradeStopOrTakeover() throws {
        for mode in [AgentControlMode.stopped, .takeover] {
            var record = AgentControlRecord(mode: mode, speed: .turbo)
            for command in ["confirm-on", "allow", "deny", "takeover", "allow"] {
                record = try XCTUnwrap(AgentControlCenterState.apply(command, to: record, now: 1))
                XCTAssertEqual(record.mode, mode)
                XCTAssertEqual(record.speed, .turbo)
                XCTAssertFalse(record.allowOnce)
                XCTAssertNotEqual(AgentControlCenterState.admit(mutation: true, record: record), .allow)
            }
            let stop = try XCTUnwrap(AgentControlCenterState.apply("stop", to: record, now: 2))
            XCTAssertEqual(stop.mode, .stopped)
            XCTAssertEqual(AgentControlCenterState.apply("resume", to: stop, now: 3)?.mode, .open)
        }
    }
}

extension AgentControlCenterStateTests {
    func testSpeedFieldAbsentDefaultsToNormalAndKeepsOldShape() throws {
        let legacy: [String: Any] = ["schema": AgentControlCenterState.schema, "mode": "open"]
        let record = try XCTUnwrap(AgentControlRecord.parse(legacy))
        XCTAssertNil(record.speed)
        XCTAssertEqual(record.speed ?? .normal, .normal)
        XCTAssertNil(record.object["speed"], "untouched records do not gain a speed key")
        let unknown = try XCTUnwrap(AgentControlRecord.parse(["schema": AgentControlCenterState.schema, "mode": "open", "speed": "warp"]))
        XCTAssertNil(unknown.speed)
        let wrongType = try XCTUnwrap(AgentControlRecord.parse(["schema": AgentControlCenterState.schema, "mode": "open", "speed": 2]))
        XCTAssertNil(wrongType.speed)
    }

    func testSpeedSelectionRoundTripsAndSurvivesControlCommands() throws {
        for profile in SpeedProfile.allCases {
            let command = AgentControlCenterState.speedCommandPrefix + profile.rawValue
            XCTAssertEqual(AgentControlCenterState.speedSelection(command), profile)
        }
        XCTAssertNil(AgentControlCenterState.speedSelection("speed-warp"))
        XCTAssertEqual(SpeedProfile.allCases.map(\.rawValue), ["normal", "fast", "turbo", "instant", "hyper"])
        XCTAssertEqual(AgentControlCenterState.speedSelection("speed-instant"), .instant)
        XCTAssertNil(AgentControlCenterState.speedSelection("resume"))
        let stopped = try XCTUnwrap(AgentControlCenterState.apply("emergency-stop", to: AgentControlRecord(), now: 1))
        let instant = AgentControlCenterState.setSpeed(.instant, in: stopped, now: 3)
        XCTAssertEqual(instant.speed, .instant)
        XCTAssertEqual(instant.object["speed"] as? String, "instant")
        XCTAssertEqual(AgentControlRecord.parse(instant.object)?.speed, .instant)
        let fast = AgentControlCenterState.setSpeed(.fast, in: stopped, now: 2)
        XCTAssertEqual(fast.mode, .stopped, "changing speed never changes the control mode")
        XCTAssertEqual(fast.speed, .fast)
        XCTAssertEqual(fast.object["speed"] as? String, "fast")
        let parsed = try XCTUnwrap(AgentControlRecord.parse(fast.object))
        XCTAssertEqual(parsed, fast)
        let resumed = try XCTUnwrap(AgentControlCenterState.apply("resume", to: fast, now: 3))
        XCTAssertEqual(resumed.speed, .fast, "control commands preserve the UI speed")
        XCTAssertEqual(AgentControlCenterState.consumeAllow(fast).speed, .fast)
    }
}
