#if os(macOS)
import AppKit

/// One synchronous menu-paste attempt. The caller scopes the operation and
/// supplies a board. No clipboard payload leaves this instance. AppKit offers
/// a change count, not an atomic compare-and-swap with other applications.
public final class PasteboardTransaction {
    public enum Failure: String, Error {
        case unavailable = "CLIPBOARD_SNAPSHOT_UNAVAILABLE"
        case tooLarge = "CLIPBOARD_SNAPSHOT_TOO_LARGE"
        case changed = "CLIPBOARD_CHANGED"
        case writeFailed = "CLIPBOARD_WRITE_FAILED"
        case restoreFailed = "CLIPBOARD_RESTORE_FAILED"
    }

    private let board: NSPasteboard
    private let initial: Int
    private let items: [NSPasteboardItem]
    private var owner: Int?
    private var attempted = false

    public init(_ board: NSPasteboard, checkpoint: () throws -> Void = {}) throws {
        self.board = board
        initial = board.changeCount
        try checkpoint()
        guard let original = board.pasteboardItems else { throw Failure.unavailable }
        guard original.count <= 256 else { throw Failure.tooLarge }
        var typesLeft = 2_048
        var bytesLeft = 64 * 1_024 * 1_024
        var copies: [NSPasteboardItem] = []
        for item in original {
            let types = item.types
            guard !types.isEmpty else { throw Failure.unavailable }
            guard types.count <= typesLeft else { throw Failure.tooLarge }
            typesLeft -= types.count
            let copy = NSPasteboardItem()
            for type in types {
                try checkpoint()
                guard board.changeCount == initial else { throw Failure.changed }
                guard let data = item.data(forType: type) else { throw Failure.unavailable }
                guard data.count <= bytesLeft else { throw Failure.tooLarge }
                bytesLeft -= data.count
                guard copy.setData(data, forType: type) else { throw Failure.unavailable }
            }
            copies.append(copy)
        }
        try checkpoint()
        guard board.changeCount == initial else { throw Failure.changed }
        items = copies
    }

    public func stage(_ text: String) throws {
        guard !attempted, board.changeCount == initial else { throw Failure.changed }
        attempted = true
        let token = board.clearContents()
        owner = token
        try checkOwnership()
        guard board.setString(text, forType: .string) else {
            try restore()
            throw Failure.writeFailed
        }
        try checkOwnership()
    }

    public func checkOwnership() throws {
        guard let owner, board.changeCount == owner else { throw Failure.changed }
    }

    /// Refuse a second restore even when the first one failed. In particular,
    /// never clear the board on an early error before we have written to it.
    public func restore() throws {
        try checkOwnership()
        owner = nil
        let token = board.clearContents()
        guard board.changeCount == token else { throw Failure.changed }
        if !items.isEmpty, !board.writeObjects(items) { throw Failure.restoreFailed }
        guard board.changeCount == token else { throw Failure.changed }
    }
}
#endif
