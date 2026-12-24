import XCTest
@testable import IdentityProof

final class CapturePermissionEpochTests: XCTestCase {
    func testFreshPositiveObservationsKeepCurrentRequest() {
        var gate = CapturePermissionEpoch()
        var request = CapturePermissionRequest()
        for _ in 0..<5 {
            XCTAssertTrue(request.validate(gate.observe(granted: true)))
        }
        XCTAssertFalse(request.refused)
    }

    func testInitialDenialIsTerminalEvenAfterGrant() {
        var gate = CapturePermissionEpoch()
        var request = CapturePermissionRequest()
        XCTAssertFalse(request.validate(gate.observe(granted: false)))
        XCTAssertTrue(request.refused)
        XCTAssertFalse(request.validate(gate.observe(granted: true)))
    }

    func testRevocationAfterAcquisitionRefusesPublication() {
        var gate = CapturePermissionEpoch()
        var request = CapturePermissionRequest()
        XCTAssertTrue(request.validate(gate.observe(granted: true)))
        XCTAssertFalse(request.validate(gate.observe(granted: false)))
        XCTAssertFalse(request.validate(gate.observe(granted: true)))
    }

    func testDenialObservedByAnotherRequestInvalidatesOldInFlightRequest() {
        var gate = CapturePermissionEpoch()
        var original = CapturePermissionRequest()
        var concurrent = CapturePermissionRequest()
        XCTAssertTrue(original.validate(gate.observe(granted: true)))
        XCTAssertFalse(concurrent.validate(gate.observe(granted: false)))
        let renewed = gate.observe(granted: true)
        XCTAssertFalse(original.validate(renewed))
        var fresh = CapturePermissionRequest()
        XCTAssertTrue(fresh.validate(renewed))
    }

    func testEveryDenialInvalidatesOlderEpochs() {
        var gate = CapturePermissionEpoch()
        let first = gate.observe(granted: true)
        XCTAssertNil(gate.observe(granted: false))
        let second = gate.observe(granted: true)
        XCTAssertNotEqual(first, second)
        XCTAssertNil(gate.observe(granted: false))
        XCTAssertNotEqual(second, gate.observe(granted: true))
    }

    func testClosedFrameStateRejectsLateCallbackAfterDenial() {
        var gate = CapturePermissionEpoch()
        var request = CapturePermissionRequest()
        let frames = CaptureFrameState<Int>()
        XCTAssertTrue(request.validate(gate.observe(granted: true)))
        XCTAssertTrue(frames.publish(42))
        if !request.validate(gate.observe(granted: false)) { frames.stop() }
        XCTAssertNil(frames.snapshot().frame)
        XCTAssertFalse(frames.publish(43))
        XCTAssertFalse(request.validate(gate.observe(granted: true)))
    }
}
