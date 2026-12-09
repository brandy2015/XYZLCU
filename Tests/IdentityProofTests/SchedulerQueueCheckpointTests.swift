import XCTest
@testable import IdentityProof

final class SchedulerQueueCheckpointTests: XCTestCase {
    private let digest = String(repeating: "a", count: 64)

    func testConservativeRecovery() {
        var record = SchedulerQueueCheckpoint()
        XCTAssertTrue(record.add(id: "done", digest: digest))
        XCTAssertTrue(record.transition("done", to: "dequeued"))
        XCTAssertTrue(record.transition("done", to: "completed"))
        for id in ["active", "first", "second"] {
            XCTAssertTrue(record.add(id: id, digest: digest))
        }
        XCTAssertTrue(record.transition("active", to: "dequeued"))
        let previous = record
        record.recover()
        XCTAssertEqual(record.rows.map(\.state), ["completed", "outcome_uncertain_interrupted", "awaiting_payload", "awaiting_payload"])
        XCTAssertTrue(previous.permitsSuccessor(record))
        let recovered = record
        record.recover()
        XCTAssertTrue(recovered.permitsSuccessor(record))
        XCTAssertTrue(record.isValid)
        XCTAssertEqual(record.rows.map(\.id), ["done", "active", "first", "second"])
    }

    func testInvalidAndOversizedRecords() {
        var record = SchedulerQueueCheckpoint()
        for i in 0..<8 { XCTAssertTrue(record.add(id: "task-\(i)", digest: digest)) }
        XCTAssertFalse(record.add(id: "task-8", digest: digest))
        XCTAssertTrue(record.transition("task-0", to: "dequeued"))
        XCTAssertTrue(record.add(id: "task-8", digest: digest))
        XCTAssertFalse(record.transition("task-7", to: "dequeued"))
        XCTAssertTrue(record.isValid)
        XCTAssertFalse(record.add(id: "invalid", digest: "invalid"))
        XCTAssertFalse(record.add(id: "task-0", digest: digest))
        XCTAssertEqual(record.rows.count, 9)
    }

    func testTerminalAndUncertainStatesNeverRequeue() {
        for outcome in ["completed", "failed_or_uncertain", "batch_error", "queue_deadline", "outcome_uncertain_interrupted"] {
            var record = SchedulerQueueCheckpoint()
            XCTAssertTrue(record.add(id: "task", digest: digest))
            XCTAssertTrue(record.transition("task", to: "dequeued"))
            XCTAssertTrue(record.transition("task", to: outcome))
            XCTAssertFalse(record.transition("task", to: "queued"))
            XCTAssertFalse(record.transition("task", to: "awaiting_payload"))
            XCTAssertFalse(record.transition("task", to: "dequeued"))
            XCTAssertFalse(record.transition("missing", to: "queued"))
            XCTAssertEqual(record.rows.first?.state, outcome)
        }
        for outcome in ["not_started_cancelled", "not_started_discarded"] {
            var record = SchedulerQueueCheckpoint()
            XCTAssertTrue(record.add(id: "task", digest: digest))
            XCTAssertTrue(record.transition("task", to: outcome))
            XCTAssertFalse(record.transition("task", to: "queued"))
            XCTAssertFalse(record.transition("task", to: "dequeued"))
            XCTAssertEqual(record.rows.first?.state, outcome)
        }
    }

    func testRecoveryRequiresLegalReattachment() {
        var record = SchedulerQueueCheckpoint()
        XCTAssertTrue(record.add(id: "task", digest: digest))
        record.recover()
        XCTAssertFalse(record.transition("task", to: "dequeued"))
        XCTAssertTrue(record.transition("task", to: "queued"))
        XCTAssertFalse(record.transition("task", to: "completed"))
        XCTAssertTrue(record.transition("task", to: "dequeued"))
    }

    func testSuccessorRefusesDeletionReorderingAndTerminalRewrite() {
        var record = SchedulerQueueCheckpoint()
        XCTAssertTrue(record.add(id: "a", digest: digest))
        XCTAssertTrue(record.add(id: "b", digest: digest))
        XCTAssertTrue(record.transition("a", to: "dequeued"))
        XCTAssertTrue(record.transition("a", to: "completed"))
        var changed = record
        changed.rows.removeFirst()
        XCTAssertFalse(record.permitsSuccessor(changed))
        changed = record
        changed.rows.swapAt(0, 1)
        XCTAssertFalse(record.permitsSuccessor(changed))
        changed = record
        changed.rows[0].state = "queued"
        XCTAssertFalse(record.permitsSuccessor(changed))
        changed = record
        changed.rows[1] = .init(id: "b", digest: String(repeating: "b", count: 64), state: "queued")
        XCTAssertFalse(record.permitsSuccessor(changed))
        changed = record
        XCTAssertTrue(changed.add(id: "c", digest: digest))
        changed.rows[1].state = "not_started_cancelled"
        XCTAssertFalse(record.permitsSuccessor(changed))
        XCTAssertTrue(record.isValid)
    }

    func testMalformedRecordsRemainInvalid() throws {
        let record = try JSONDecoder().decode(SchedulerQueueCheckpoint.self, from: Data("""
            {"schema":1,"rows":[{"id":"a","digest":"invalid","state":"queued"}]}
            """.utf8))
        XCTAssertFalse(record.isValid)
        var invalid = record
        XCTAssertFalse(invalid.add(id: "b", digest: digest))
        XCTAssertFalse(invalid.transition("a", to: "dequeued"))
    }
}
