import XCTest
@testable import IdentityProof

final class GroundingPolicyTests: XCTestCase {
    func testAXExactMatchBeatsOCR() {
        let ax = GroundingPolicy.Candidate(source: .ax, text: "Save", role: "AXButton",
                                           confidence: 1, x: 10, y: 10, w: 40, h: 20)
        let ocr = GroundingPolicy.Candidate(source: .ocr, text: "Save", confidence: 0.99,
                                            x: 12, y: 12, w: 38, h: 18)
        switch GroundingPolicy.pick([ocr, ax], query: .init(text: "Save")) {
        case .success(let hit):
            XCTAssertEqual(hit.source, .ax)
            XCTAssertEqual(hit.centerX, 30)
        case .failure:
            XCTFail("AX should win")
        }
    }

    func testOCRFallbackWhenAXHasNoText() {
        let ocr = GroundingPolicy.Candidate(source: .ocr, text: "Export", confidence: 0.91,
                                            x: 4, y: 8, w: 50, h: 16)
        switch GroundingPolicy.pick([ocr], query: .init(text: "Export")) {
        case .success(let hit):
            XCTAssertEqual(hit.source, .ocr)
            XCTAssertEqual(hit.confidence, 0.91)
        case .failure:
            XCTFail("OCR fallback")
        }
    }

    func testAmbiguousOCRHitsAreRefused() {
        let a = GroundingPolicy.Candidate(source: .ocr, text: "OK", confidence: 0.9, x: 0, y: 0, w: 20, h: 10)
        let b = GroundingPolicy.Candidate(source: .ocr, text: "OK", confidence: 0.9, x: 40, y: 0, w: 20, h: 10)
        switch GroundingPolicy.pick([a, b], query: .init(text: "OK", contains: false)) {
        case .failure(let error): XCTAssertEqual(error, .ambiguous)
        case .success: XCTFail("duplicate OK")
        }
    }

    func testEmptyQueryIsRejected() {
        switch GroundingPolicy.admit(.init()) {
        case .failure(let error): XCTAssertEqual(error, .emptyQuery)
        case .success: XCTFail("empty")
        }
    }
}
