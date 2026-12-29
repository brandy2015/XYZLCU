import XCTest
@testable import IdentityProof

final class ObservationChangeWaitTests: XCTestCase {
    func testRangeAndClockRefusalsDoNotConsumeASample() throws {
        for duration in [Int.min, -1, 0, 2_001, Int.max] {
            XCTAssertNil(ObservationChangeWait(milliseconds: duration, start: 0))
        }
        XCTAssertNil(ObservationChangeWait(milliseconds: 1, start: -1))
        var policy = try XCTUnwrap(ObservationChangeWait(milliseconds: 200, start: 100))
        XCTAssertNil(policy.record(at: 99, changed: false))
        XCTAssertEqual(policy.record(at: 110, changed: false), .pause(80))
        XCTAssertNil(policy.record(at: 109, changed: true))
        XCTAssertEqual(policy.samples, 1)
        XCTAssertEqual(policy.elapsedMilliseconds, 10)
    }

    func testFinalPauseAndElapsedSampleAreBounded() throws {
        var policy = try XCTUnwrap(ObservationChangeWait(milliseconds: 167, start: 100))
        XCTAssertEqual(policy.record(at: 103, changed: false), .pause(80))
        XCTAssertEqual(policy.record(at: 193, changed: false), .pause(74))
        XCTAssertEqual(policy.record(at: 267, changed: false), .finish(.elapsed))
        XCTAssertEqual(policy.samples, 3)
        XCTAssertEqual(policy.elapsedMilliseconds, 167)
        XCTAssertNil(policy.record(at: 268, changed: true))
        XCTAssertEqual(policy.outcome, .elapsed)
    }

    func testLateChangeAndIncompleteReadStayDistinctFromElapsed() throws {
        var wait = try XCTUnwrap(ObservationChangeWait(milliseconds: 1, start: 0))
        var partial = wait
        XCTAssertEqual(wait.record(at: Int64.max, changed: true), .finish(.changed))
        XCTAssertEqual(partial.record(at: 99, changed: nil), .finish(.incomplete))
        XCTAssertNil(partial.record(at: 100, changed: false))
        var nearLimit = try XCTUnwrap(ObservationChangeWait(milliseconds: 2_000, start: Int64.max))
        XCTAssertEqual(nearLimit.record(at: Int64.max, changed: false), .pause(80))
    }

    func testStalledClockCannotCauseAnUnboundedLoop() throws {
        var policy = try XCTUnwrap(ObservationChangeWait(milliseconds: 2_000, start: 0))
        for _ in 1..<ObservationChangeWait.maximumSamples {
            XCTAssertEqual(policy.record(at: 0, changed: false), .pause(80))
        }
        XCTAssertEqual(policy.record(at: 0, changed: false), .finish(.sampleLimit))
        XCTAssertEqual(policy.samples, 26)
        XCTAssertNil(policy.record(at: 0, changed: false))
    }
}
