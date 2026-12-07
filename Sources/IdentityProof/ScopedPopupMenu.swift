import Foundation

/// Only menu edges explicitly supplied by the accessibility provider are
/// traversed. Never infer ownership from a matching label or PID alone.
public enum ScopedPopupMenu {
    public struct Entry<Node> {
        public let node: Node
        public let role: String
        public let title: String
        public let enabled: Bool
        public let children: [Node]
        public init(node: Node, role: String, title: String, enabled: Bool, children: [Node]) {
            self.node = node; self.role = role; self.title = title
            self.enabled = enabled; self.children = children
        }
    }

    /// A detached menu must either be explicitly associated with the popup,
    /// or be the sole new menu in the locked window after opening that popup.
    /// Geometry can corroborate the latter; it never establishes ownership.
    public static func root<Node>(explicit: [Node], before: [Node], after: [Node],
                                  equal: (Node, Node) -> Bool,
                                  anchored: (Node) -> Bool) -> Node? {
        func unique(_ nodes: [Node]) -> [Node] {
            var result: [Node] = []
            for node in nodes where !result.contains(where: { equal($0, node) }) { result.append(node) }
            return result
        }
        let linked = unique(explicit)
        if !linked.isEmpty { return linked.count == 1 ? linked[0] : nil }
        // Do not guess among pre-existing or competing transient menus.
        guard before.isEmpty else { return nil }
        let added = unique(after)
        guard added.count == 1, anchored(added[0]) else { return nil }
        return added[0]
    }

    public static func item<Node>(in root: Node, title: String,
                                  equal: (Node, Node) -> Bool,
                                  read: (Node) throws -> Entry<Node>?) rethrows -> Node? {
        guard !title.isEmpty else { return nil }
        var queue = [root], visited: [Node] = [], matches: [Node] = []
        var head = 0
        while head < queue.count {
            guard visited.count < 1024, queue.count <= 4096 else { return nil }
            let node = queue[head]; head += 1
            guard !visited.contains(where: { equal($0, node) }) else { continue }
            visited.append(node)
            guard let entry = try read(node), equal(entry.node, node) else { return nil }
            if head == 1 && entry.role != "AXMenu" { return nil }
            guard ["AXMenu", "AXMenuItem"].contains(entry.role) else { return nil }
            if entry.role == "AXMenuItem", entry.title.caseInsensitiveCompare(title) == .orderedSame {
                // Disabled duplicates are also ambiguous, rather than silently
                // choosing a different identically named action.
                guard entry.enabled else { return nil }
                matches.append(node)
            }
            // A single popup does not authorize entering nested submenus.
            if entry.role == "AXMenu" { queue.append(contentsOf: entry.children) }
        }
        return matches.count == 1 ? matches[0] : nil
    }
}
