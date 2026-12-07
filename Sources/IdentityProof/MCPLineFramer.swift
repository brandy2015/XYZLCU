import Foundation

/// Bounded newline framing for MCP stdio. The budget counts UTF-8 bytes
/// excluding LF, including any CR. Oversized lines are never dispatched.
public struct MCPLineFramer {
    public static let maximumLineBytes = 1024 * 1024

    public enum Event: Equatable {
        case line(Data)
        case oversized
        case unterminated
    }

    private let limit: Int
    private var pending = Data()
    private var discarding = false

    public init(limit: Int = Self.maximumLineBytes) {
        precondition(limit > 0 && limit <= Self.maximumLineBytes)
        self.limit = limit
    }

    public var bufferedBytes: Int { pending.count }

    public mutating func consume(_ bytes: Data, emit: (Event) -> Void) {
        var start = bytes.startIndex
        while start < bytes.endIndex {
            let newline = bytes[start...].firstIndex(of: 0x0A)
            let end = newline ?? bytes.endIndex
            if !discarding {
                let count = bytes.distance(from: start, to: end)
                if count > limit - pending.count {
                    pending = Data()
                    discarding = true
                } else {
                    pending.append(contentsOf: bytes[start..<end])
                }
            }
            guard let newline else { break }
            let event: Event = discarding ? .oversized : .line(pending)
            pending = Data()
            discarding = false
            emit(event)
            start = bytes.index(after: newline)
        }
    }

    /// MCP stdio requires LF framing. EOF cannot authorize an incomplete
    /// message, even if the buffered prefix happens to be valid JSON.
    public mutating func finish(emit: (Event) -> Void) {
        let event: Event? = discarding ? .oversized : (pending.isEmpty ? nil : .unterminated)
        pending = Data()
        discarding = false
        if let event { emit(event) }
    }
}
