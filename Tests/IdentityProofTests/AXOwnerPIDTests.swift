import ApplicationServices
import XCTest
@testable import IdentityProof

final class AXOwnerPIDTests: XCTestCase {
    func testOnlySuccessfulExactPositivePIDIsOwned() {
        XCTAssertEqual(AXOwnerPID.classify(status: .success, observed: 42, expected: 42), .owned)
        XCTAssertEqual(AXOwnerPID.classify(status: .success, observed: 43, expected: 42), .differentProcess)
        XCTAssertEqual(AXOwnerPID.classify(status: .success, observed: 0, expected: 0), .invalid)
        XCTAssertEqual(AXOwnerPID.classify(status: .success, observed: -1, expected: 42), .invalid)
        XCTAssertEqual(AXOwnerPID.classify(status: .success, observed: 42, expected: 0), .invalid)
    }

    func testProviderFailureNeverProvesOwnershipEvenWithMatchingPID() {
        for status: AXError in [.cannotComplete, .invalidUIElement, .failure, .apiDisabled, .noValue] {
            XCTAssertEqual(AXOwnerPID.classify(status: status, observed: 42, expected: 42), .unavailable(status.rawValue))
        }
    }
}
