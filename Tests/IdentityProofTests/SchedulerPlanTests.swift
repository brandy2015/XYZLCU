import Foundation
import XCTest
@testable import IdentityProof

final class SchedulerPlanTests: XCTestCase {
    func testRestrictedGrammar() {
        XCTAssertTrue(SchedulerPlan.permits(["set-text", "--id", "field", "--", "hello"]))
        XCTAssertTrue(SchedulerPlan.permits(["set-text", "--id", "field", "--", "--no-lock"]))
        XCTAssertTrue(SchedulerPlan.permits(["find", "--role", "AXButton"]))
        for argv in [
            ["press", "--title", "button"], ["set-text", "--role", "AXTextField", "--", "hello"],
            ["set-text", "--id", "field", "--via", "paste", "--", "x"],
            ["set-text", "--id", "field", "--ref", "1", "--", "x"],
            ["set-text", "--id", "field", "--", "x\u{0}y"],
            ["wait", "100"], ["focus", "stop"], ["run", "value"]
        ] { XCTAssertFalse(SchedulerPlan.permits(argv), "\(argv)") }
    }

    func testStrictPlanAndLimits() throws {
        let row: [String: Any] = ["id":"a", "session":"agent-1", "argv":["value"]]
        func parse(_ object: [String: Any]) throws -> SchedulerPlan? {
            SchedulerPlan.parse(try JSONSerialization.data(withJSONObject: object))
        }
        let plan = try XCTUnwrap(parse(["tasks":[row], "slots":4, "timeout_ms":100]))
        XCTAssertFalse(plan.adaptive)
        XCTAssertTrue(try XCTUnwrap(parse(["tasks":[row], "resource_policy":"adaptive"])).adaptive)
        XCTAssertFalse(try XCTUnwrap(parse(["tasks":[row], "resource_policy":"fixed"])).adaptive)
        XCTAssertNil(try parse(["tasks":[row], "resource_policy":true]))
        XCTAssertNil(try parse(["tasks":[row], "resource_policy":"unlimited"]))
        XCTAssertEqual(plan.slots, 4)
        XCTAssertEqual(plan.timeoutMs, 100)
        XCTAssertEqual(plan.tasks.first?.id, "a")
        for object: [String: Any] in [
            ["tasks":[row,row]], ["tasks":[]], ["tasks":[row], "slots":true],
            ["tasks":[row], "slots":5], ["tasks":[row], "timeout_ms":99],
            ["tasks":[row], "priority":1], ["tasks":[["id":"a","session":"../unsafe","argv":["value"]]]],
            ["tasks":[["id":"a","session":"agent-1","argv":["value"],"extra":1]]],
            ["tasks":Array(repeating: row,count:33)]
        ] { XCTAssertNil(try parse(object)) }
        XCTAssertNil(SchedulerPlan.parse(Data(repeating: 0, count: SchedulerPlan.inputLimit + 1)))
    }

    func testEligibleFIFOAcrossPIDs() {
        let pids: [Int32] = [10,10,20,30,20]
        XCTAssertEqual(SchedulerPlan.nextIndex(pids:pids,pending:[0,1,2,3,4],active:[],blocked:[]),0)
        XCTAssertEqual(SchedulerPlan.nextIndex(pids:pids,pending:[1,2,3,4],active:[10],blocked:[]),2)
        XCTAssertEqual(SchedulerPlan.nextIndex(pids:pids,pending:[1,3,4],active:[10,20],blocked:[]),3)
        XCTAssertNil(SchedulerPlan.nextIndex(pids:pids,pending:[1,4],active:[10],blocked:[20]))
    }
    func testInteractionIntervalValidation() throws {
        let tasks = [["id":"a","session":"agent-a","argv":["value"]]] as [[String: Any]]
        func parse(_ value: Any) throws -> SchedulerPlan? {
            SchedulerPlan.parse(try JSONSerialization.data(withJSONObject:["tasks":tasks,"interaction_interval_ms":value]))
        }
        XCTAssertEqual(try parse(0)?.interactionIntervalMs,0)
        XCTAssertEqual(try parse(250)?.interactionIntervalMs,250)
        XCTAssertEqual(try parse(5000)?.interactionIntervalMs,5000)
        for value: Any in [-1,5001,true,1.5,"250"] { XCTAssertNil(try parse(value)) }
    }

    func testPriorityAndExplicitDependencies() throws {
        let rows: [[String: Any]] = [
            ["id":"a","session":"agent-a","argv":["value"],"priority":0],
            ["id":"b","session":"agent-b","argv":["value"],"priority":9,"depends_on":["a"]],
            ["id":"c","session":"agent-c","argv":["value"],"priority":5],
            ["id":"d","session":"agent-d","argv":["value"],"priority":5]
        ]
        let plan = try XCTUnwrap(SchedulerPlan.parse(JSONSerialization.data(withJSONObject:["tasks":rows])))
        let graph = try XCTUnwrap(plan.graph(pids:[10,20,10,30]))
        XCTAssertEqual(graph.nextReady(pending:[0,1,2,3],completed:[]),3)
        XCTAssertEqual(graph.nextReady(pending:[0,1,2],completed:[3]),0)
        XCTAssertEqual(graph.nextReady(pending:[1,2],completed:[0,3]),1)
        XCTAssertEqual(graph.failedParents(1,failed:[0]),[0])
        XCTAssertEqual(graph.failedParents(2,failed:[0]),[0])
        XCTAssertEqual(graph.nextReady(pending:[2,3],completed:[0]),2)
    }

    func testDependencyValidationAndCombinedCycle() throws {
        func row(_ id: String, _ deps: [String] = [], priority: Any = 0) -> [String: Any] {
            ["id":id,"session":"agent-\(id)","argv":["value"],"depends_on":deps,"priority":priority]
        }
        func parse(_ rows: [[String: Any]]) throws -> SchedulerPlan? {
            SchedulerPlan.parse(try JSONSerialization.data(withJSONObject:["tasks":rows]))
        }
        for invalid in [
            [row("a",["missing"])], [row("a",["a"])],
            [row("a",["b","b"]),row("b")], [row("a",["b"]),row("b",["a"])],
            [row("a",["b"]),row("b",["c"]),row("c",["a"])],
            [row("a",priority:10)], [row("a",priority:-1)], [row("a",priority:true)],
            [row("a",priority:1.5)], [row("a",priority:"9")]
        ] { XCTAssertNil(try parse(invalid)) }
        let forward = try XCTUnwrap(parse([row("a",["b"]),row("b")]))
        XCTAssertNotNil(forward.graph(pids:[10,20]))
        XCTAssertNil(forward.graph(pids:[10,10]))
        XCTAssertNil(forward.graph(pids:[10]))
        XCTAssertNil(forward.graph(pids:[0,20]))
        // a -> c (explicit), c -> b (explicit), b -> a (FIFO)
        let mixed = try XCTUnwrap(parse([row("a",["c"]),row("b"),row("c",["b"])]))
        XCTAssertNil(mixed.graph(pids:[10,10,20]))
    }

}
