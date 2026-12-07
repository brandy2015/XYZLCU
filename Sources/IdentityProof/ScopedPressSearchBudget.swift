import Foundation

/// Conservative admission limits for a focused press search. The ordered
/// prefix may satisfy an explicit nth request, but is not a uniqueness proof.
public enum ScopedPressSearchBudget {
    public static let maximumNodes = 12_000
    public static let maximumChildren = 2_048
    public static let maximumLabelNodes = 100
    public static let maximumLabelDepth = 3
    public static let maximumTotalLabelNodes = 24_000

    public static func validNodeLimit(_ limit: Int) -> Bool {
        (1...maximumNodes).contains(limit)
    }

    public static func permitsChildren(_ count: Int, remaining: Int, width: Int = maximumChildren) -> Bool {
        count >= 0 && count <= width && count <= remaining
    }
}
