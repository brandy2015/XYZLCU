import XCTest
@testable import IdentityProof

final class GuardedTextComparisonTests: XCTestCase {
    private let token = "#1@00000000-0000-4000-8000-000000000001"

    func testOnlyTheExplicitGuardedLiteralFormIsAccepted() {
        for text in ["", " ", "--lane", "--ref", "--", "a\nb", "中文 e\u{301} 🎬"] {
            for request in [["--ref", token, "--equals", "--", text],
                            ["--equals", "--ref", token, "--", text]] {
                XCTAssertEqual(GuardedTextRequest(arguments: request)?.expected, text)
            }
        }
        for request in [[], ["--ref", "#1", "--equals", "--", "a"],
                        ["--ref", token, "--equals", "--"], ["--ref", token, "--equals", "x", "y"],
                        ["--ref", token, "--equals", "--", "a", "b"], ["--ref", token, "--equals", "--", "a\0b"]] {
            XCTAssertNil(GuardedTextRequest(arguments: request))
        }
    }

    func testAllThreeReadsMustMatchExactlyAndTheOutcomeMustNotContainValues() throws {
        let text = "私密标记 e\u{301} 🫧"
        var calls: [Int] = []
        let result = try GuardedTextComparison.compare(expected: text) { index in
            calls.append(index)
            return text
        }
        XCTAssertEqual(calls, [0, 1, 2])
        XCTAssertEqual(result, .matched)
        XCTAssertEqual(result.object["verified"] as? Bool, true)
        XCTAssertEqual(result.object["dispatched"] as? Bool, false)
        let data = try JSONSerialization.data(withJSONObject: result.object)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("私密标记"))
        XCTAssertEqual(try GuardedTextComparison.compare(expected: "") { _ in "" }, .matched)
        XCTAssertEqual(try GuardedTextComparison.compare(expected: "é") { _ in "e\u{301}" }, .different)
        XCTAssertEqual(try GuardedTextComparison.compare(expected: "a\nb") { _ in "a\r\nb" }, .different)
    }

    func testRollbackAndChangingNonmatchesRemainUnstable() throws {
        for samples in [["a", "b", "a"], ["a", "a", "b"], ["b", "a", "a"], ["c", "b", "b"]] {
            let result = try GuardedTextComparison.compare(expected: "a") { samples[$0] }
            XCTAssertEqual(result, .unstable)
            XCTAssertEqual(result.object["stable"] as? Bool, false)
            XCTAssertEqual(result.object["matches"] as? Bool, false)
        }
    }

    func testOversizeAndMissingReadsAreNotNegativeMatches() throws {
        let limit = String(repeating: "👋", count: GuardedTextComparison.maximumUnits / 2)
        let over = limit + "a"
        XCTAssertNotNil(GuardedTextRequest(ref: token, expected: limit))
        XCTAssertNil(GuardedTextRequest(ref: token, expected: over))
        var calls = 0
        XCTAssertThrowsError(try GuardedTextComparison.compare(expected: over) { _ in calls += 1; return "" })
        XCTAssertEqual(calls, 0)
        for sample in [nil, "x\0y", over] as [String?] {
            XCTAssertThrowsError(try GuardedTextComparison.compare(expected: "a") { $0 == 1 ? sample : "a" }) {
                XCTAssertEqual($0 as? GuardedTextComparison.Failure, .valueUnavailable)
            }
        }
    }

    func testReaderFailureStopsWithoutRetry() {
        enum TestError: Error { case expired }
        var calls = 0
        XCTAssertThrowsError(try GuardedTextComparison.compare(expected: "a") { index in
            calls += 1
            if index == 1 { throw TestError.expired }
            return "a"
        }) { XCTAssertTrue($0 is TestError) }
        XCTAssertEqual(calls, 2)
    }
}
