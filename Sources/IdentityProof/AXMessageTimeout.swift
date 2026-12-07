import Foundation

/// Per-message timeout, not cancellation, provider quiescence or a whole
/// command deadline. Bound opt-in values and leave legacy defaults intact.
public enum AXMessageTimeout {
    public static let allowedMilliseconds = 250...10000

    public static func valid(_ value: Int) -> Bool {
        allowedMilliseconds.contains(value)
    }

    public static func seconds(_ value: Int) -> Float? {
        guard valid(value) else { return nil }
        return Float(value) / 1000
    }
}
