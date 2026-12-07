import Foundation
import XCTest
@testable import IdentityProof

final class SchedulerStreamPolicyTests: XCTestCase {
    func testStrictNewlineFrames() {
        var decoder = SchedulerStreamDecoder()
        XCTAssertTrue(decoder.isAtBoundary)
        for b in Data("abc".utf8) {
            guard case .pending = decoder.feed(b) else { return XCTFail("Premature frame") }
        }
        XCTAssertFalse(decoder.isAtBoundary)
        guard case .frame(let data) = decoder.feed(10) else { return XCTFail("No frame") }
        XCTAssertEqual(data, Data("abc".utf8))
        XCTAssertTrue(decoder.isAtBoundary)
        guard case .frame(let empty) = decoder.feed(10) else { return XCTFail("No empty frame") }
        XCTAssertTrue(empty.isEmpty)
    }

    func testExactLimitAndOversizePoisoning() {
        var decoder = SchedulerStreamDecoder()
        for _ in 0..<SchedulerPlan.inputLimit {
            guard case .pending = decoder.feed(65) else { return XCTFail("Premature refusal") }
        }
        guard case .frame(let data) = decoder.feed(10) else { return XCTFail("Exact limit refused") }
        XCTAssertEqual(data.count, SchedulerPlan.inputLimit)
        for _ in 0..<SchedulerPlan.inputLimit {
            guard case .pending = decoder.feed(65) else { return XCTFail("Premature refusal") }
        }
        guard case .oversized = decoder.feed(65) else { return XCTFail("Oversize accepted") }
        guard case .oversized = decoder.feed(10) else { return XCTFail("Poisoned suffix accepted") }
        XCTAssertFalse(decoder.isAtBoundary)
    }
}
