import XCTest
@testable import IdentityProof

final class VisionOCRPolicyTests: XCTestCase {
    typealias P = VisionOCRPolicy

    func testDefaultLanguagesAndParsing() {
        switch P.parseLanguages(nil) {
        case .success(let langs): XCTAssertEqual(langs, ["zh-Hans", "en-US"])
        case .failure: XCTFail("default langs")
        }
        switch P.parseLanguages("zh-Hans, en-US, ja-JP") {
        case .success(let langs): XCTAssertEqual(langs, ["zh-Hans", "en-US", "ja-JP"])
        case .failure: XCTFail("parsed langs")
        }
        switch P.parseLanguages("not a lang!") {
        case .failure(let error): XCTAssertEqual(error, .invalidLanguage)
        case .success: XCTFail("bad lang")
        }
    }

    func testRegionCannotFallBackToWholeWindow() throws {
        XCTAssertNil(try P.parseRegion(nil).get())
        for raw in ["", " ", "-1,0,2,2", "0,-1,2,2", "0,0,inf,1"] {
            XCTAssertEqual(P.parseRegion(raw), .failure(.invalidRegion))
        }
        let edge = try XCTUnwrap(P.parseRegion("90,40,10,10").get())
        XCTAssertTrue(edge.fits(windowWidth: 100, windowHeight: 50))
        XCTAssertFalse(edge.fits(windowWidth: 99, windowHeight: 50))
        XCTAssertFalse(edge.fits(windowWidth: 100, windowHeight: 39))
        XCTAssertFalse(edge.fits(windowWidth: .infinity, windowHeight: 50))
        XCTAssertFalse(P.Region(x: 1, y: 1, w: .leastNonzeroMagnitude, h: 1)
            .fits(windowWidth: 100, windowHeight: 50))
    }

    func testRegionAndConfidence() {
        switch P.parseRegion("10,20,30,40") {
        case .success(let region):
            XCTAssertEqual(region, P.Region(x: 10, y: 20, w: 30, h: 40))
        case .failure: XCTFail("region")
        }
        switch P.parseRegion("10,20,0,40") {
        case .failure(let error): XCTAssertEqual(error, .invalidRegion)
        case .success: XCTFail("zero width")
        }
        switch P.parseConfidence("0.5") {
        case .success(let value): XCTAssertEqual(value, 0.5)
        case .failure: XCTFail("confidence")
        }
        switch P.parseConfidence("1.5") {
        case .failure(let error): XCTAssertEqual(error, .invalidConfidence)
        case .success: XCTFail("bad confidence")
        }
    }

    func testAdmissionAndBoxConversion() {
        switch P.admit(hasWindowTarget: false, privateMode: false) {
        case .failure(let error): XCTAssertEqual(error, .missingTarget)
        case .success: XCTFail("needs window")
        }
        switch P.admit(hasWindowTarget: true, privateMode: true) {
        case .success: break
        case .failure: XCTFail("private window")
        }
        // Vision origin is lower-left. A box at the top of a 100x100 image
        // covering y=0.8...1.0 becomes window y=0 after the top-left conversion.
        let converted = P.boxes(normalizedX: 0.1, normalizedY: 0.8, normalizedW: 0.2, normalizedH: 0.2,
                                imageWidth: 100, imageHeight: 100,
                                windowOriginX: 50, windowOriginY: 80,
                                windowWidth: 100, windowHeight: 100)
        XCTAssertEqual(converted?.window.x ?? -1, 10, accuracy: 0.001)
        XCTAssertEqual(converted?.window.y ?? -1, 0, accuracy: 0.001)
        XCTAssertEqual(converted?.global.x ?? -1, 60, accuracy: 0.001)
        XCTAssertEqual(converted?.global.y ?? -1, 80, accuracy: 0.001)
        XCTAssertEqual(converted?.window.centerX ?? -1, 20, accuracy: 0.001)
    }

    func testCroppedBoxKeepsWholeWindowOriginOnBothAxes() throws {
        let region = P.Region(x: 17, y: 187, w: 180, h: 36)
        let hit = try XCTUnwrap(P.boxes(normalizedX: 0.25, normalizedY: 0.5, normalizedW: 0.5, normalizedH: 0.25,
                                        imageWidth: 360, imageHeight: 72, windowOriginX: -800, windowOriginY: 70,
                                        windowWidth: 420, windowHeight: 248, region: region))
        XCTAssertEqual(hit.window, .init(x: 62, y: 196, w: 90, h: 9))
        XCTAssertEqual(hit.global, .init(x: -738, y: 266, w: 90, h: 9))
        XCTAssertNil(P.boxes(normalizedX: 0, normalizedY: 0, normalizedW: 1, normalizedH: 1,
                             imageWidth: 360, imageHeight: 72, windowOriginX: 0, windowOriginY: 0,
                             windowWidth: 420, windowHeight: 200, region: region))
    }

    func testLookupRequiresUniqueHitForClicks() {
        let a = P.Block(text: "Save", confidence: 0.9,
                        window: .init(x: 1, y: 2, w: 10, h: 8),
                        global: .init(x: 11, y: 12, w: 10, h: 8))
        let b = P.Block(text: "Save As", confidence: 0.8,
                        window: .init(x: 3, y: 4, w: 10, h: 8),
                        global: .init(x: 13, y: 14, w: 10, h: 8))
        switch P.lookup([a, b], query: "Save", contains: true, minConfidence: 0.3) {
        case .success(let hits): XCTAssertEqual(hits.count, 2)
        case .failure: XCTFail("contains hits")
        }
        switch P.uniqueHit([a, b], query: "Save", contains: false, minConfidence: 0.3) {
        case .success(let hit): XCTAssertEqual(hit.text, "Save")
        case .failure: XCTFail("exact unique")
        }
        switch P.uniqueHit([a, b], query: "Save", contains: true, minConfidence: 0.3) {
        case .failure(let error): XCTAssertEqual(error, .ambiguous)
        case .success: XCTFail("ambiguous contains")
        }
        switch P.uniqueHit([a], query: "Missing", contains: true, minConfidence: 0.3) {
        case .failure(let error): XCTAssertEqual(error, .noMatch)
        case .success: XCTFail("missing")
        }
        let weak = P.Block(text: "Save", confidence: 0.1,
                           window: a.window, global: a.global)
        switch P.uniqueHit([weak], query: "Save", contains: false, minConfidence: 0.3) {
        case .failure(let error): XCTAssertEqual(error, .noMatch)
        case .success: XCTFail("low confidence")
        }
    }
}
