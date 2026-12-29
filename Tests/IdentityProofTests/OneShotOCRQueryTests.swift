import Foundation
import XCTest
@testable import IdentityProof

final class OneShotOCRQueryTests: XCTestCase {
    private let target: [String: Any] = [
        "one_shot": true, "private": true, "join_lines": true, "pid": 123, "window_id": 456
    ]

    private func make(_ extra: [String: Any] = [:]) -> OneShotOCRQuery? {
        OneShotOCRQuery(target.merging(extra) { _, new in new })
    }

    private func sample(query: String? = "save as") throws -> [String: Any] {
        let box = VisionOCRPolicy.Box(x: 5, y: 6, w: 40, h: 20)
        let line = VisionOCRPolicy.Block(text: "Save As", confidence: 0.9, window: box, global: box)
        var raw = try VisionOCRPolicy.lineReceipt(blocks: [line], languages: ["en-US"], privateMode: true,
            region: .init(x: 0, y: 0, w: 100, h: 50), minConfidence: 0.3, query: query, contains: false)
        raw["pid"] = 123
        raw["windowId"] = 456
        raw["captureExecutorPID"] = 789
        raw["recognitionLevel"] = "fast"
        return raw
    }

    private var filter: [String: Any] {
        ["query": "save as", "lang": "en-US", "region": "0,0,100,50", "fast": true]
    }

    func testOnlyFixedPrivateOCRArgumentsCanBeBuilt() {
        let base = ["ocr", "--private", "--join-lines", "--pid", "123", "--window-id", "456"]
        XCTAssertEqual(make()?.arguments, base)
        XCTAssertEqual(make(filter)?.arguments,
                       base + ["--lang", "en-US", "--fast", "--region", "0,0,100,50", "--query", "save as"])
        XCTAssertEqual(make(["query": "存储为 文件", "contains": true])?.arguments,
                       base + ["--query", "存储为 文件", "--contains"])
        XCTAssertNotNil(make(["pid": Int32.max, "window_id": UInt32.max, "min_confidence": 0.0]))
        for key in target.keys {
            XCTAssertNil(OneShotOCRQuery(target.filter { $0.key != key }))
            XCTAssertNil(make([key: NSNull()]))
        }
    }

    func testRefusesScopeOverridesAndUnusableFilters() {
        let invalid: [[String: Any]] = [
            ["app": "other"], ["lane": "default"], ["background": true], ["one_shot": false],
            ["allow_global": false], ["allow_foreground": true], ["private": 1], ["join_lines": false],
            ["window_id": -1], ["window_id": 0], ["window_id": 4_294_967_296], ["pid": 2_147_483_648],
            ["pid": true], ["pid": "123"], ["pid": 3.5], ["contains": true], ["fast": true],
            ["query": "--lane"], ["query": "x\nx"], ["query": "x\u{0}y"], ["query": NSNull()],
            ["query": String(repeating: "🍊", count: 1025)], ["fast": 1, "lang": "en-US"],
            ["lang": "zh-Hans,,en-US"], ["lang": "--private"], ["region": "1,2,3,0"],
            ["region": "0,0,nan,3"], ["region": ""], ["min_confidence": false],
            ["min_confidence": -1], ["min_confidence": Double.nan], ["min_confidence": "0.5"]
        ]
        for input in invalid { XCTAssertNil(make(input), "\(input.keys)") }
    }

    func testExactReceiptRetainsOnlyTheRequestedResult() throws {
        let request = try XCTUnwrap(make(filter))
        XCTAssertTrue(request.fits(windowWidth: 100, windowHeight: 50))
        XCTAssertFalse(request.fits(windowWidth: 99, windowHeight: 50))
        var raw = try sample()
        raw["timingMs"] = ["capture": 100, "preparation": 3, "recognition": 30]
        raw["frontmostAfter"] = ["name": "unrelated"]
        raw["additionalDiagnostic"] = "unrelated"
        let wire = try JSONSerialization.data(withJSONObject: raw)
        let decoded = try XCTUnwrap(JSONSerialization.jsonObject(with: wire) as? [String: Any])
        let checked = try XCTUnwrap(request.checkedReceipt(decoded, executor: 789))
        XCTAssertNil(checked["frontmostAfter"])
        XCTAssertNil(checked["additionalDiagnostic"])
        XCTAssertEqual(checked["count"] as? Int, 1)
        XCTAssertNotNil(checked["timingMs"])
        XCTAssertNil(request.checkedReceipt(raw, executor: 790))
    }

    func testWorkerIdentityAndQueryCannotBeSubstituted() throws {
        let request = try XCTUnwrap(make(filter))
        let valid = try sample()
        let invalid: [[String: Any]] = [
            ["pid": 124], ["windowId": 789], ["private": false], ["ok": 1], ["readOnly": 1],
            ["joinLines": false], ["screenshotSentToLLM": true], ["schema": "other"], ["app": "other"],
            ["recognitionLevel": "accurate"], ["languages": ["de-DE"]], ["count": 0], ["sourceCount": true],
            ["sourceCount": 257], ["query": "SAVE AS"], ["contains": true], ["minConfidence": 0.4],
            ["region": ["x": 0, "y": 0, "w": 101, "h": 50]], ["timingMs": ["capture": "data"]]
        ]
        for change in invalid {
            XCTAssertNil(request.checkedReceipt(valid.merging(change) { _, new in new }, executor: 789), "\(change.keys)")
        }
        XCTAssertNil(try request.checkedReceipt(sample(query: nil), executor: 789))
    }

    func testRejectsMalformedOrUnrelatedBlocks() throws {
        let request = try XCTUnwrap(make(filter))
        var raw = try sample()
        let line = try XCTUnwrap((raw["blocks"] as? [[String: Any]])?.first)
        let invalid: [[String: Any]] = [
            ["text": "Cancel"], ["confidence": 0.1], ["confidence": true], ["window": [:]], ["extra": "text"],
            ["sourceIndices": []], ["sourceIndices": [true]], ["sourceIndices": [1]], ["sourceIndices": [0, 0]]
        ]
        for change in invalid {
            raw["blocks"] = [line.merging(change) { _, new in new }]
            XCTAssertNil(request.checkedReceipt(raw, executor: 789), "\(change.keys)")
        }
    }

    func testEmptyCompleteUnfilteredSampleIsAllowed() throws {
        let request = try XCTUnwrap(make())
        var raw = try VisionOCRPolicy.lineReceipt(blocks: [], languages: VisionOCRPolicy.defaultLanguages,
            privateMode: true, region: nil, minConfidence: 0.3, query: nil, contains: false)
        raw["pid"] = 123
        raw["windowId"] = 456
        raw["captureExecutorPID"] = 789
        XCTAssertNotNil(request.checkedReceipt(raw, executor: 789))
        raw["query"] = "unexpected"
        XCTAssertNil(request.checkedReceipt(raw, executor: 789))
    }
}
