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
        let receipt = GuideSessionPolicy.receipt(command: "click", guideMode: true)
        XCTAssertEqual(receipt["allowed"] as? Bool, false)
        XCTAssertEqual(receipt["mutatesTarget"] as? Bool, true)
    }
}
