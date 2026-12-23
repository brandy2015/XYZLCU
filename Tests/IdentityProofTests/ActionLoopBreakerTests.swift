import XCTest
@testable import IdentityProof

final class ActionLoopBreakerTests: XCTestCase {
    func testThirdIdenticalClickTrips() {
        var breaker = ActionLoopBreaker()
        let click = ActionLoopBreaker.Action(kind: "click", x: 40, y: 80)
        XCTAssertEqual(breaker.admit(click), .allow)
        XCTAssertEqual(breaker.admit(ActionLoopBreaker.Action(kind: "click", x: 42, y: 81)), .allow)
        XCTAssertEqual(breaker.admit(ActionLoopBreaker.Action(kind: "click", x: 41, y: 79)), .identicalClick)
    }

    func testDistantClicksDoNotTrip() {
        var breaker = ActionLoopBreaker()
        XCTAssertEqual(breaker.admit(.init(kind: "click", x: 10, y: 10)), .allow)
        XCTAssertEqual(breaker.admit(.init(kind: "click", x: 80, y: 10)), .allow)
        XCTAssertEqual(breaker.admit(.init(kind: "click", x: 10, y: 10)), .allow)
    }

    func testDuplicateTypingTrips() {
        var breaker = ActionLoopBreaker()
        XCTAssertEqual(breaker.admit(.init(kind: "type", text: "hello  world")), .allow)
        XCTAssertEqual(breaker.admit(.init(kind: "type", text: "hello world")), .duplicateType)
        XCTAssertEqual(breaker.admit(.init(kind: "type", text: "other")), .allow)
    }

    func testAlternatingClicksTrip() {
        var breaker = ActionLoopBreaker()
        XCTAssertEqual(breaker.admit(.init(kind: "click", x: 10, y: 10)), .allow)
        XCTAssertEqual(breaker.admit(.init(kind: "click", x: 90, y: 90)), .allow)
        XCTAssertEqual(breaker.admit(.init(kind: "click", x: 11, y: 12)), .allow)
        XCTAssertEqual(breaker.admit(.init(kind: "click", x: 91, y: 88)), .alternatingClick)
    }

    func testReceiptNeverClaimsReplay() {
        let receipt = ActionLoopBreaker.receipt(verdict: .duplicateType)
        XCTAssertEqual(receipt["replay"] as? Bool, false)
        XCTAssertEqual(receipt["stopped"] as? Bool, true)
    }
}
