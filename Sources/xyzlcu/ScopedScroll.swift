import AppKit
import ApplicationServices
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

// Only the coordinate scroll path uses this complete bounded hit fallback.
// A direct provider hit must still belong to the locked window.
func scopedScrollHit(_ target: BGTarget, _ point: CGPoint) throws -> AXUIElement? {
    var direct: AXUIElement?
    if AXUIElementCopyElementAtPosition(target.axApp, Float(point.x), Float(point.y), &direct) == .success,
       let direct, sameWindow(direct, target) { return direct }
    guard let root = target.axWin else { return nil }
    var queue = [(root, 0)], seen = Set<AXUIElement>([root]), head = 0
    var best: (element: AXUIElement, depth: Int, area: Double)?
    while head < queue.count {
        try checkCommandDeadline()
        let (element, depth) = queue[head]; head += 1
        guard sameWindow(element, target) else { continue }
        let node = try scopedPressNode(element, operation: "Scoped scroll hit")
        if let f = node.frame, let x = f["x"], let y = f["y"], let w = f["w"], let h = f["h"],
           w > 0, h > 0, CGRect(x: x, y: y, width: w, height: h).contains(point) {
            let area = Double(w) * Double(h)
            if best.map({ depth > $0.depth || (depth == $0.depth && area < $0.area) }) ?? true {
                best = (element, depth, area)
            }
        }
        let remaining = depth < 20 ? 1200 - queue.count : 0
        let direct = try scopedPressChildren(element, remaining: remaining,
                                             width: 1200, operation: "Scoped scroll hit")
        for child in direct where seen.insert(child).inserted { queue.append((child, depth + 1)) }
    }
    return best?.element
}

private struct ScrollWrite {
    let axis: String
    let attribute: String
    let bar: AXUIElement
    let before: Double
    let requested: Double
    let tolerance: Double
}

// Plan both axes before any write. Never follow an uncertain provider reply
// with a different input route or claim that previously dispatched axes rolled back.
func scopedSetScroll(_ area: AXUIElement, context: DeepAXContext, dx: Double, dy: Double,
                     fraction: Double? = nil) throws -> [String: Any]? {
    guard let session = commandFocusLock, let target = context.background,
          sameWindow(area, target), str(area, kAXRoleAttribute) == "AXScrollArea",
          dx.isFinite, dy.isFinite, fraction?.isFinite ?? true else {
        try refuseFocusScope("Scoped scroll requires a proven area and finite deltas.")
    }
    let children = try scopedPressChildren(area, remaining: ScopedPressSearchBudget.maximumChildren,
                                          width: ScopedPressSearchBudget.maximumChildren, operation: "Scoped scroll")
    var contentFrames: [[String: Int]] = []
    for child in children {
        guard sameWindow(child, target) else { continue }
        let node = try scopedPressNode(child, operation: "Scoped scroll")
        if node.role != "AXScrollBar", let frame = node.frame { contentFrames.append(frame) }
    }
    let visibleFrame = frame(area) ?? [:]
    var writes: [ScrollWrite] = []
    for (axis, delta, attribute, dimension) in [("vertical", dy, kAXVerticalScrollBarAttribute, "h"),
                                                 ("horizontal", dx, kAXHorizontalScrollBarAttribute, "w")] where delta != 0 {
        guard let bar = axElement(attr(area, attribute)), sameWindow(bar, target),
              axSettable(bar, kAXValueAttribute),
              let before = (attr(bar, kAXValueAttribute) as? NSNumber)?.doubleValue else { return nil }
        let low = (attr(bar, kAXMinValueAttribute) as? NSNumber)?.doubleValue ?? 0
        let high = (attr(bar, kAXMaxValueAttribute) as? NSNumber)?.doubleValue ?? 1
        let visible = Double(visibleFrame[dimension] ?? 0)
        let content = contentFrames.compactMap { $0[dimension] }.max().map(Double.init) ?? visible
        guard let plan = ScopedScrollValue.plan(before: before, low: low, high: high,
                                                visible: visible, content: content, delta: delta, fraction: fraction) else {
            try refuseFocusScope("Invalid or nonfinite scrollbar plan; no planned axis dispatched.")
        }
        writes.append(.init(axis: axis, attribute: attribute, bar: bar, before: before,
                            requested: plan.value, tolerance: plan.tolerance))
    }
    guard !writes.isEmpty else { return nil }
    var axes: [String: Any] = [:]
    for write in writes {
        try verifyFocusTarget(session)
        try guardLockFailure()
        guard sameWindow(area, target), sameWindow(write.bar, target),
              let live = axElement(attr(area, write.attribute)), CFEqual(live, write.bar),
              (attr(write.bar, kAXValueAttribute) as? NSNumber)?.doubleValue == write.before else {
            try refuseFocusScope("Scrollbar changed before dispatch; earlier axes may have moved. Inspect before retrying.")
        }
        let status = try deadlineAXSet(write.bar, kAXValueAttribute as CFString, NSNumber(value: write.requested))
        guard status == .success else {
            try fail("Scoped scrollbar write returned \(status.rawValue); outcome uncertain. Inspect before retrying.", code: 5)
        }
        sleepMs(60)
        try verifyFocusTarget(session)
        let after = (attr(write.bar, kAXValueAttribute) as? NSNumber)?.doubleValue
        guard sameWindow(write.bar, target), let after, after.isFinite, abs(after - write.requested) <= write.tolerance else {
            try fail("Scoped scrollbar write dispatched but readback unverified. Inspect before retrying.", code: 5)
        }
        axes[write.axis] = ["before": write.before, "requested": write.requested, "after": after, "verified": true, "changed": after != write.before]
    }
    return ["scrollArea": describe(area), "axes": axes, "verified": true]
}
