#if os(macOS)
import Foundation

/// One tool-free Codex turn. Progress events never release the proposed plan.
/// The caller must also check process exit and validate the returned text's schema.
public struct QuickCodexEvents: Sendable {
    public enum Event: Sendable, Equatable {
        case started, planning, finalMessage, completed
    }

    public enum Failure: Error, Equatable {
        case invalidEvent, invalidFraming, tooLarge, incomplete, closed
    }

    private enum State: Sendable {
        case awaitingThread, awaitingTurn, awaitingMessage
        case awaitingCompletion(Data), completed(Data), closed
    }

    private static let maxLineBytes = 96 * 1024
    private static let maxStreamBytes = 256 * 1024
    private static let maxMessageBytes = 48 * 1024
    private var state = State.awaitingThread
    private var received = 0
    private var line = Data()
    private var awaitingLF = false

    public init() {}

    /// Count delimiters against the stream limit, but not the JSON line limit.
    public mutating func append(_ data: Data) throws -> [Event] {
        if case .closed = state { throw Failure.closed }
        do {
            guard data.count <= Self.maxStreamBytes - received else { throw Failure.tooLarge }
            received += data.count
            var events: [Event] = []
            for byte in data {
                if case .completed = state { throw Failure.invalidEvent }
                if awaitingLF && byte != 0x0A { throw Failure.invalidFraming }
                switch byte {
                case 0x0D:
                    awaitingLF = true
                case 0x0A:
                    guard !line.isEmpty else { throw Failure.invalidFraming }
                    events.append(try consumeLine())
                    line.removeAll(keepingCapacity: true)
                    awaitingLF = false
                default:
                    guard line.count < Self.maxLineBytes else { throw Failure.tooLarge }
                    line.append(byte)
                }
            }
            return events
        } catch {
            close()
            throw error
        }
    }

    /// Call only at EOF. Early EOF, extra output and repeated consumption fail closed.
    public mutating func finish() throws -> Data {
        if case .closed = state { throw Failure.closed }
        defer { close() }
        guard case .completed(let text) = state, line.isEmpty, !awaitingLF else {
            throw Failure.incomplete
        }
        return text
    }

    private mutating func close() {
        state = .closed
        line = Data()
        awaitingLF = false
    }

    private mutating func consumeLine() throws -> Event {
        let value = try JSONValue.parse(line, maximumBytes: Self.maxLineBytes, maximumDepth: 2)
        guard let fields = value.object else { throw Failure.invalidEvent }
        switch state {
        case .awaitingThread:
            guard fields.count == 2, fields["type"] == .string("thread.started"),
                  Self.validID(fields["thread_id"]) else { throw Failure.invalidEvent }
            state = .awaitingTurn
            return .started
        case .awaitingTurn:
            guard fields.count == 1, fields["type"] == .string("turn.started") else {
                throw Failure.invalidEvent
            }
            state = .awaitingMessage
            return .planning
        case .awaitingMessage:
            guard fields.count == 2, fields["type"] == .string("item.completed"),
                  let item = fields["item"]?.object, item["type"] == .string("agent_message"),
                  Self.validID(item["id"]), let text = item["text"]?.string,
                  item.count == (item["phase"] == nil ? 3 : 4),
                  item["phase"] == nil || item["phase"] == .string("final_answer") else {
                throw Failure.invalidEvent
            }
            guard text.utf8.count <= Self.maxMessageBytes else { throw Failure.tooLarge }
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw Failure.invalidEvent
            }
            state = .awaitingCompletion(Data(text.utf8))
            return .finalMessage
        case .awaitingCompletion(let text):
            guard fields.count == 2, fields["type"] == .string("turn.completed"),
                  let usage = fields["usage"]?.object, Self.validUsage(usage) else {
                throw Failure.invalidEvent
            }
            state = .completed(text)
            return .completed
        case .completed, .closed:
            throw Failure.invalidEvent
        }
    }

    private static func validID(_ value: JSONValue?) -> Bool {
        guard let id = value?.string else { return false }
        return !id.isEmpty && id.utf8.allSatisfy { (0x21...0x7E).contains($0) }
    }

    private static func validUsage(_ fields: [String: JSONValue]) -> Bool {
        let keys = ["input_tokens", "cached_input_tokens", "cache_write_input_tokens",
                    "output_tokens", "reasoning_output_tokens"]
        return fields.count == keys.count && keys.allSatisfy { key in
            guard let count = fields[key]?.number else { return false }
            return count >= 0 && count.rounded() == count
        }
    }
}
#endif
