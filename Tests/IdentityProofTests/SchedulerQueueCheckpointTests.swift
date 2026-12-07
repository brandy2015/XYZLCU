import XCTest
@testable import IdentityProof

final class SchedulerQueueCheckpointTests: XCTestCase {
    func testConservativeRecovery() {
        var record = SchedulerQueueCheckpoint()
        let digest = String(repeating:"a",count:64)
        for id in ["active","first","second","done"] { record.add(id:id,digest:digest) }
        record.transition("active",to:"dequeued")
        record.transition("done",to:"completed")
        XCTAssertTrue(record.isValid)
        record.recover()
        XCTAssertEqual(record.rows.map(\.state),["outcome_uncertain_interrupted","awaiting_payload","awaiting_payload","completed"])
        record.recover()
        XCTAssertTrue(record.isValid)
        XCTAssertEqual(record.rows.map(\.id),["active","first","second","done"])
    }

    func testInvalidAndOversizedRecords() {
        let digest = String(repeating:"a",count:64)
        var record = SchedulerQueueCheckpoint()
        for i in 0..<9 { record.add(id:"task-\(i)",digest:digest) }
        XCTAssertFalse(record.isValid)
        record.transition("task-8",to:"dequeued")
        XCTAssertTrue(record.isValid)
        record.transition("task-7",to:"dequeued")
        XCTAssertFalse(record.isValid)
        var malformed = SchedulerQueueCheckpoint()
        malformed.add(id:"a",digest:"invalid")
        XCTAssertFalse(malformed.isValid)
        var duplicate = SchedulerQueueCheckpoint()
        duplicate.add(id:"a",digest:digest)
        duplicate.add(id:"a",digest:digest)
        XCTAssertFalse(duplicate.isValid)
    }
}
