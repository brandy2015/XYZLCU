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
}
