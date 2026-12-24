import XCTest
@testable import IdentityProof

private func describePrivate(_ result: Result<[String: Any], PrivateCapturePolicy.Failure>) -> String {
    switch result {
    case .success: return "success"
    case .failure(let error): return "failure(\(error.rawValue))"
    }
}

final class PrivateCapturePolicyTests: XCTestCase {
    func testPrivateRequiresWindowAndRefusesDisplayFallback() {
        XCTAssertEqual(
            describePrivate(PrivateCapturePolicy.admit(privateMode: true, hasWindowTarget: false, hasDisplay: false,
                                       hasRegion: false, usedDisplayFallback: false)),
            "failure(\(PrivateCapturePolicy.Failure.missingTarget.rawValue))")
        XCTAssertEqual(
            describePrivate(PrivateCapturePolicy.admit(privateMode: true, hasWindowTarget: true, hasDisplay: true,
                                       hasRegion: false, usedDisplayFallback: false)),
            "failure(\(PrivateCapturePolicy.Failure.displayRefused.rawValue))")
        XCTAssertEqual(
            describePrivate(PrivateCapturePolicy.admit(privateMode: true, hasWindowTarget: true, hasDisplay: false,
                                       hasRegion: true, usedDisplayFallback: false)),
            "failure(\(PrivateCapturePolicy.Failure.regionRefused.rawValue))")
        XCTAssertEqual(
            describePrivate(PrivateCapturePolicy.admit(privateMode: true, hasWindowTarget: true, hasDisplay: false,
                                       hasRegion: false, usedDisplayFallback: true)),
            "failure(\(PrivateCapturePolicy.Failure.fallbackRefused.rawValue))")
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
