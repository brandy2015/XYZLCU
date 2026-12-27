import XCTest
@testable import IdentityProof

final class QuickGroundingTests: XCTestCase {
    typealias G = GroundingPolicy
    typealias C = CheckedClickPolicy
    private let save = G.Candidate(source: .ax, text: "Save", role: "AXButton", identifier: "save",
                                   confidence: 1, x: 4, y: 2, w: 32, h: 22)
    private let label = C.Element(label: "Save", role: "AXButton", x: 4, y: 2, w: 32, h: 22)
    private let point = C.Point(x: 10, y: 10)

    func testRoleAndIDCannotOverrideText() {
        for query in [G.Query(text: "Cancel", role: "button"), .init(text: "Cancel", identifier: "save")] {
            XCTAssertEqual(G.pick([save], query: query), .failure(.notFound))
            XCTAssertFalse(query.allowsOCR)
        }
        XCTAssertEqual(G.pick([save], query: .init(text: "Save", role: "button", identifier: "save")), .success(save))
        XCTAssertEqual(G.pick([save], query: .init(text: "Save", title: "Cancel")), .failure(.invalidQuery))
        XCTAssertEqual(G.pick([save], query: .init(text: " ", role: "button")), .failure(.invalidQuery))
        XCTAssertEqual(G.pick([save], query: .init(identifier: "save")), .success(save))
    }

    func testNoImplicitWinnerBasedOnSizeOrConfidence() {
        for source in [G.Source.ax, .ocr] {
            var a = save
            a.source = source
            var other = a
            other.x = 80
            other.w = 600
            other.h = 80
            other.confidence = 0.48
            XCTAssertEqual(G.pick([a, other], query: .init(text: "Save")), .failure(.ambiguous))
            other.text = "Save As"
            XCTAssertEqual(G.pick([other, a], query: .init(text: "Save")), .success(a))
            XCTAssertEqual(G.pick([other, a], query: .init(text: "Sa")), .failure(.ambiguous))
            XCTAssertEqual(G.pick([other], query: .init(text: "Save", contains: false)), .failure(.notFound))
        }
    }

    func testDisabledAXDoesNotBecomeOCRClick() {
        var disabled = save
        disabled.enabled = false
        var pixel = save
        pixel.source = .ocr
        XCTAssertEqual(G.pick([disabled, pixel], query: .init(text: "Save")), .failure(.disabled))
        XCTAssertEqual(G.pick([pixel], query: .init(text: "Save", role: "button")), .failure(.notFound))
    }

    func testDirectHitSkipsAXScanAndCapture() throws {
        let decision = try C.resolve(requested: point, target: "Save", role: "Button", hit: label,
                                     maxDriftPt: 400, ax: { XCTFail("scanned"); return [] },
                                     ocr: { XCTFail("captured"); return [] }).get()
        XCTAssertEqual(decision.route, "ax-hit")
        XCTAssertFalse(decision.snapped)
    }

    func testDisabledHitCannotRetargetAnotherButton() {
        var disabled = label
        disabled.enabled = false
        var other = label
        other.x = 245
        other.identifier = "other"
        for role in [nil, "button"] {
            XCTAssertEqual(C.resolve(requested: point, target: " save ", role: role, hit: disabled,
                                     maxDriftPt: 400, ax: { XCTFail("scanned"); return [other] },
                                     ocr: { XCTFail("captured"); return [] }), .failure(.notFound))
            XCTAssertEqual(C.decide(requested: point, target: "Save", role: role, hit: disabled,
                                    candidates: [other]), .failure(.notFound))
        }
    }

