import Foundation

/// A quiet interval only describes the sampled AX text. It is not a network idle signal.
public struct WebReadPolicy {
    public let marker: String
    public let timeout: Int
    public let stable: Int
    public let minimum: Int
    private var last: [String]?
    private var since = 0
    private var count = 0
    private var lastTime = -1

    public init?(marker: String, timeout: Int = 5000, stable: Int = 400, minimum: Int = 1) {
        guard !marker.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !marker.utf8.contains(0), marker.utf8.count <= 512, !marker.hasPrefix("-"),
              (250...12000).contains(timeout), (100...3000).contains(stable), stable < timeout,
              (1...1000).contains(minimum) else { return nil }
        self.marker = marker
        self.timeout = timeout
        self.stable = stable
        self.minimum = minimum
    }

    public func matches(_ lines: [String]) -> Bool {
        lines.contains { $0.contains(marker) }
    }

    public mutating func sample(_ lines: [String]?, elapsed: Int) -> Bool {
        defer { lastTime = elapsed }
        guard let lines, elapsed >= 0, elapsed > lastTime, elapsed < timeout,
              lines.count >= minimum, matches(lines) else {
            last = nil
            count = 0
            return false
        }
        guard let previous = last, previous.count == lines.count,
              zip(previous, lines).allSatisfy({ $0.utf8.elementsEqual($1.utf8) }) else {
            last = lines
            since = elapsed
            count = 1
            return false
        }
        count += 1
        return count >= 3 && elapsed - since >= stable
    }
}
