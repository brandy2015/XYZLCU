import XCTest
@testable import IdentityProof

final class MCPLineFramerTests: XCTestCase {
    func testMultipleLinesAndFragmentation() {
        var framer = MCPLineFramer(limit: 16)
        var events: [MCPLineFramer.Event] = []
        framer.consume(Data("abc".utf8)) { events.append($0) }
        XCTAssertEqual(framer.bufferedBytes, 3)
        framer.consume(Data("def\nx\r\n\n".utf8)) { events.append($0) }
        XCTAssertEqual(events, [.line(Data("abcdef".utf8)), .line(Data("x\r".utf8)), .line(Data())])
        XCTAssertEqual(framer.bufferedBytes, 0)
    }

    func testExactLimitAndNextLine() {
        var framer = MCPLineFramer(limit: 4)
        var events: [MCPLineFramer.Event] = []
        framer.consume(Data("1234\nx\n".utf8)) { events.append($0) }
        XCTAssertEqual(events, [.line(Data("1234".utf8)), .line(Data("x".utf8))])
    }

    func testDiscardOversizedAcrossChunks() {
        var framer = MCPLineFramer(limit: 4)
        var events: [MCPLineFramer.Event] = []
        framer.consume(Data("1234".utf8)) { events.append($0) }
        framer.consume(Data("5".utf8)) { events.append($0) }
        for _ in 0..<100 {
            framer.consume(Data("abcd".utf8)) { events.append($0) }
            XCTAssertEqual(framer.bufferedBytes, 0)
        }
        XCTAssertTrue(events.isEmpty)
        framer.consume(Data("\nok\n".utf8)) { events.append($0) }
        XCTAssertEqual(events, [.oversized, .line(Data("ok".utf8))])
    }

    func testUTF8ByteBudgetNotCharacterCount() {
        var framer = MCPLineFramer(limit: 3)
        var events: [MCPLineFramer.Event] = []
        let bytes = Array("汉\n汉字\n".utf8)
        for byte in bytes {
            framer.consume(Data([byte])) { events.append($0) }
        }
        XCTAssertEqual(events, [.line(Data("汉".utf8)), .oversized])
    }

    func testEOFRejectsPartialAndOversized() {
        var framer = MCPLineFramer(limit: 4)
        var events: [MCPLineFramer.Event] = []
        framer.consume(Data("abc".utf8)) { events.append($0) }
        framer.finish { events.append($0) }
        framer.consume(Data("abcde".utf8)) { events.append($0) }
        framer.finish { events.append($0) }
        framer.finish { events.append($0) }
        XCTAssertEqual(events, [.unterminated, .oversized])
        XCTAssertEqual(framer.bufferedBytes, 0)
    }
}
