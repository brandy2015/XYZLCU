import ApplicationServices
import XCTest
@testable import IdentityProof

final class AXPressCapabilityTests: XCTestCase {
    private func sample(_ actions: [String]?, _ enabled: Bool?,
                        actionStatus: AXError = .success,
                        enabledStatus: AXError = .success) -> AXPressCapability {
        AXPressCapability(actionStatus: actionStatus, actions: actions,
                          enabledStatus: enabledStatus, enabled: enabled)
    }

    func testOnlyAdvertisedAndEnabledPermitsAttempt() {
        let good = sample([kAXPressAction], true)
        XCTAssertTrue(good.canAttemptPress)
        XCTAssertEqual(good.actionState, .advertised)
        XCTAssertEqual(good.enabledState, .enabled)
        XCTAssertFalse(sample([kAXPressAction], false).canAttemptPress)
        XCTAssertEqual(sample([kAXPressAction], false).enabledState, .disabled)
    }

    func testSuccessfulReadWithoutPressIsNotAdvertised() {
        for actions in [[], [kAXShowMenuAction]] {
            let result = sample(actions, true)
            XCTAssertEqual(result.actionState, .notAdvertised)
            XCTAssertFalse(result.canAttemptPress)
        }
    }

    func testProviderErrorsNeverBecomeExplicitAbsenceOrPermission() {
        for error: AXError in [.cannotComplete, .failure, .invalidUIElement, .notImplemented, .actionUnsupported] {
            let result = sample([kAXPressAction], true, actionStatus: error)
            XCTAssertEqual(result.actionState, .unavailable)
            XCTAssertEqual(result.actionStatus, error.rawValue)
            XCTAssertNil(result.actions)
            XCTAssertFalse(result.canAttemptPress)
        }
    }

    func testUnknownEnabledStateRefusesEvenWithAdvertisedPress() {
        let unknown = sample([kAXPressAction], true, enabledStatus: .cannotComplete)
        XCTAssertEqual(unknown.enabledState, .unavailable)
        XCTAssertFalse(unknown.canAttemptPress)
        XCTAssertEqual(sample([kAXPressAction], nil).enabledState, .malformed)
        XCTAssertFalse(sample([kAXPressAction], nil).canAttemptPress)
    }

    func testMalformedOrUnboundedActionListRefuses() {
        for actions: [String]? in [nil, [""], Array(repeating: kAXPressAction, count: 129),
                                    [String(repeating: "x", count: 129)]] {
            let result = sample(actions, true)
            XCTAssertEqual(result.actionState, .malformed)
            XCTAssertNil(result.actions)
            XCTAssertFalse(result.canAttemptPress)
        }
    }
}
