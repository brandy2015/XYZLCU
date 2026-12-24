import XCTest
@testable import IdentityProof

final class GuideSessionPolicyTests: XCTestCase {
    func testGuideModeRefusesMutationsAndAllowsPointing() {
        XCTAssertTrue(GuideSessionPolicy.isGuideMode("guide"))
        XCTAssertFalse(GuideSessionPolicy.isGuideMode("live"))
        XCTAssertFalse(GuideSessionPolicy.permits(command: "click", guideMode: true))
        XCTAssertFalse(GuideSessionPolicy.permits(command: "type", guideMode: true))
        XCTAssertFalse(GuideSessionPolicy.permits(command: "act", guideMode: true))
        XCTAssertTrue(GuideSessionPolicy.permits(command: "guide", guideMode: true))
        XCTAssertTrue(GuideSessionPolicy.permits(command: "observe", guideMode: true))
        XCTAssertTrue(GuideSessionPolicy.permits(command: "click", guideMode: false))
        XCTAssertTrue(GuideSessionPolicy.permits(command: "ocr", guideMode: true))
        XCTAssertTrue(GuideSessionPolicy.permits(command: "dom", subcommand: "status", guideMode: true))
        XCTAssertFalse(GuideSessionPolicy.permits(command: "dom", subcommand: "eval", guideMode: true))
        XCTAssertFalse(GuideSessionPolicy.permits(command: "mobile", subcommand: "swipe", guideMode: true))
        XCTAssertFalse(GuideSessionPolicy.permits(command: "checked-click", guideMode: true))
        XCTAssertFalse(GuideSessionPolicy.permits(command: "live", guideMode: true))
        XCTAssertTrue(GuideSessionPolicy.permits(command: "stream", guideMode: true))
        let receipt = GuideSessionPolicy.receipt(command: "click", guideMode: true)
        XCTAssertEqual(receipt["allowed"] as? Bool, false)
        XCTAssertEqual(receipt["mutatesTarget"] as? Bool, true)
    }
}
