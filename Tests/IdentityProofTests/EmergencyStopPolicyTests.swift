import XCTest
@testable import IdentityProof

final class EmergencyStopPolicyTests: XCTestCase {
    func testOneSecondPairsDoNotOverlap() {
        var detector = DoubleEscapeDetector()
        XCTAssertFalse(detector.noteEscape(at: 0))
        XCTAssertTrue(detector.noteEscape(at: 1_000))
        XCTAssertFalse(detector.noteEscape(at: 1_050))
        XCTAssertFalse(detector.noteEscape(at: 2_051))
        XCTAssertTrue(detector.noteEscape(at: 2_951))
    }

    func testStaleRepeatedAndInvalidEventsDoNotTriggerOrExtendTheWindow() {
        var detector = DoubleEscapeDetector()
        XCTAssertFalse(detector.noteEscape(at: 100))
        XCTAssertFalse(detector.noteEscape(at: 100))
        XCTAssertFalse(detector.noteEscape(at: 99))
        XCTAssertFalse(detector.noteEscape(at: .min))
        XCTAssertTrue(detector.noteEscape(at: 1_100))
        XCTAssertFalse(detector.noteEscape(at: .max))
        detector.reset()
        XCTAssertFalse(detector.noteEscape(at: 1))
        XCTAssertFalse(detector.noteEscape(at: .max))
    }

    func testSampledEscapeRequiresARelease() {
        var detector = DoubleEscapeDetector()
        XCTAssertFalse(detector.sampleEscape(isDown: true, at: 10))
        XCTAssertFalse(detector.sampleEscape(isDown: true, at: 100))
        XCTAssertFalse(detector.sampleEscape(isDown: false, at: 200))
        XCTAssertTrue(detector.sampleEscape(isDown: true, at: 950))
        XCTAssertFalse(detector.sampleEscape(isDown: true, at: 960))
        detector.reset()
        XCTAssertFalse(detector.sampleEscape(isDown: true, at: 970))
        XCTAssertFalse(detector.sampleEscape(isDown: false, at: 980))
        XCTAssertTrue(detector.sampleEscape(isDown: true, at: 990))
    }

    func testContinueIsExplicitAndOnlyForOrdinaryFailures() {
        for code: Int32 in [1, 4] {
            XCTAssertTrue(EmergencyStopPolicy.canContinue(after: code, continueOnError: true))
            XCTAssertFalse(EmergencyStopPolicy.canContinue(after: code, continueOnError: false))
        }
        for code: Int32 in [2, 3, 5, 6, 75, 98, -1, .max] {
            XCTAssertFalse(EmergencyStopPolicy.canContinue(after: code, continueOnError: true))
        }
    }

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
