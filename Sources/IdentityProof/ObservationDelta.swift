import Foundation

/// Patches two arrays in the last complete focused projection. Old offsets
/// stay valid when the recipient applies the hunks from last to first.
public enum ObservationDelta {
    public static let maximumRows = 300
    public static let maximumHunks = 12
    public static let maximumBytes = 16 * 1024

    public static func validSnapshotToken(_ token: String) -> Bool {
        token.utf8.count == 64 && token.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }

    public struct Hunk: Equatable, Sendable {
        public let removed: Range<Int>
        public let inserted: Range<Int>

        public func object<Item>(in rows: [Item]) -> [String: Any]? {
            guard inserted.lowerBound >= 0, inserted.upperBound <= rows.endIndex else { return nil }
            return ["at": removed.lowerBound, "remove": removed.count, "insert": Array(rows[inserted])]
        }
    }

    /// Both arrays are sequences of bounded digests at runtime. Match repeated
    /// rows by their positions in the edit script, never by a unique-title guess.
    public static func hunks<Element: Hashable>(from old: [Element], to current: [Element]) -> [Hunk]? {
        guard old.count <= maximumRows, current.count <= maximumRows else { return nil }
        guard old != current else { return [] }
        var removals = Set<Int>(), insertions = Set<Int>()
        for change in current.difference(from: old) {
            switch change {
            case .remove(let index, _, _): removals.insert(index)
            case .insert(let index, _, _): insertions.insert(index)
            }
        }
        var result: [Hunk] = []
        var i = 0, j = 0
        while i < old.count || j < current.count {
            let start = i, replacement = j
            while removals.contains(i) { i += 1 }
            while insertions.contains(j) { j += 1 }
            if start != i || replacement != j {
                guard result.count < maximumHunks else { return nil }
                result.append(Hunk(removed: start..<i, inserted: replacement..<j))
            }
            if i == old.count && j == current.count { break }
            guard i < old.count, j < current.count, old[i] == current[j] else { return nil }
            i += 1
            j += 1
        }
        return result
    }

    public static func fits(lineHunks: Int, elementHunks: Int, bytes: Int, fullBytes: Int) -> Bool {
        (0...maximumHunks).contains(lineHunks) && (0...maximumHunks - lineHunks).contains(elementHunks)
            && (0...maximumBytes).contains(bytes) && bytes < fullBytes
    }
}
