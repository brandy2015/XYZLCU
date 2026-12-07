import ApplicationServices
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// This is exact element path discovery, not a truncated observation.
/// Refuse unknown child arrays or budget overflow before launching a worker.
private func pathChildCount(_ element: AXUIElement) throws -> Int {
    var count: CFIndex = 0
    let status = AXUIElementGetAttributeValueCount(element, kAXChildrenAttribute as CFString, &count)
    if status == .attributeUnsupported || status == .noValue { return 0 }
    guard status == .success, count >= 0 else {
        try fail("Asynchronous AX path child count unavailable (AX \(status.rawValue)); no press sent.", code: 5)
    }
    return count
}

private func pathChildSlice(_ element: AXUIElement, start: Int, count: Int) throws -> [AXUIElement] {
    guard count > 0 else { return [] }
    var raw: CFArray?
    let status = AXUIElementCopyAttributeValues(element, kAXChildrenAttribute as CFString, start, count, &raw)
    guard status == .success, let nodes = raw as? [AXUIElement], nodes.count == count else {
        try fail("Asynchronous AX path child slice unavailable (AX \(status.rawValue)); no press sent.", code: 5)
    }
    return nodes
}

func boundedAsyncAXPath(root: AXUIElement, target: AXUIElement) throws -> [Int] {
    var queue: [(AXUIElement, [Int])] = [(root, [])]
    var seen = Set<AXUIElement>([root])
    var head = 0
    while head < queue.count {
        try checkCommandDeadline()
        let (element, path) = queue[head]
        head += 1
        if CFEqual(element, target) { return path }
        let count = try pathChildCount(element)
        guard count == 0 || path.count < AsyncAXPathBudget.maximumDepth,
              AsyncAXPathBudget.permitsChildCount(count, remaining: AsyncAXPathBudget.maximumNodes - queue.count) else {
            try fail("Asynchronous AX path search budget exhausted; no press sent.", code: 5)
        }
        for (index, child) in try pathChildSlice(element, start: 0, count: count).enumerated() {
            if seen.insert(child).inserted { queue.append((child, path + [index])) }
        }
    }
    try fail("Cannot resolve a stable AX path for asynchronous press; no press sent.", code: 5)
}

func resolveBoundedAsyncAXPath(root: AXUIElement, encoded: String) throws -> AXUIElement {
    guard let path = AsyncAXPathBudget.decode(encoded) else {
        try fail("Invalid or over-budget asynchronous AX path; no press sent.", code: 4)
    }
    var element = root
    var seen = Set<AXUIElement>([root])
    for index in path {
        try checkCommandDeadline()
        let count = try pathChildCount(element)
        guard AsyncAXPathBudget.permitsChildCount(count, remaining: AsyncAXPathBudget.maximumChildren),
              index < count,
              let child = try pathChildSlice(element, start: index, count: 1).first,
              seen.insert(child).inserted else {
            try fail("Asynchronous AX path changed or exceeded budget; no press sent.", code: 4)
        }
        element = child
    }
    return element
}
