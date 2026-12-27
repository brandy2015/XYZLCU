#if os(macOS)
import XCTest
@testable import IdentityProof

final class QuickCodexEventsTests: XCTestCase {
    private let thread = #"{"type":"thread.started","thread_id":"synthetic-thread"}"#
    private let turn = #"{"type":"turn.started"}"#
    private let message = #"{"type":"item.completed","item":{"id":"item_0","type":"agent_message","text":"{\"outcome\":\"plan\",\"steps\":[]}","phase":"final_answer"}}"#
    private let completion = #"{"type":"turn.completed","usage":{"input_tokens":14,"cached_input_tokens":0,"cache_write_input_tokens":0,"output_tokens":8,"reasoning_output_tokens":0}}"#
    private var lines: [String] { [thread, turn, message, completion] }
    private let expected: [QuickCodexEvents.Event] = [.started, .planning, .finalMessage, .completed]

    private func stream(_ lines: [String], delimiter: String = "\n") -> Data {
        Data((lines.joined(separator: delimiter) + delimiter).utf8)
    }

    private func assertClosed(_ parser: inout QuickCodexEvents, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try parser.append(stream(lines)), file: file, line: line) {
            XCTAssertEqual($0 as? QuickCodexEvents.Failure, .closed, file: file, line: line)
        }
        XCTAssertThrowsError(try parser.finish(), file: file, line: line) {
            XCTAssertEqual($0 as? QuickCodexEvents.Failure, .closed, file: file, line: line)
        }
    }

    private func reject(_ data: Data, file: StaticString = #filePath, line: UInt = #line) {
        var parser = QuickCodexEvents()
        XCTAssertThrowsError(try parser.append(data), file: file, line: line)
        assertClosed(&parser, file: file, line: line)
    }

    func testOneTurnConsumesTextOnlyOnce() throws {
        var parser = QuickCodexEvents()
        XCTAssertEqual(try parser.append(Data()), [])
        XCTAssertEqual(try parser.append(stream(lines)), expected)
        XCTAssertEqual(try parser.finish(), Data(#"{"outcome":"plan","steps":[]}"#.utf8))
        assertClosed(&parser)
    }

    func testFragmentedCRLFMultibyteAndEscapedTextWithoutPhase() throws {
        let unphased = #"{"type":"item.completed","item":{"id":"item_0","type":"agent_message","text":"  保存 e\u0301 🌍\r\n\"A\"\t "}}"#
        let bytes = stream([thread, turn, unphased, completion], delimiter: "\r\n")
        var parser = QuickCodexEvents()
        var progress: [QuickCodexEvents.Event] = []
        for byte in bytes { progress += try parser.append(Data([byte])) }
        XCTAssertEqual(progress, expected)
        XCTAssertEqual(try parser.finish(), Data("  保存 e\u{0301} 🌍\r\n\"A\"\t ".utf8))
    }

    func testRejectsEveryPrematureEOFAndLocksParser() throws {
        let bytes = stream(lines, delimiter: "\r\n")
        for length in 0..<bytes.count {
            var parser = QuickCodexEvents()
            _ = try parser.append(bytes.prefix(length))
            XCTAssertThrowsError(try parser.finish()) {
                XCTAssertEqual($0 as? QuickCodexEvents.Failure, .incomplete)
            }
            assertClosed(&parser)
        }
    }

    func testRejectsReorderingDuplicatesAndTrailingFragments() throws {
        for index in lines.indices {
            var duplicate = lines
            duplicate.insert(lines[index], at: index)
            reject(stream(duplicate))
            var swapped = lines
            swapped.swapAt(index, (index + 1) % lines.count)
            reject(stream(swapped))
        }
        for tail in [" ", "\r", "\n", "{", message, #"{"type":"error"}"#] {
            var parser = QuickCodexEvents()
            XCTAssertEqual(try parser.append(stream(lines)), expected)
            XCTAssertThrowsError(try parser.append(Data(tail.utf8)))
            assertClosed(&parser)
        }
    }

    func testRejectsToolErrorAndCommentaryEvents() {
        for event in [
            #"{"type":"item.started","item":{"type":"command_execution"}}"#,
            #"{"type":"turn.failed","error":{"message":"sample"}}"#,
            #"{"type":"error","message":"sample"}"#,
            #"{"type":"item.completed","item":{"id":"item_0","type":"reasoning","text":"x"}}"#,
            message.replacingOccurrences(of: "agent_message", with: "mcp_tool_call"),
            message.replacingOccurrences(of: "final_answer", with: "commentary"),
            message.replacingOccurrences(of: #""final_answer""#, with: "null"),
            message.replacingOccurrences(of: #""id":"item_0""#, with: #""tool":"sample","id":"item_0""#)
        ] {
            reject(stream([thread, turn, event, completion]))
            reject(stream([thread, turn, message, event, completion]))
        }
    }

    func testRejectsInvalidJSONDuplicateKeysAndBrokenDelimiters() {
        for invalid in ["", "  ", "[]", "null", "{", thread + "{}", thread + "\r",
                        thread + "\r ", #"{"type":"thread.started","thread_id":"\uD800"}"#,
                        #"{"type":"error","\u0074ype":"thread.started","thread_id":"synthetic"}"#] {
            reject(stream([invalid] + Array(lines.dropFirst()), delimiter: "\r\n"))
        }
        let duplicateText = message.replacingOccurrences(of: #""text":"#, with: #""text":"x","te\u0078t":"#)
        reject(stream([thread, turn, duplicateText, completion]))
        reject(Data([0xFF, 0x0A]))
    }

    func testRejectsMalformedOrExtraMetadataAndBlankText() {
        reject(stream([#"{"type":"thread.started","thread_id":""}"#, turn, message, completion]))
        reject(stream([thread, #"{"type":"turn.started","error":null}"#, message, completion]))
        for bad in [#""#, #"  \r\n"#] {
            let blank = #"{"type":"item.completed","item":{"id":"item_0","type":"agent_message","text":"\#(bad)"}}"#
            reject(stream([thread, turn, blank, completion]))
        }
        for value in ["-1", "0.5", "null", "true", #""14""#, #"14,"error":0"#] {
            reject(stream([thread, turn, message, completion.replacingOccurrences(of: "14", with: value)]))
        }
    }

    func testDecodedMessageByteLimitIsInclusive() throws {
        let text = String(repeating: "界", count: 16 * 1024)
        let large = #"{"type":"item.completed","item":{"id":"item_0","type":"agent_message","text":"\#(text)"}}"#
        var parser = QuickCodexEvents()
        XCTAssertEqual(try parser.append(stream([thread, turn, large, completion])), expected)
        XCTAssertEqual(try parser.finish(), Data(text.utf8))
        let excess = large.replacingOccurrences(of: text, with: text + "a")
        reject(stream([thread, turn, excess, completion]))
    }

    func testLineLimitExcludesCRLFAndStopsAnOversizedFragment() throws {
        let padded = thread + String(repeating: " ", count: 96 * 1024 - thread.utf8.count)
        var parser = QuickCodexEvents()
        XCTAssertEqual(try parser.append(Data((padded + "\r").utf8)), [])
        XCTAssertEqual(try parser.append(Data("\n".utf8)), [.started])
        var invalid = QuickCodexEvents()
        XCTAssertEqual(try invalid.append(Data(padded.utf8)), [])
        XCTAssertThrowsError(try invalid.append(Data([0x20]))) {
            XCTAssertEqual($0 as? QuickCodexEvents.Failure, .tooLarge)
        }
        assertClosed(&invalid)
    }

    func testCumulativeByteLimitIncludesDelimiters() throws {
        let padded = lines.map { $0 + String(repeating: " ", count: 64 * 1024 - 1 - $0.utf8.count) }
        let bytes = stream(padded)
        XCTAssertEqual(bytes.count, 256 * 1024)
        var parser = QuickCodexEvents()
        XCTAssertEqual(try parser.append(bytes), expected)
        _ = try parser.finish()
        var invalid = QuickCodexEvents()
        _ = try invalid.append(bytes.dropLast())
        XCTAssertThrowsError(try invalid.append(Data([0x0D, 0x0A]))) {
            XCTAssertEqual($0 as? QuickCodexEvents.Failure, .tooLarge)
        }
        assertClosed(&invalid)
    }
}
#endif
