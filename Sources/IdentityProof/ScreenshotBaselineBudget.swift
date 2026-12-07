import Foundation

/// Retained decoded pixel buffers only. Does not include capture surfaces,
/// encoder temporaries, CoreGraphics overhead or a whole-process RSS limit.
public enum ScreenshotBaselineBudget {
    public static let maximumCount = 4
    public static let maximumBytes = 96 * 1024 * 1024

    public struct Entry: Equatable {
        public let key: String
        public let bytes: Int
        public let lastUsed: UInt64

        public init(key: String, bytes: Int, lastUsed: UInt64) {
            self.key = key
            self.bytes = bytes
            self.lastUsed = lastUsed
        }
    }

    public static func byteCount(bytesPerRow: Int, height: Int) -> Int? {
        guard bytesPerRow > 0, height > 0 else { return nil }
        let (bytes, overflow) = bytesPerRow.multipliedReportingOverflow(by: height)
        return overflow ? nil : bytes
    }

    /// Entries describe distinct current keys, including a newly committed
    /// replacement. Prefer recent successful frames. Oversized entries do
    /// not consume budget or evict eligible unrelated frames.
    public static func retainedKeys(_ entries: [Entry]) -> Set<String> {
        var remaining = maximumBytes
        var keys = Set<String>()
        for entry in entries.sorted(by: {
            $0.lastUsed == $1.lastUsed ? $0.key < $1.key : $0.lastUsed > $1.lastUsed
        }) {
            guard keys.count < maximumCount else { break }
            guard entry.bytes > 0, entry.bytes <= remaining,
                  keys.insert(entry.key).inserted else { continue }
            remaining -= entry.bytes
        }
        return keys
    }
}
