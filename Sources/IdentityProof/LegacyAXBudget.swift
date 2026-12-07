import Foundation

public enum LegacyAXBudget {
    public static let findNodes = 20_000
    public static let children = 2_048
    public static let menuNodes = 6_000
    public static let menuPathBytes = 8_192
    public static let dumpNodes = 3_000
    public static let dumpDepth = 64

    public static func validFindLimit(_ limit: Int) -> Bool {
        (1...findNodes).contains(limit)
    }

    public static func positiveInt(_ raw: String, maximum: Int) -> Int? {
        guard let value = Int(raw), (1...maximum).contains(value) else { return nil }
        return value
    }

    public static func validMenuPath(_ path: [[String]]) -> Bool {
        guard (1...32).contains(path.count) else { return false }
        var bytes = 0
        for level in path {
            guard (1...32).contains(level.count) else { return false }
            for part in level {
                guard !part.isEmpty, part.utf8.count <= menuPathBytes - bytes else { return false }
                bytes += part.utf8.count
            }
        }
        return true
    }
}
