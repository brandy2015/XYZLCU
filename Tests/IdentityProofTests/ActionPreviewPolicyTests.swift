import XCTest
@testable import IdentityProof

final class ActionPreviewPolicyTests: XCTestCase {
    func testGuideRefusesPressAndSetText() {
        XCTAssertEqual(ActionPreviewPolicy.plan(mode: .guide, actionRaw: "press", refRaw: "#1", label: "Save", circle: false),
                       .failure(.guideRefusesMutation))
        XCTAssertEqual(ActionPreviewPolicy.plan(mode: .guide, actionRaw: "set_text", refRaw: "#1", label: nil, circle: false),
                       .failure(.guideRefusesMutation))
    }

    func testGuidePointAndCircleNeverMutate() throws {
        let point = try ActionPreviewPolicy.plan(mode: .guide, actionRaw: "point", refRaw: "#4", label: "Look here", circle: false).get()
        XCTAssertFalse(point.mutatesTarget)
        XCTAssertTrue(point.highlight)
        XCTAssertFalse(ActionPreviewPolicy.permitsDispatch(point))
        XCTAssertEqual(point.ref.token, "#4")

        let circle = try ActionPreviewPolicy.plan(mode: .guide, actionRaw: "circle", refRaw: "4", label: nil, circle: false).get()
        XCTAssertTrue(circle.circle)
        XCTAssertEqual(circle.action, .circle)
        XCTAssertFalse(ActionPreviewPolicy.permitsDispatch(circle))
    }

    func testDryRunPlansPressWithoutDispatch() throws {
        let plan = try ActionPreviewPolicy.plan(mode: .dryRun, actionRaw: "press", refRaw: "#2", label: "Preview", circle: false).get()
        XCTAssertEqual(plan.mode, .dryRun)
        XCTAssertFalse(plan.mutatesTarget)
        XCTAssertTrue(plan.highlight)
        XCTAssertFalse(ActionPreviewPolicy.permitsDispatch(plan))
        XCTAssertEqual(plan.object["dispatched"] as? Bool, false)
    }

    func testLivePressMayDispatchAfterPolicy() throws {
        let plan = try ActionPreviewPolicy.plan(mode: .live, actionRaw: "press", refRaw: "#2", label: nil, circle: false).get()
        XCTAssertTrue(ActionPreviewPolicy.permitsDispatch(plan))
        XCTAssertEqual(ActionPreviewPolicy.plan(mode: .live, actionRaw: "point", refRaw: "#2", label: nil, circle: false),
                       .failure(.unknownAction))
    }

    func testRejectsOversizedOrMultilineLabels() {
        XCTAssertEqual(ActionPreviewPolicy.sanitizeLabel(String(repeating: "a", count: 81)), .failure(.labelTooLong))
        XCTAssertEqual(ActionPreviewPolicy.sanitizeLabel("line\nbreak"), .failure(.labelTooLong))
        XCTAssertEqual(try ActionPreviewPolicy.sanitizeLabel("  Save  ").get(), "Save")
    }
}