    func testDuplicateLabelsCannotBeResolvedByDistanceOrEnabledState() {
        var other = label
        other.identifier = "other"
        other.x = 245
        other.w = 96
        other.label = " save "
        var disabled = label
        disabled.enabled = false
        for nodes in [[label, other], [other, label], [disabled, other], [label, label]] {
            XCTAssertEqual(C.resolve(requested: point, target: "Save", role: nil, hit: nil,
                                     maxDriftPt: 400, ax: { nodes },
                                     ocr: { XCTFail("captured"); return [] }), .failure(.ambiguous))
        }
        var pixel = label
        pixel.source = .ocr
        other.source = .ocr
        XCTAssertEqual(C.resolve(requested: point, target: "Save", role: nil, hit: nil,
                                 maxDriftPt: 400, ax: { [] }, ocr: { [other, pixel] }), .failure(.ambiguous))
    }

    func testAXMatchTakesPriorityOverCloserOCRAndCannotBeBypassed() throws {
        var far = label
        far.x = 245
        var pixel = label
        pixel.source = .ocr
        for nodes in [[pixel, far], [far, pixel]] {
            let decision = try C.decide(requested: point, target: "Save", hit: nil, candidates: nodes).get()
            XCTAssertEqual(decision.source, .ax)
            XCTAssertEqual(decision.actual, far.center)
        }
        XCTAssertEqual(C.resolve(requested: point, target: "Save", role: nil, hit: nil,
                                 maxDriftPt: 20, ax: { [far] },
                                 ocr: { XCTFail("captured"); return [pixel] }), .failure(.driftExceeded))
        var invalid = far
        invalid.w = .infinity
        XCTAssertEqual(C.resolve(requested: point, target: "Save", role: nil, hit: nil,
                                 maxDriftPt: 400, ax: { [invalid] },
                                 ocr: { XCTFail("captured"); return [pixel] }), .failure(.notFound))
        far.enabled = false
        XCTAssertEqual(C.decide(requested: point, target: "Save", hit: nil,
                                candidates: [pixel, far]), .failure(.notFound))
        XCTAssertEqual(C.decide(requested: point, target: "Save", role: "button", hit: nil,
                                candidates: [pixel]), .failure(.notFound))
    }

    func testDoesNotClickOppositeLabelOrOutsideItsBounds() {
        var opposite = label
        opposite.label = "Don’t Save"
        XCTAssertEqual(C.decide(requested: point, target: "Save", hit: opposite, candidates: [opposite]), .failure(.notFound))
        XCTAssertEqual(C.decide(requested: .init(x: 36, y: 10), target: "Save", hit: label, candidates: []), .failure(.notFound))
        var invalid = label
        invalid.w = .infinity
        XCTAssertEqual(C.decide(requested: point, target: "Save", hit: invalid, candidates: [invalid]), .failure(.notFound))
    }

    func testNoCaptureOnAXErrorDisabledOrRoleConstraint() {
        enum Fixture: Error { case incomplete }
        XCTAssertThrowsError(try C.resolve(requested: point, target: "Save", role: nil, hit: nil, maxDriftPt: 400,
                                            ax: { throw Fixture.incomplete }, ocr: { XCTFail("captured"); return [] }))
        var disabled = label
        disabled.enabled = false
        XCTAssertEqual(C.resolve(requested: point, target: "Save", role: nil, hit: nil, maxDriftPt: 400,
                                 ax: { [disabled] }, ocr: { XCTFail("captured"); return [] }), .failure(.notFound))
        XCTAssertEqual(C.resolve(requested: point, target: "Save", role: "button", hit: nil, maxDriftPt: 400,
                                 ax: { [] }, ocr: { XCTFail("captured"); return [] }), .failure(.notFound))
    }

    func testExactlyOneScanPerMiss() throws {
        var order: [String] = []
        var ocr = label
        ocr.source = .ocr
        let decision = try C.resolve(requested: point, target: "Save", role: nil, hit: nil, maxDriftPt: 400,
                                     ax: { order.append("ax"); return [] },
                                     ocr: { order.append("ocr"); return [ocr] }).get()
        XCTAssertEqual(order, ["ax", "ocr"])
        XCTAssertEqual(decision.source, .ocr)
    }
}
