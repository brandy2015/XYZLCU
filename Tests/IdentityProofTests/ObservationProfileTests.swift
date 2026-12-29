import XCTest
@testable import IdentityProof

final class ObservationProfileTests: XCTestCase {
    private let window = CGRect(x: -200, y: 100, width: 300, height: 300)

    private func element(_ index: Int, _ title: String, _ role: String = "AXButton",
                         x: Int = -180, y: Int = 110) throws -> CompactElementSnapshot {
        CompactElementSnapshot(ref: try XCTUnwrap(CompactElementRef(index: index)),
                               role: role, title: title, enabled: true, focused: false,
                               frame: CompactFrame(x: x, y: y, w: 30, h: 30), pid: 8, windowID: 9)
    }

    func testDuplicateLabelsInProjectionOrderAcrossRoles() throws {
        let elements = try [element(1, "  打开  文件", x: 20, y: 320), element(2, "关闭"),
                            element(3, "打开 文件", "AXLink")]
        let rows = ObservationHint.make(elements, window: window)
        XCTAssertEqual(rows.count, elements.count)
        XCTAssertEqual(rows[0]?.reason, "duplicate_title")
        XCTAssertEqual(rows[0]?.ordinal, 1)
        XCTAssertEqual(rows[0]?.matches, 2)
        XCTAssertEqual(rows[0]?.region, "bottom-right")
        XCTAssertNil(rows[1])
        XCTAssertEqual(rows[2]?.ordinal, 2)
        XCTAssertEqual(rows[2]?.region, "top-left")
    }

    func testEmptyNamesGroupByRoleAndNeverInventMissingGeometry() throws {
        var elements = try [element(1, " "), element(2, "", "AXLink"), element(3, "", x: 400)]
        elements[1].frame = nil
        let rows = ObservationHint.make(elements, window: window)
        XCTAssertEqual(rows[0]?.matches, 2)
        XCTAssertEqual(rows[1]?.reason, "empty_title")
        XCTAssertEqual(rows[1]?.matches, 1)
        XCTAssertNil(rows[1]?.region)
        XCTAssertNil(rows[2]?.region)
        XCTAssertNil(ObservationHint.make(elements, window: .null)[0]?.region)
    }

    func testOnlyHintMetadataCanLeaveTheProjection() throws {
        let elements = try [element(1, "Private"), element(2, "Private")]
        let hint = try XCTUnwrap(ObservationHint.make(elements, window: window)[0])
        XCTAssertEqual(Set(hint.object.keys), ["reason", "ordinal", "matches", "region"])
        let output = try JSONSerialization.data(withJSONObject: hint.object)
        XCTAssertFalse(String(decoding: output, as: UTF8.self).contains("Private"))
    }

    func testAllProfileCombinationsHaveDistinctDeltaScopes() {
        let scopes = [false, true].flatMap { value in
            [true, false].map { ObservationProfile(controlsOnly: value, hints: $0).scopeFields }
        }
        XCTAssertEqual(Set(scopes).count, 4)
        XCTAssertEqual(ObservationProfile().scopeFields, [])
    }
}
