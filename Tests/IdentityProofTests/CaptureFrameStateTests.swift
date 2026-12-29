import XCTest
import Foundation
@testable import IdentityProof

final class CaptureFrameStateTests: XCTestCase {
    private final class Frame {}

    func testStopDropsFrameAndRejectsLatePublication() {
        let state = CaptureFrameState<Frame>()
        var value: Frame? = Frame()
        let retained = { [weak value] in value }
        if let value { XCTAssertTrue(state.publish(value)) }
        value = nil
        XCTAssertNotNil(retained())
        state.stop()
        XCTAssertNil(retained())
        XCTAssertEqual(state.snapshot().phase, .stopped)
        XCTAssertNil(state.snapshot().frame)
        XCTAssertFalse(state.publish(Frame()))
        state.fail()
        XCTAssertEqual(state.snapshot().phase, .stopped)
    }

    func testFailureDropsFrameAndDoesNotReopen() {
        let state = CaptureFrameState<Int>()
        XCTAssertTrue(state.publish(1))
        state.fail()
        XCTAssertEqual(state.snapshot().phase, .failed)
        XCTAssertNil(state.snapshot().frame)
        XCTAssertFalse(state.publish(2))
        state.stop()
        XCTAssertEqual(state.snapshot().phase, .failed)
    }

    func testSnapshotKeepsFrameAliveOnlyWhileHeld() {
        let state = CaptureFrameState<Frame>()
        var value: Frame? = Frame()
        let retained = { [weak value] in value }
        if let value { state.publish(value) }
        value = nil
        var snapshot: CaptureFrameState<Frame>.Snapshot? = state.snapshot()
        state.stop()
        XCTAssertNotNil(snapshot?.frame)
        XCTAssertNotNil(retained())
        snapshot = nil
        XCTAssertNil(retained())
    }

    func testLatestPublicationTimestampAndValue() {
        let state = CaptureFrameState<Int>()
        let timestamp = Date(timeIntervalSince1970: 42)
        XCTAssertTrue(state.publish(9, at: timestamp))
        let snapshot = state.snapshot()
        XCTAssertEqual(snapshot.phase, .active)
        XCTAssertEqual(snapshot.frame, 9)
        XCTAssertEqual(snapshot.receivedAt, timestamp)
        state.stop()
        XCTAssertEqual(state.snapshot().receivedAt, .distantPast)
    }

    func testConcurrentPublicationAndStop() {
        let state = CaptureFrameState<Int>()
        DispatchQueue.concurrentPerform(iterations: 1000) { index in
            if index == 500 { state.stop() }
            else { state.publish(index) }
            _ = state.snapshot()
        }
        XCTAssertEqual(state.snapshot().phase, .stopped)
        XCTAssertNil(state.snapshot().frame)
        XCTAssertFalse(state.publish(1001))
    }
}
