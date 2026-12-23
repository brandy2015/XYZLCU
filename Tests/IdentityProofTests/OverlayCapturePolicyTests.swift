import XCTest
@testable import IdentityProof

final class OverlayCapturePolicyTests: XCTestCase {
    func testDefaultHidesOverlaysFromCapture() {
        XCTAssertFalse(OverlayCapturePolicy.includeInCapture(nil))
        XCTAssertFalse(OverlayCapturePolicy.includeInCapture(""))
        XCTAssertFalse(OverlayCapturePolicy.includeInCapture("0"))
        XCTAssertEqual(OverlayCapturePolicy.sharingTypeName(includeInCapture: false), "none")
    }

    func testDebugFlagShowsOverlaysInCapture() {
        for value in ["1", "true", "ON", "yes"] {
            XCTAssertTrue(OverlayCapturePolicy.includeInCapture(value), value)
        }
        XCTAssertEqual(OverlayCapturePolicy.sharingTypeName(includeInCapture: true), "readOnly")
        let receipt = OverlayCapturePolicy.receipt(includeInCapture: false)
        XCTAssertEqual(receipt["sharingType"] as? String, "none")
        XCTAssertEqual(receipt["includeInCapture"] as? Bool, false)
    }
}
