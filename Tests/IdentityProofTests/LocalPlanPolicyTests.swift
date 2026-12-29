import XCTest
@testable import IdentityProof

final class LocalPlanPolicyTests: XCTestCase {
    func testWaitIntervalsRejectInvalidOrOverflowingInputsBeforeActions() throws {
        for key in ["timeout_ms", "pollMs"] {
            for raw in ["true", "null", "1e100", "9223372036854775808", "25.1", #""abc""#, "-1", "[]"] {
                let json = #"[{"op":"sleep","argv":["0"]},{"op":"wait_for_window","app":"Sample","\#(key)":\#(raw)}]"#
                XCTAssertEqual(LocalPlanPolicy.parseJSON(json), .failure(.invalidWait), "\(key) \(raw)")
            }
        }
        let valid = try LocalPlanPolicy.parseArgv(["wait_for_text", "ok", "--poll-ms", "20",
                                                   "--timeout-ms", "100"]).get()
        XCTAssertEqual(valid.pollMs, 20)
        XCTAssertEqual(valid.timeoutMs, 100)
        for suffix in [["--poll-ms"], ["--timeout-ms", "-1"], ["--poll-ms", "1e3"]] {
            XCTAssertEqual(LocalPlanPolicy.parseArgv(["wait_for_text", "ok"] + suffix), .failure(.invalidWait))
        }
        let literal = try LocalPlanPolicy.parseArgv(["type", "--", "--timeout-ms", "--poll-ms"]).get()
        XCTAssertEqual(literal.argv, ["--", "--timeout-ms", "--poll-ms"])
    }

    func testInvalidRegexIsNeverEvidenceOfAbsence() {
        XCTAssertFalse(LocalPlanPolicy.textMatches("any", text: nil, regex: "(", gone: true))
        XCTAssertEqual(LocalPlanPolicy.parseJSON(#"[{"op":"assert_text","regex":"(","gone":true}]"#),
                       .failure(.invalidWait))
    }

    func testPlanMustNotCoerceControlBooleansOrDropMalformedArguments() {
        XCTAssertEqual(LocalPlanPolicy.parseJSON(#"{"stop_on_error":0,"steps":["sleep 1"]}"#), .failure(.invalidPlan))
        XCTAssertEqual(LocalPlanPolicy.parseJSON(#"[{"op":"sleep","argv":[0]}]"#), .failure(.invalidPlan))
        XCTAssertEqual(LocalPlanPolicy.parseJSON(#"[{"op":"assert_text","text":"x","gone":1}]"#), .failure(.invalidWait))
        XCTAssertEqual(LocalPlanPolicy.parseJSON(#"[{"op":"assert_element","role":"button","enabled":"false"}]"#),
                       .failure(.invalidWait))
    }

    func testJSONPlanParsesWaitAssertAndClick() {
        let raw = """
        {"stop_on_error":true,"steps":[
          {"op":"click","role":"AXButton","title":"Save","background":true},
          {"op":"wait_for_text","text":"Saved","timeout_ms":1500,"poll_ms":50},
          {"op":"assert_element","role":"AXButton","title":"Save","enabled":true}
        ]}
        """
        switch LocalPlanPolicy.parseJSON(raw) {
        case .success(let plan):
            XCTAssertEqual(plan.steps.count, 3)
            XCTAssertEqual(plan.steps[0].kind, .action)
            XCTAssertEqual(plan.steps[0].op, "click")
            XCTAssertEqual(plan.steps[1].kind, .waitForText)
            XCTAssertEqual(plan.steps[1].timeoutMs, 1500)
            XCTAssertEqual(plan.steps[2].kind, .assertElement)
            XCTAssertTrue(plan.stopOnError)
        case .failure(let error):
            XCTFail("parse \(error)")
        }
    }

    func testWaitAndAssertMatchingSupportsRegexAndGone() {
        XCTAssertTrue(LocalPlanPolicy.textMatches("Status: Saved", text: "Saved", regex: nil, gone: false))
        XCTAssertTrue(LocalPlanPolicy.textMatches("abc-42", text: nil, regex: "abc-[0-9]+", gone: false))
        XCTAssertTrue(LocalPlanPolicy.textMatches("idle", text: "Saved", regex: nil, gone: true))
        XCTAssertFalse(LocalPlanPolicy.textMatches("Saved", text: "Saved", regex: nil, gone: true))
    }

    func testUnknownOpAndEmptyPlanFail() {
        switch LocalPlanPolicy.parseJSON(#"{"steps":[]}"#) {
        case .failure(let error): XCTAssertEqual(error, .emptyPlan)
        case .success: XCTFail("empty")
        }
        switch LocalPlanPolicy.parseJSON(#"{"steps":[{"op":"explode"}]}"#) {
        case .failure(let error): XCTAssertEqual(error, .unknownOp)
        case .success: XCTFail("unknown")
        }
    }

    func testArgvWaitStep() {
        switch LocalPlanPolicy.parseArgv(["wait_for_window", "--app", "TextEdit", "--gone"]) {
        case .success(let step):
            XCTAssertEqual(step.kind, .waitForWindow)
            XCTAssertEqual(step.app, "TextEdit")
            XCTAssertTrue(step.gone)
        case .failure:
            XCTFail("argv window wait")
        }
        switch LocalPlanPolicy.parseJSON(#"[{"op":"wait_for_window","app":"TextEdit","gone":true}]"#) {
        case .success(let plan):
            XCTAssertEqual(plan.steps[0].kind, .waitForWindow)
            XCTAssertTrue(plan.steps[0].gone)
        case .failure:
            XCTFail("window wait")
        }
        switch LocalPlanPolicy.parseArgv(["wait_for_text", "Saved", "--timeout-ms", "800"]) {
        case .success(let step):
            XCTAssertEqual(step.kind, .waitForText)
            XCTAssertEqual(step.text, "Saved")
        case .failure:
            XCTFail("argv text wait")
        }
    }
}
