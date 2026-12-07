import XCTest
@testable import IdentityProof

final class ScreenshotBaselineBudgetTests: XCTestCase {
    typealias Entry = ScreenshotBaselineBudget.Entry
    let mib = 1024 * 1024

    func testByteCountAndOverflow() {
        XCTAssertEqual(ScreenshotBaselineBudget.byteCount(bytesPerRow: 3840 * 4, height: 2160), 33_177_600)
        XCTAssertNil(ScreenshotBaselineBudget.byteCount(bytesPerRow: Int.max, height: 2))
        XCTAssertNil(ScreenshotBaselineBudget.byteCount(bytesPerRow: 0, height: 2))
        XCTAssertNil(ScreenshotBaselineBudget.byteCount(bytesPerRow: 4, height: -1))
    }

    func testFour4KFramesKeepThreeNewest() {
        let entries = (0..<4).map { Entry(key: String($0), bytes: 33_177_600, lastUsed: UInt64($0)) }
        XCTAssertEqual(ScreenshotBaselineBudget.retainedKeys(entries), ["1", "2", "3"])
    }

    func testCountLimitAndStableTieBreak() {
        let entries = ["e", "d", "c", "b", "a"].map { Entry(key: $0, bytes: mib, lastUsed: 1) }
        XCTAssertEqual(ScreenshotBaselineBudget.retainedKeys(entries), ["a", "b", "c", "d"])
    }

    func testOversizedAndInvalidEntriesDoNotEvictOtherFrames() {
        let entries = [
            Entry(key: "huge", bytes: Int.max, lastUsed: 5),
            Entry(key: "invalid", bytes: -1, lastUsed: 4),
            Entry(key: "zero", bytes: 0, lastUsed: 3),
            Entry(key: "valid", bytes: 32 * mib, lastUsed: 1)
        ]
        XCTAssertEqual(ScreenshotBaselineBudget.retainedKeys(entries), ["valid"])
    }

    func testExactBudgetAndReplacement() {
        let initial = [Entry(key: "a", bytes: 64 * mib, lastUsed: 1),
                       Entry(key: "b", bytes: 32 * mib, lastUsed: 2)]
        XCTAssertEqual(ScreenshotBaselineBudget.retainedKeys(initial), ["a", "b"])
        let replaced = [initial[0], Entry(key: "b", bytes: 48 * mib, lastUsed: 3)]
        XCTAssertEqual(ScreenshotBaselineBudget.retainedKeys(replaced), ["b"])
    }
}
