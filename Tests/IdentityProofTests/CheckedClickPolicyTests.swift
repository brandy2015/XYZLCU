import XCTest
@testable import IdentityProof

final class CheckedClickPolicyTests: XCTestCase {
    private let save = CheckedClickPolicy.Element(label: "Save", role: "AXButton",
                                                  x: 100, y: 100, w: 40, h: 20)
    private let cancel = CheckedClickPolicy.Element(label: "Cancel", role: "AXButton",
                                                    x: 200, y: 100, w: 50, h: 20)

    func testHitMatchClicksImmediatelyWithoutSnap() {
        let requested = CheckedClickPolicy.Point(x: 110, y: 108)
        switch CheckedClickPolicy.decide(requested: requested, target: "Save", hit: save,
                                         candidates: [save, cancel]) {
        case .success(let decision):
            XCTAssertFalse(decision.snapped)
            XCTAssertTrue(decision.axVerified)
            XCTAssertEqual(decision.actual, requested)
            XCTAssertEqual(decision.driftPt, 0)
            XCTAssertEqual(decision.matchedLabel, "Save")
            XCTAssertEqual(decision.route, "ax-hit")
            XCTAssertEqual(decision.object["ok"] as? Bool, true)
        case .failure(let error):
            XCTFail("expected match, got \(error)")
        }
    }

    func testMissSnapsToVerifiedCenterWithinDrift() {
        let requested = CheckedClickPolicy.Point(x: 40, y: 40)
        switch CheckedClickPolicy.decide(requested: requested, target: "save", hit: cancel,
                                         candidates: [save, cancel], maxDriftPt: 400) {
        case .success(let decision):
            XCTAssertTrue(decision.snapped)
            XCTAssertTrue(decision.axVerified)
            XCTAssertEqual(decision.actual.x, 120, accuracy: 0.001)
            XCTAssertEqual(decision.actual.y, 110, accuracy: 0.001)
            XCTAssertGreaterThan(decision.driftPt, 50)
            XCTAssertEqual(decision.route, "ax-snap")
            XCTAssertEqual(decision.requested, requested)
        case .failure(let error):
            XCTFail("expected snap, got \(error)")
        }
    }

    func testDriftBeyondLimitIsRefused() {
        let requested = CheckedClickPolicy.Point(x: 0, y: 0)
        switch CheckedClickPolicy.decide(requested: requested, target: "Save", hit: nil,
                                         candidates: [save], maxDriftPt: 20) {
        case .failure(let error):
            XCTAssertEqual(error, .driftExceeded)
        case .success:
            XCTFail("drift should exceed 20 pt")
        }
    }

    func testOCRFallbackAndRoleFilter() {
        let ocr = CheckedClickPolicy.Element(label: "Save", role: "", source: .ocr,
                                             x: 90, y: 90, w: 30, h: 16)
        switch CheckedClickPolicy.decide(requested: .init(x: 10, y: 10), target: "Save",
                                         hit: nil, candidates: [ocr], maxDriftPt: 400) {
        case .success(let decision):
            XCTAssertTrue(decision.snapped)
            XCTAssertFalse(decision.axVerified)
            XCTAssertEqual(decision.source, .ocr)
            XCTAssertEqual(decision.route, "ocr-snap")
        case .failure(let error):
            XCTFail("OCR snap expected, got \(error)")
        }
        switch CheckedClickPolicy.decide(requested: .init(x: 110, y: 108), target: "Save",
                                         role: "AXCheckBox", hit: save, candidates: [save]) {
        case .failure(let error):
            XCTAssertEqual(error, .notFound)
        case .success:
            XCTFail("role mismatch should not click")
        }
    }

    func testMissingTargetAndInvalidDrift() {
        switch CheckedClickPolicy.decide(requested: .init(x: 1, y: 1), target: "  ",
                                         hit: save, candidates: [save]) {
        case .failure(let error): XCTAssertEqual(error, .targetRequired)
        case .success: XCTFail("empty target")
        }
        switch CheckedClickPolicy.parseMaxDrift("4") {
        case .failure(let error): XCTAssertEqual(error, .invalidDrift)
        case .success: XCTFail("drift too small")
        }
        switch CheckedClickPolicy.parseMaxDrift(nil) {
        case .success(let value): XCTAssertEqual(value, 400)
        case .failure: XCTFail("default drift")
        }
        XCTAssertTrue(CheckedClickPolicy.labelsMatch("Save Document", target: "save"))
        XCTAssertTrue(CheckedClickPolicy.roleMatches("Button", expected: "AXButton"))
    }
}
