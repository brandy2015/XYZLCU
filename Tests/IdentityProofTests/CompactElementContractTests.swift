import XCTest
@testable import IdentityProof

final class CompactElementContractTests: XCTestCase {
    func testParseAcceptsHashBareAndBracketForms() {
        XCTAssertEqual(CompactElementRef.parse("#3")?.token, "#3")
        XCTAssertEqual(CompactElementRef.parse("3")?.index, 3)
        XCTAssertEqual(CompactElementRef.parse("[12]")?.index, 12)
        XCTAssertNil(CompactElementRef.parse("#0"))
        XCTAssertNil(CompactElementRef.parse("03"))
        XCTAssertNil(CompactElementRef.parse("#"))
        XCTAssertNil(CompactElementRef.parse("-1"))
        XCTAssertNil(CompactElementRef.parse("#3a"))
    }

    func testRecheckDetectsRoleBoundsPidAndMissing() throws {
        let ref = try XCTUnwrap(CompactElementRef.parse("#2"))
        let frame = CompactFrame(x: 10, y: 20, w: 80, h: 24)
        let planned = CompactElementSnapshot(ref: ref, role: "AXButton", title: "Save", enabled: true,
                                             focused: false, frame: frame, pid: 42, windowID: 9)
        XCTAssertNil(CompactElementContract.recheck(planned: planned, live: planned, requireEnabled: true))
        XCTAssertEqual(CompactElementContract.recheck(planned: planned, live: nil, requireEnabled: true), .missing)

        var role = planned; role.role = "AXCheckBox"
        XCTAssertEqual(CompactElementContract.recheck(planned: planned, live: role, requireEnabled: true), .roleChanged)

        var moved = planned; moved.frame = CompactFrame(x: 40, y: 20, w: 80, h: 24)
        XCTAssertEqual(CompactElementContract.recheck(planned: planned, live: moved, requireEnabled: true), .boundsDrift)

        var close = planned; close.frame = CompactFrame(x: 11, y: 21, w: 80, h: 24)
        XCTAssertNil(CompactElementContract.recheck(planned: planned, live: close, requireEnabled: true))

        var pid = planned; pid.pid = 99
        XCTAssertEqual(CompactElementContract.recheck(planned: planned, live: pid, requireEnabled: true), .pidChanged)

        var window = planned; window.windowID = 11
        XCTAssertEqual(CompactElementContract.recheck(planned: planned, live: window, requireEnabled: true), .windowChanged)

        var disabled = planned; disabled.enabled = false
        XCTAssertEqual(CompactElementContract.recheck(planned: planned, live: disabled, requireEnabled: true), .disabled)

        var unknown = planned; unknown.enabled = nil
        XCTAssertEqual(CompactElementContract.recheck(planned: planned, live: unknown, requireEnabled: true), .unknownEnabled)
        XCTAssertNil(CompactElementContract.recheck(planned: planned, live: unknown, requireEnabled: false))
    }

    func testActionReceiptOmitsDispatchWhenRecheckFails() throws {
        let ref = try XCTUnwrap(CompactElementRef.parse("#1"))
        let planned = CompactElementSnapshot(ref: ref, role: "AXButton", title: "OK", enabled: true,
                                             focused: false, frame: CompactFrame(x: 1, y: 2, w: 3, h: 4),
                                             pid: 7, windowID: 8)
        let receipt = CompactElementContract.actionReceipt(ref: ref, action: "press", planned: planned,
                                                           recheck: .boundsDrift, dispatched: false,
                                                           readback: nil, verified: nil)
        XCTAssertEqual(receipt["ref"] as? String, "#1")
        XCTAssertEqual(receipt["rechecked"] as? Bool, false)
        XCTAssertEqual(receipt["dispatched"] as? Bool, false)
        XCTAssertEqual(receipt["recheck"] as? String, "ELEMENT_BOUNDS_DRIFT")
    }
}
