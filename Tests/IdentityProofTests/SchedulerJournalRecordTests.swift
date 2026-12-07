import Foundation
import XCTest
@testable import IdentityProof

final class SchedulerJournalRecordTests: XCTestCase {
    func testRecoveryDoesNotReplayOrEraseCompletedStates() throws {
        let rows: [[String: Any]] = (0..<4).map {
            ["id":"task-\($0)", "session":"agent-a", "argv":["set-text","--id","field","--","private-value"]]
        }
        let data = try JSONSerialization.data(withJSONObject:["tasks":rows,"batch_id":"batch-a"])
        let plan = try XCTUnwrap(SchedulerPlan.parse(data))
        var record = SchedulerJournalRecord(batchID:"batch-a",supervisorPID:1,plan:plan,
                                            pids:[10,10,10,10],windows:[1,1,1,1],now:Date(timeIntervalSince1970:0))
        record.tasks[0].state = "completed"
        record.tasks[0].workerPID = 100
        record.tasks[1].state = "dispatch_intent"
        record.tasks[2].state = "running"
        record.tasks[2].workerPID = 102
        XCTAssertTrue(record.isValid)
        record.recover(at:Date(timeIntervalSince1970:1))
        XCTAssertEqual(record.phase,"interrupted")
        XCTAssertTrue(record.isValid)
        XCTAssertEqual(record.tasks.map(\.state),["completed","outcome_uncertain_interrupted","outcome_uncertain_interrupted","not_started_interrupted"])
        let encoded = try JSONEncoder().encode(record)
        XCTAssertFalse(String(decoding:encoded,as:UTF8.self).contains("private-value"))
        XCTAssertEqual(try JSONDecoder().decode(SchedulerJournalRecord.self,from:encoded).tasks.map(\.state),record.tasks.map(\.state))
        record.recover(at:Date(timeIntervalSince1970:2))
        XCTAssertEqual(record.updatedAt,Date(timeIntervalSince1970:1))
    }
    func testMalformedRecordsRefused() throws {
        let data = try JSONSerialization.data(withJSONObject: ["tasks":[["id":"task","session":"agent","argv":["value"]]]])
        let plan = try XCTUnwrap(SchedulerPlan.parse(data))
        var record = SchedulerJournalRecord(batchID:"batch-a",supervisorPID:1,plan:plan,pids:[10],windows:[1],now:Date())
        XCTAssertTrue(record.isValid)
        record.tasks[0].state = "running"
        XCTAssertFalse(record.isValid)
        record.tasks[0].workerPID = 100
        XCTAssertTrue(record.isValid)
        record.phase = "finished"
        XCTAssertFalse(record.isValid)
        record.tasks[0].state = "completed"
        XCTAssertTrue(record.isValid)
        record.tasks[0].state = "invented"
        XCTAssertFalse(record.isValid)
    }

    func testBatchIDValidation() throws {
        let row = ["id":"task","session":"agent","argv":["value"]] as [String:Any]
        func parse(_ id: Any) throws -> SchedulerPlan? {
            SchedulerPlan.parse(try JSONSerialization.data(withJSONObject:["tasks":[row],"batch_id":id]))
        }
        XCTAssertEqual(try parse("batch-1")?.batchID,"batch-1")
        for value: Any in ["../x","", "UPPER",String(repeating:"a",count:25),true,7] {
            XCTAssertNil(try parse(value))
        }
    }
}
