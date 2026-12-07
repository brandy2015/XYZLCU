import Foundation

/// Limits distinct scheduled nodes, not merely processed nodes.
/// The budget is for observation, not proof of exhaustive identity search.
public struct ObservationNodeBudget<Node: Hashable> {
    public enum Admission: Equatable { case admitted, duplicate, exhausted }

    private let limit: Int
    private var seen: Set<Node> = []

    public init(limit: Int) {
        precondition(limit > 0)
        self.limit = limit
    }

    public var count: Int { seen.count }
    public var remaining: Int { limit - seen.count }

    public mutating func admit(_ node: Node) -> Admission {
        if seen.contains(node) { return .duplicate }
        guard remaining > 0 else { return .exhausted }
        seen.insert(node)
        return .admitted
    }
}
