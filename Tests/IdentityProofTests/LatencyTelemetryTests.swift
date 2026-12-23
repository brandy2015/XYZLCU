import XCTest
@testable import IdentityProof

final class LatencyTelemetryTests: XCTestCase {
    func testPercentileAndTableIncludeSixStages() {
        let samples = [
            LatencyTelemetry.Sample(command: "observe", observeMs: 10, transportMs: 2, dispatchMs: 4,
                                    appResponseMs: 8, verifyMs: 3, totalMs: 27),
            LatencyTelemetry.Sample(command: "click", observeMs: 12, transportMs: 3, dispatchMs: 20,
                                    appResponseMs: 15, verifyMs: 6, totalMs: 56),
            LatencyTelemetry.Sample(command: "screenshot", observeMs: 30, transportMs: 2, dispatchMs: 40,
                                    appResponseMs: nil, verifyMs: nil, totalMs: 72),
        ]
        let agg = LatencyTelemetry.aggregate(samples)
        XCTAssertEqual(agg.count, 3)
        XCTAssertEqual(agg.p50["observe"] ?? -1, 12, accuracy: 0.001)
        XCTAssertGreaterThan(agg.p95["total"] ?? 0, agg.p50["total"] ?? 0)
        let table = LatencyTelemetry.formatTable(samples)
        XCTAssertTrue(table.contains("observe\ttransport\tdispatch\tappResponse\tverify\ttotal"))
        XCTAssertTrue(table.contains("p50"))
        XCTAssertTrue(table.contains("p95"))
        XCTAssertTrue(LatencyTelemetry.formatRow(samples[2]).contains("-"))
    }

    func testJSONLRoundTripAndMissingStages() {
        let line = #"{"command":"guide","observe":5,"dispatch":1,"total":9}"#
        let parsed = LatencyTelemetry.parseJSONL(line + "\nnot-json\n")
        XCTAssertEqual(parsed.count, 1)
        XCTAssertEqual(parsed[0].command, "guide")
        XCTAssertEqual(parsed[0].observeMs, 5)
        XCTAssertNil(parsed[0].verifyMs)
        XCTAssertEqual(LatencyTelemetry.milliseconds(from: 1.0, to: 1.025) ?? -1, 25, accuracy: 0.001)
        XCTAssertNil(LatencyTelemetry.milliseconds(from: 2, to: 1))
    }
}
