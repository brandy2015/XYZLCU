import XCTest
@testable import IdentityProof

final class PrivateCapturePolicyTests: XCTestCase {
    func testPrivateRequiresWindowAndRefusesDisplayFallback() {
        XCTAssertEqual(
            PrivateCapturePolicy.admit(privateMode: true, hasWindowTarget: false, hasDisplay: false,
                                       hasRegion: false, usedDisplayFallback: false),
            .failure(.missingTarget))
        XCTAssertEqual(
            PrivateCapturePolicy.admit(privateMode: true, hasWindowTarget: true, hasDisplay: true,
                                       hasRegion: false, usedDisplayFallback: false),
            .failure(.displayRefused))
        XCTAssertEqual(
            PrivateCapturePolicy.admit(privateMode: true, hasWindowTarget: true, hasDisplay: false,
                                       hasRegion: true, usedDisplayFallback: false),
            .failure(.regionRefused))
        XCTAssertEqual(
            PrivateCapturePolicy.admit(privateMode: true, hasWindowTarget: true, hasDisplay: false,
                                       hasRegion: false, usedDisplayFallback: true),
            .failure(.fallbackRefused))
    }

    func testPrivateWindowCaptureSucceedsAndNonPrivateIsNoOp() throws {
        let ok = try PrivateCapturePolicy.admit(privateMode: true, hasWindowTarget: true, hasDisplay: false,
                                                hasRegion: false, usedDisplayFallback: false).get()
        XCTAssertEqual(ok["private"] as? Bool, true)
        XCTAssertEqual(ok["unrelatedWindowsMasked"] as? Bool, true)
        XCTAssertEqual(ok["displayFallback"] as? Bool, false)
        let off = try PrivateCapturePolicy.admit(privateMode: false, hasWindowTarget: false, hasDisplay: true,
                                                 hasRegion: false, usedDisplayFallback: true).get()
        XCTAssertEqual(off["private"] as? Bool, false)
    }
}
