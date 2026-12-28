import Foundation
import XCTest
@testable import IdentityProof

final class MCPInputContractTests: XCTestCase {
    private let base = ["table-rows", "--table-id", "orders"]

    private func table(_ extra: [String: Any]) -> [String]? {
        MCPInputContract.tableArguments(["table_id": "orders"].merging(extra) { _, value in value })
    }

    func testRowsUseZeroBasedOffsetsAndCanSelectTheFirstRow() {
        XCTAssertEqual(table([:]), base)
        XCTAssertEqual(table(["row_offset": 0, "row_limit": 50]),
                       base + ["--row-offset", "0", "--row-limit", "50"])
        XCTAssertEqual(table(["select_index": 0, "expected_cell": "第一行"]),
                       base + ["--select-index", "0", "--expected-cell", "第一行"])
        for number in [0, 0.25, 1] {
            XCTAssertEqual(table(["scroll_fraction": number])?.suffix(2),
                           ["--scroll-fraction", NSNumber(value: number).stringValue])
        }
    }

    func testIntegralJSONNumbersCanonicalizeWithoutRounding() throws {
        let data = Data(#"[0.0, 1.0, 10e0, 1.25, 1.00000000000000001, 9223372036854775808, true, "1", null]"#.utf8)
        let values = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [Any])
        XCTAssertEqual(values.map { MCPInputContract.integer($0, in: 0...Int.max) },
                       [0, 1, 10, nil, nil, nil, nil, nil, nil])
        XCTAssertEqual(table(["row_offset": 0.0, "row_limit": 1.0]),
                       base + ["--row-offset", "0", "--row-limit", "1"])
        for raw in [Double.infinity, -Double.infinity, Double.nan] {
            XCTAssertNil(table(["row_offset": raw]))
            XCTAssertNil(table(["scroll_fraction": raw]))
        }
    }

    func testMixedOrPartialRequestsCannotDegradeToAPageOrMutation() {
        let invalid: [[String: Any]] = [
            ["select_index": 0], ["expected_cell": "id"], ["row_offset": -1], ["row_limit": 0],
            ["row_limit": 51], ["row_limit": false], ["select_index": -1, "expected_cell": "id"],
            ["select_index": 0, "expected_cell": "id", "row_offset": 0],
            ["select_index": 0, "expected_cell": "id", "scroll_fraction": 0.5],
            ["row_limit": 20, "scroll_fraction": 0], ["scroll_fraction": -0.1], ["scroll_fraction": 1.01],
            ["scroll_fraction": false], ["scroll_fraction": "1"], ["row_offset": NSNull()],
            ["scroll_fraction": NSDecimalNumber(string: "1.00000000000000000001")], ["offset": 0]
        ]
        for input in invalid { XCTAssertNil(table(input), "\(input.keys)") }
    }

    func testByteBudgetsAndOptionLiteralsAreEnforcedBeforeDispatch() {
        let id = String(repeating: "🍎", count: 64)
        let text = String(repeating: "🍎", count: 256)
        XCTAssertNotNil(table(["table_id": id, "select_index": 0, "expected_cell": text]))
        XCTAssertNil(table(["table_id": id + "x"]))
        XCTAssertNil(table(["select_index": 0, "expected_cell": text + "x"]))
        for invalid in ["", "\r\n", "--row-offset", "--lane", "a\u{0}b"] {
            XCTAssertNil(table(["table_id": invalid]))
            XCTAssertNil(table(["select_index": 0, "expected_cell": invalid]))
        }
        XCTAssertEqual(table(["select_index": 3, "expected_cell": "-23"])?.last, "-23")
    }

    func testFieldSchemasDescribeTheRuntimeBounds() throws {
        let properties = try XCTUnwrap(MCPInputContract.tableRows["properties"] as? [String: [String: Any]])
        for name in ["row_offset", "select_index"] {
            XCTAssertEqual(properties[name]?["minimum"] as? Int, 0)
        }
        XCTAssertEqual(properties["row_limit"]?["maximum"] as? Int, MCPInputContract.maximumPageSize)
        let verify = try XCTUnwrap(MCPInputContract.verifyText["properties"] as? [String: [String: Any]])
        XCTAssertEqual(verify["expected"]?["maxLength"] as? Int, GuardedTextComparison.maximumUnits)
        for schema in [MCPInputContract.tableRows, MCPInputContract.verifyText, MCPInputContract.observationFields] {
            XCTAssertTrue(JSONSerialization.isValidJSONObject(schema))
        }
    }
}
