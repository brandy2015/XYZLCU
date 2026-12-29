import XCTest
@testable import IdentityProof

final class UserTakeoverPolicyTests: XCTestCase {
    func testPlainMoveReceiptUsesDispatchedPointAndPreservesBackgroundOutput() {
        let receipt = #"{"route":"events-hid","lastPostedPointer":{"x":-1,"y":250},"pointerAfter":{"x":900,"y":20}}"#
        let move = UserTakeoverPolicy.pointerReceipt(verb: "move", reply: receipt)
        XCTAssertEqual(move?.position, .init(x: -1, y: 250))
        XCTAssertEqual(move?.plainMove, true)
        let bg = receipt.replacingOccurrences(of: "events-hid", with: "events-hid-foreground")
        XCTAssertEqual(UserTakeoverPolicy.pointerReceipt(verb: "move", reply: bg)?.plainMove, false)
        XCTAssertEqual(UserTakeoverPolicy.pointerReceipt(verb: "drag", reply: receipt)?.plainMove, false)
        XCTAssertNil(UserTakeoverPolicy.postedPointer(verb: "move", reply: "ok\n"))
        XCTAssertNil(UserTakeoverPolicy.postedPointer(verb: "move", reply: receipt.replacingOccurrences(of: "events-hid", with: "click")))
    }
    func testPostedPositionIsDistinctFromTheLatestCursorSample() {
        let receipt = #"{"route":"events-hid","lastPostedPointer":{"x":-27,"y":350.5},"pointerAfter":{"x":250,"y":350}}"#
        XCTAssertEqual(UserTakeoverPolicy.postedPointer(verb: "drag", reply: receipt),
                       UserTakeoverPolicy.Sample(x: -27, y: 350.5))
        XCTAssertNil(UserTakeoverPolicy.postedPointer(verb: "value", reply: receipt))
        XCTAssertNil(UserTakeoverPolicy.postedPointer(verb: "observe", reply: receipt))
        for route in ["pid-stroke", "pid-click", "ax-press", "ax-scrollbar", ""] {
            let reply = receipt.replacingOccurrences(of: "events-hid", with: route)
            XCTAssertNil(UserTakeoverPolicy.postedPointer(verb: "click", reply: reply))
        }
    }

    func testPostedPositionRejectsMalformedOrOversizedReplies() {
        let receipt = #"{"route":"events-hid","lastPostedPointer":{"x":0,"y":1}}"#
        for reply in ["", "{}", receipt + receipt, receipt + String(repeating: " ", count: 65_537),
                      receipt.replacingOccurrences(of: "0", with: "true"),
                      receipt.replacingOccurrences(of: "0", with: "2.5e25"),
                      receipt.replacingOccurrences(of: "lastPostedPointer", with: "pointerAfter")] {
            XCTAssertNil(UserTakeoverPolicy.postedPointer(verb: "stroke", reply: reply))
        }
    }

    func testThirtyPixelThresholdIsExclusive() {
        XCTAssertFalse(UserTakeoverPolicy.mouseMovedBeyond(fromX: 0, fromY: 0, toX: 30, toY: 0))
        XCTAssertTrue(UserTakeoverPolicy.mouseMovedBeyond(fromX: 0, fromY: 0, toX: 30.1, toY: 0))
        XCTAssertTrue(UserTakeoverPolicy.mouseMovedBeyond(fromX: 10, fromY: 10, toX: 10, toY: 41))
    }

    func testBackgroundAllowsUserMouseMovement() {
        let start = UserTakeoverPolicy.Sample(x: 100, y: 100)
        let moved = UserTakeoverPolicy.Sample(x: 140, y: 100)
        XCTAssertEqual(
            UserTakeoverPolicy.evaluate(enabled: true, background: true, agentMovedPointer: false,
                                        start: start, current: moved, lastAgent: nil),
            .allow)
        XCTAssertEqual(
            UserTakeoverPolicy.evaluate(enabled: true, background: false, agentMovedPointer: false,
                                        start: start, current: moved, lastAgent: nil),
            .allow)
    }

    func testForegroundComparesAgainstLastAgentPointer() {
        let start = UserTakeoverPolicy.Sample(x: 0, y: 0)
        let agent = UserTakeoverPolicy.Sample(x: 200, y: 50)
        let nearAgent = UserTakeoverPolicy.Sample(x: 210, y: 50)
        let far = UserTakeoverPolicy.Sample(x: 260, y: 50)
        XCTAssertEqual(
            UserTakeoverPolicy.evaluate(enabled: true, background: false, agentMovedPointer: true,
                                        start: start, current: nearAgent, lastAgent: agent),
            .allow)
        XCTAssertEqual(
            UserTakeoverPolicy.evaluate(enabled: true, background: false, agentMovedPointer: true,
                                        start: start, current: far, lastAgent: agent),
            .mouseOverride)
    }

    func testDoubleEscapeWinsAndDisableSkipsMouse() {
        let start = UserTakeoverPolicy.Sample(x: 0, y: 0)
        let moved = UserTakeoverPolicy.Sample(x: 80, y: 0)
        XCTAssertEqual(
            UserTakeoverPolicy.evaluate(enabled: true, background: true, agentMovedPointer: false,
                                        start: start, current: moved, lastAgent: nil, doubleEscape: true),
            .doubleEscape)
        XCTAssertEqual(
            UserTakeoverPolicy.evaluate(enabled: false, background: true, agentMovedPointer: false,
                                        start: start, current: moved, lastAgent: nil),
            .disabled)
        XCTAssertEqual(UserTakeoverPolicy.mouseThreshold("12"), 12)
        XCTAssertEqual(UserTakeoverPolicy.mouseThreshold("2"), UserTakeoverPolicy.minMouseThresholdPx)
        XCTAssertFalse(UserTakeoverPolicy.isEnabled("off"))
    }
}
