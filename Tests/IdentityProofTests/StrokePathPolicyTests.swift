import XCTest
@testable import IdentityProof

final class StrokePathPolicyTests: XCTestCase {
    private enum Interruption: Error { case outside, refused, timeout, releaseDenied }

    private func line() throws -> StrokePathPolicy.Plan {
        try StrokePathPolicy.plan(points: [.init(x: 0, y: 1), .init(x: 2, y: 1)],
                                  steps: 2, durationMs: 40).get()
    }

    func testSkippedWaypointIsCheckedBeforeAnyInput() throws {
        let points = try StrokePathPolicy.parsePoints("0,0;900,0;10,10").get()
        let plan = try StrokePathPolicy.plan(points: points, steps: 1, durationMs: 20).get()
        XCTAssertThrowsError(try plan.dispatch(resolve: { point in
            guard point.x < 100 else { throw Interruption.outside }
            return point
        }, press: { _ in XCTFail("pressed outside path") }, drag: { _ in XCTFail() },
           release: { _ in XCTFail() })) { XCTAssertEqual($0 as? Interruption, .outside) }
    }

    func testMalformedPathsCannotCoerceEmptySegmentsOrBooleans() {
        for raw in ["0,0;;1,1", ";0,0;1,1", "0,0;1,1;", "1,,2;3,4",
                    "[[true,1],[2,3]]", #"[{"x":1,"y":false},[2,3]]"#] {
            XCTAssertEqual(StrokePathPolicy.parsePoints(raw), .failure(.invalidPoints), raw)
        }
    }

    func testInterpolationStaysFiniteAndKeepsExactEndPoints() throws {
        let x = Double.greatestFiniteMagnitude
        let plan = try StrokePathPolicy.plan(points: [.init(x: -x, y: x), .init(x: x, y: 1)],
                                              steps: 2, durationMs: 0).get()
        XCTAssertTrue(plan.samples.allSatisfy { $0.x.isFinite && $0.y.isFinite })
        XCTAssertEqual(plan.samples[1].x, 0)
        XCTAssertEqual(plan.samples.last, plan.waypoints.last)
    }

    func testResolvesEntireStrokeBeforePressing() throws {
        let plan = try line()
        var sent = [String]()
        XCTAssertThrowsError(try plan.dispatch(resolve: { point in
            if point.x >= 2 { throw Interruption.outside }
            return point
        }, press: { _ in sent.append("down") }, drag: { _ in sent.append("drag") },
           release: { _ in sent.append("up") })) {
            XCTAssertEqual($0 as? Interruption, .outside)
        }
        XCTAssertTrue(sent.isEmpty)
    }

    func testRefusedPressDoesNotReleaseAnotherGesture() throws {
        let plan = try line()
        XCTAssertThrowsError(try plan.dispatch(resolve: { $0 }, press: { _ in throw Interruption.refused },
            drag: { _ in XCTFail("drag after refusal") }, release: { _ in XCTFail("unpaired up") })) {
            XCTAssertEqual($0 as? Interruption, .refused)
        }
    }

    func testDeadlineDuringWaitReleasesOnlyTheLastPostedPoint() throws {
        let plan = try line()
        for stop in 1...2 {
            var sent = [String]()
            XCTAssertThrowsError(try plan.dispatch(resolve: { Int($0.x) },
                press: { sent.append("down \($0)") },
                beforeDrag: { step in if step == stop { throw Interruption.timeout } },
                drag: { sent.append("drag \($0)") },
                mayReleaseAfter: { $0 as? Interruption == .timeout },
                release: { sent.append("up \($0)") })) {
                XCTAssertEqual($0 as? Interruption, .timeout)
            }
            XCTAssertEqual(sent, stop == 1 ? ["down 0", "up 0"] : ["down 0", "drag 1", "up 1"])
        }
    }

    func testTakeoverCannotBeConsumedAndThenRetriedAsRelease() throws {
        let plan = try line()
        XCTAssertThrowsError(try plan.dispatch(resolve: { $0 }, press: { _ in },
            beforeDrag: { _ in throw Interruption.refused }, drag: { _ in XCTFail() },
            mayReleaseAfter: { $0 as? Interruption == .timeout }, release: { _ in XCTFail() })) {
            XCTAssertEqual($0 as? Interruption, .refused)
        }
    }

