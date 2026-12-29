import XCTest
@testable import IdentityProof

final class CompactElementContractTests: XCTestCase {
    func testGuardedRefsRoundTripOnlyCanonicalTokens() throws {
        let id = try XCTUnwrap(UUID(uuidString: "f6863ae9-5d60-4483-90f7-3b19d3b86718"))
        for index in [1, 10, 999, 9999, 10_000] {
            let ref = try XCTUnwrap(CompactElementRef(index: index, generation: id))
            XCTAssertEqual(CompactElementRef.parse(ref.token), ref)
            XCTAssertNotEqual(CompactElementRef.parse("#\(index)"), ref)
            XCTAssertEqual(try ActionPreviewPolicy.plan(mode: .live, actionRaw: "press", refRaw: ref.token,
                                                       label: nil, circle: false).get().ref, ref)
        }
        let suffix = id.uuidString.lowercased()
        for bad in ["1@", "#01@", "#0@", "#+1@", "#10001@", "[1]@", "#1@@", " #1@", "#１@"] {
            XCTAssertNil(CompactElementRef.parse(bad + suffix))
        }
        for bad in ["", id.uuidString, suffix + " ", suffix + "\0", suffix + "\n", "invalid", String(suffix.dropLast())] {
            XCTAssertNil(CompactElementRef.parse("#1@" + bad))
        }
    }

    func testGuardedRecheckRequiresOriginalGenerationAndUnshortenedLabel() throws {
        let ref = try XCTUnwrap(CompactElementRef(index: 2, generation: UUID()))
        let planned = CompactElementSnapshot(ref: ref, role: "AXButton", title: "Same visible prefix",
                                             enabled: true, focused: false,
                                             frame: CompactFrame(x: 4, y: 5, w: 90, h: 22),
                                             pid: 8, windowID: 12, labelDigest: Data([1, 2]))
        XCTAssertNil(CompactElementContract.recheck(planned: planned, live: planned, requireEnabled: true))
        XCTAssertEqual(planned.object["ref"] as? String, ref.token)
        XCTAssertNil(planned.object["labelDigest"])
        var sample = planned
        sample.ref = try XCTUnwrap(CompactElementRef(index: 2, generation: UUID()))
        XCTAssertEqual(CompactElementContract.recheck(planned: planned, live: sample, requireEnabled: true), .generationChanged)
        sample.ref = try XCTUnwrap(CompactElementRef(index: 2))
        XCTAssertEqual(CompactElementContract.recheck(planned: planned, live: sample, requireEnabled: true), .generationChanged)
        sample = planned
        sample.labelDigest = Data([1, 3])
        XCTAssertEqual(CompactElementContract.recheck(planned: planned, live: sample, requireEnabled: false), .labelChanged)
        sample.labelDigest = nil
        XCTAssertEqual(CompactElementContract.recheck(planned: sample, live: sample, requireEnabled: true), .labelChanged)
    }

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
