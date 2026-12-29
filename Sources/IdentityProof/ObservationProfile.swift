import Foundation

/// Output choices are part of the comparison scope. They must be reused
/// verbatim when a later read is attached to an action.
public struct ObservationProfile: Equatable, Sendable {
    public let controlsOnly: Bool
    public let hints: Bool

    public init(controlsOnly: Bool = false, hints: Bool = false) {
        self.controlsOnly = controlsOnly
        self.hints = hints
    }

    public var custom: Bool { controlsOnly || hints }
    public var scopeFields: [String] {
        custom ? [controlsOnly ? "controls" : "text", hints ? "hints" : "plain"] : []
    }
}

/// A visible aid for comparing ambiguous labels in a complete projection.
/// Never use an ordinal or screen region to resolve an AX target.
public struct ObservationHint: Equatable, Sendable {
    public let reason: String
    public let ordinal: Int
    public let matches: Int
    public let region: String?

    public var object: [String: Any] {
        var result: [String: Any] = ["reason": reason, "ordinal": ordinal, "matches": matches]
        if let region { result["region"] = region }
        return result
    }

    private struct Label: Hashable {
        let title: String
        let role: String

        init(_ element: CompactElementSnapshot) {
            title = element.title.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            role = title.isEmpty ? element.role : ""
        }
    }

    private static func region(of frame: CompactFrame?, in window: CGRect) -> String? {
        guard let frame, frame.isUsable, window.width.isFinite, window.height.isFinite,
              window.width > 0, window.height > 0 else { return nil }
        let x = (CGFloat(frame.x) + CGFloat(frame.w) / 2 - window.minX) / window.width
        let y = (CGFloat(frame.y) + CGFloat(frame.h) / 2 - window.minY) / window.height
        guard x.isFinite, y.isFinite, (0..<1).contains(x), (0..<1).contains(y) else { return nil }
        let horizontal = x < 1.0 / 3 ? "left" : x < 2.0 / 3 ? "center" : "right"
        let vertical = y < 1.0 / 3 ? "top" : y < 2.0 / 3 ? "middle" : "bottom"
        return "\(vertical)-\(horizontal)"
    }

    /// One result per observed row in its existing order. Never sort,
    /// renumber or request any more text from the provider to build a hint.
    public static func make(_ elements: [CompactElementSnapshot], window: CGRect) -> [ObservationHint?] {
        let labels = elements.map(Label.init)
        var counts: [Label: Int] = [:], ordinals: [Label: Int] = [:]
        for label in labels { counts[label, default: 0] += 1 }
        return zip(labels, elements).map { label, element in
            guard let count = counts[label], count > 1 || label.title.isEmpty else { return nil }
            ordinals[label, default: 0] += 1
            return ObservationHint(reason: label.title.isEmpty ? "empty_title" : "duplicate_title",
                                   ordinal: ordinals[label, default: 0], matches: count,
                                   region: region(of: element.frame, in: window))
        }
    }
}