    func testElapsedOffsetsEndAtDurationEvenForOneStepAndShortDrags() throws {
        for steps in [1, 3, 12, 240] {
            for duration in [1, 7, 101, 10_000] {
                let plan = try StrokePathPolicy.plan(points: line().waypoints, steps: steps, durationMs: duration).get()
                let offsets = (1...steps).compactMap { plan.dragOffsetMs(at: $0) }
                XCTAssertEqual(offsets.count, steps)
                XCTAssertEqual(offsets, offsets.sorted())
                XCTAssertEqual(offsets.last, duration)
                XCTAssertNil(plan.dragOffsetMs(at: 0))
                XCTAssertNil(plan.dragOffsetMs(at: steps + 1))
            }
        }
    }

    func testInterruptedStrokeReleasesLastPostedPointOnce() throws {
        let plan = try line()
        for stop in [1, 2] {
            var sent = [String]()
            XCTAssertThrowsError(try plan.dispatch(resolve: { Int($0.x) },
                press: { sent.append("down \($0)") }, drag: { x in
                    if x == stop { throw Interruption.timeout }
                    sent.append("drag \(x)")
                }, release: { sent.append("up \($0)") })) {
                    XCTAssertEqual($0 as? Interruption, .timeout)
                }
            XCTAssertEqual(sent, stop == 1 ? ["down 0", "up 0"] : ["down 0", "drag 1", "up 1"])
        }
    }

    func testReleaseDenialIsSurfacedWithoutRetry() throws {
        let plan = try line()
        for interrupted in [false, true] {
            var releases = 0
            XCTAssertThrowsError(try plan.dispatch(resolve: { $0 }, press: { _ in }, drag: { _ in
                if interrupted { throw Interruption.timeout }
            }, release: { _ in
                releases += 1
                throw Interruption.releaseDenied
            })) { XCTAssertEqual($0 as? Interruption, .releaseDenied) }
            XCTAssertEqual(releases, 1)
        }
    }

    func testNormalStrokeOrderAndEmptyPlan() throws {
        var plan = try line()
        var sent = [String]()
        try plan.dispatch(resolve: { Int($0.x) }, press: { sent.append("down \($0)") },
                          drag: { sent.append("drag \($0)") }, release: { sent.append("up \($0)") })
        XCTAssertEqual(sent, ["down 0", "drag 1", "drag 2", "up 2"])
        plan.samples = []
        XCTAssertThrowsError(try plan.dispatch(resolve: { $0 }, press: { _ in XCTFail() },
            drag: { _ in XCTFail() }, release: { _ in XCTFail() })) {
            XCTAssertEqual($0 as? StrokePathPolicy.Failure, .tooFewPoints)
        }
    }

    func testSemicolonWaypointsInterpolate() {
        switch StrokePathPolicy.parsePoints("0,0;10,0;10,10") {
        case .success(let points):
            XCTAssertEqual(points.count, 3)
            switch StrokePathPolicy.plan(points: points, steps: 4, durationMs: 40) {
            case .success(let plan):
                XCTAssertEqual(plan.samples.first, points.first)
                XCTAssertEqual(plan.samples.last?.x ?? -1, 10, accuracy: 0.001)
                XCTAssertEqual(plan.samples.last?.y ?? -1, 10, accuracy: 0.001)
                XCTAssertEqual(plan.samples.count, 5)
            case .failure:
                XCTFail("plan")
            }
        case .failure:
            XCTFail("parse")
        }
    }

    func testJSONWaypointsAndDragPair() {
        switch StrokePathPolicy.parsePoints(#"[{"x":1,"y":2},{"x":3,"y":4}]"#) {
        case .success(let points):
            XCTAssertEqual(points, [.init(x: 1, y: 2), .init(x: 3, y: 4)])
        case .failure:
            XCTFail("json")
        }
        switch StrokePathPolicy.parseDrag(x1: 0, y1: 0, x2: 8, y2: 0) {
        case .success(let points): XCTAssertEqual(points.count, 2)
        case .failure: XCTFail("drag")
        }
        switch StrokePathPolicy.parsePoints("1,2") {
        case .failure(let error): XCTAssertEqual(error, .tooFewPoints)
        case .success: XCTFail("one point")
        }
    }
}
