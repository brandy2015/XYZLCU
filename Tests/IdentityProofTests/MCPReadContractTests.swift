import Foundation
import XCTest
@testable import IdentityProof

final class MCPReadContractTests: XCTestCase {
    typealias Contract = MCPReadContract

    private func wire(_ text: String) -> [String: Any] {
        ["isError": false, "content": [["type": "text", "text": text]]]
    }

    private func encoded(_ object: [String: Any]) throws -> [String: Any] {
        wire(String(decoding: try JSONSerialization.data(withJSONObject: object), as: UTF8.self))
    }

    private func reject(_ result: [String: Any], by contract: Contract = .verifyText,
                        file: StaticString = #filePath, line: UInt = #line) {
        let reply = contract.checked(result)
        XCTAssertEqual(reply["isError"] as? Bool, true, file: file, line: line)
        XCTAssertNil(reply["structuredContent"], file: file, line: line)
        XCTAssertTrue(String(describing: reply).contains("MCP_INVALID_READ_RESULT"), file: file, line: line)
        XCTAssertFalse(String(describing: reply).contains("sensitive"), file: file, line: line)
    }

    private func comparison(_ outcome: GuardedTextComparison.Outcome) -> [String: Any] {
        var object = outcome.object
        object["pid"] = 781
        object["windowId"] = 123
        object["pointerBefore"] = ["x": -1500.5, "y": 1]
        object["frontmostAfter"] = ["pid": -1, "name": "", "bundleId": ""] as [String: Any]
        return object
    }

    func testOnlyNegotiatedStructuredVersionAndSmallReadToolsAreDescribed() throws {
        XCTAssertTrue(Contract.supported(protocolVersion: "2025-06-18"))
        for version in [nil, "2024-11-05", "2025-03-26", "2025-11-25", "unknown"] {
            XCTAssertFalse(Contract.supported(protocolVersion: version))
        }
        for other in ["act", "xyzlcu", "observe", "screenshot", "ocr", "batch", "unknown"] {
            XCTAssertNil(Contract.describe(["name": other])["outputSchema"])
        }
        for contract in Contract.allCases {
            let tool = Contract.describe(["name": contract.rawValue, "description": "read"])
            let schema = try XCTUnwrap(tool["outputSchema"] as? [String: Any])
            XCTAssertTrue(JSONSerialization.isValidJSONObject(schema))
            XCTAssertEqual(schema["type"] as? String, "object")
            XCTAssertEqual(schema["additionalProperties"] as? Bool, false)
            XCTAssertEqual(tool["description"] as? String, "read")
            let keys = try XCTUnwrap(schema["required"] as? [String])
            XCTAssertEqual(keys, keys.sorted())
            let properties = try XCTUnwrap(schema["properties"] as? [String: Any])
            XCTAssertTrue(Set(keys).isSubset(of: properties.keys))
        }
    }

    func testActiveInactiveAndFailedFocusPreserveOriginalText() throws {
        let active: [String: Any] = ["active": true, "available": false, "pid": 44, "windowId": 9,
                                     "session": "sample", "app": "fixture", "window": "未命名 ①",
                                     "borderRequested": true, "borderStatus": "unavailable", "borderRunning": false]
        for sample in [active, ["active": false], ["active": false, "state": "focus-failed", "hint": "review"]] {
            let original = try encoded(sample)
            let response = Contract.focusStatus.checked(original)
            XCTAssertEqual(response["content"] as? [[String: String]], original["content"] as? [[String: String]])
            let object = try XCTUnwrap(response["structuredContent"] as? [String: Any])
            XCTAssertTrue(NSDictionary(dictionary: sample).isEqual(to: object))
        }
    }

    func testInconsistentFocusFieldsAndBooleanIntegersRefuse() throws {
        let inputs: [[String: Any]] = [[:], ["active": 1], ["active": true], ["active": false, "session": "sensitive"],
                                       ["active": false, "windowId": 1], ["active": false, "state": "running"],
                                       ["active": true, "available": true, "session": "ok", "pid": true,
                                        "windowId": 1, "app": "", "window": "sensitive"]]
        for object in inputs { reject(try encoded(object), by: .focusStatus) }
    }

    func testComparisonsPreserveSuccessfulNegativeResults() throws {
        for outcome in [GuardedTextComparison.Outcome.matched, .different, .unstable] {
            let sample = comparison(outcome)
            let response = Contract.verifyText.checked(try encoded(sample))
            let object = try XCTUnwrap(response["structuredContent"] as? [String: Any])
            XCTAssertEqual(object["status"] as? String, outcome.rawValue)
            XCTAssertTrue(NSDictionary(dictionary: sample).isEqual(to: object))
        }
    }

    func testUnexpectedContentTypesPrivacyLeaksAndUntrueVerificationAreRejected() throws {
        let bad: [(String, Any)] = [
            ("expected", "sensitive"), ("value", "sensitive"), ("title", "sensitive"),
            ("samples", 2), ("samples", 3.5), ("pid", 0), ("windowId", "44"), ("matches", 1),
            ("matches", false), ("stable", false), ("status", "different"), ("status", "missing"),
            ("businessEffectVerified", true), ("dispatched", true), ("retrySafe", true),
            ("pointerBefore", ["x": true, "y": false]), ("frontmostAfter", ["value": "sensitive"])
        ]
        for (key, value) in bad {
            var input = comparison(.matched)
            input[key] = value
            reject(try encoded(input))
        }
        for key in GuardedTextComparison.Outcome.matched.object.keys {
            var input = comparison(.matched)
            input.removeValue(forKey: key)
            reject(try encoded(input))
        }
    }

    func testOversizeMixedContentAndMalformedJSONCannotProduceStructuredSuccess() {
        let original = #"{"active":false}"#
        let full = original + String(repeating: " ", count: Contract.maximumBytes - original.utf8.count)
        XCTAssertNotNil(Contract.focusStatus.checked(wire(full))["structuredContent"])
        reject(wire(full + " "), by: .focusStatus)
        for text in ["sensitive", "[]", "{}", original + original, original + " sensitive"] {
            reject(wire(text), by: .focusStatus)
        }
        let rows = [["type": "text", "text": original], ["type": "text", "text": "sensitive"]]
        reject(["isError": false, "content": rows], by: .focusStatus)
        reject(["isError": false, "content": [["type": "image"]]], by: .focusStatus)
        reject(["isError": 0, "content": [rows[0]]], by: .focusStatus)
        reject(["content": [rows[0]]], by: .focusStatus)
    }

    func testExistingToolErrorRemainsAnErrorWithoutStructuredData() {
        var failure = wire("STALE_OBSERVATION")
        failure["isError"] = true
        failure["structuredContent"] = ["matched": true]
        let result = Contract.verifyText.checked(failure)
        XCTAssertEqual(result["isError"] as? Bool, true)
        XCTAssertNil(result["structuredContent"])
        XCTAssertTrue(String(describing: result).contains("STALE_OBSERVATION"))
    }
}
