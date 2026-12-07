import Foundation

/// Shared limits for path discovery and worker-side path decoding.
public enum AsyncAXPathBudget {
    public static let maximumNodes = 20_000
    public static let maximumChildren = 1_024
    public static let maximumDepth = 64
    public static let maximumEncodedBytes = maximumDepth * 5

    public static func permitsChildCount(_ count: Int, remaining: Int) -> Bool {
        count >= 0 && count <= maximumChildren && count <= remaining
    }

    /// Empty path retains legacy app-root semantics; all other components
    /// must be canonical nonnegative decimal indices within the same limit.
    public static func decode(_ value: String) -> [Int]? {
        guard value.utf8.count <= maximumEncodedBytes else { return nil }
        if value.isEmpty { return [] }
        let components = value.split(separator: ",", omittingEmptySubsequences: false)
        guard components.count <= maximumDepth else { return nil }
        var result: [Int] = []
        for component in components {
            guard !component.isEmpty, component.utf8.allSatisfy({ (48...57).contains($0) }),
                  let index = Int(component), index >= 0, index < maximumChildren,
                  String(index) == component else { return nil }
            result.append(index)
        }
        return result
    }
}
