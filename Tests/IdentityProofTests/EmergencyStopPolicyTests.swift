import XCTest
@testable import IdentityProof

final class EmergencyStopPolicyTests: XCTestCase {
    func testDoubleEscapeInsideWindowTriggers() {
        var detector = DoubleEscapeDetector(windowMilliseconds: 600)
        XCTAssertFalse(detector.noteEscape(at: 1_000))
        XCTAssertTrue(detector.noteEscape(at: 1_400))
    }

    func testSlowSecondEscapeDoesNotTrigger() {
        var detector = DoubleEscapeDetector(windowMilliseconds: 600)
        XCTAssertFalse(detector.noteEscape(at: 1_000))
        XCTAssertFalse(detector.noteEscape(at: 1_800))
        XCTAssertTrue(detector.noteEscape(at: 2_100))
    }

    func testReceiptNeverClaimsRollbackOrReplay() {
        let receipt = EmergencyStopPolicy.receipt(triggeredBy: "double-escape", haltedSubsequent: true)
        XCTAssertEqual(receipt["rolledBack"] as? Bool, false)
        XCTAssertEqual(receipt["replay"] as? Bool, false)
        XCTAssertEqual(receipt["stopped"] as? Bool, true)
    }
}
