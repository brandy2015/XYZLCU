import AppKit
import ApplicationServices
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// Native AXTable only. Use the provider's ordered AXRows array and an exact
/// table identifier. No coordinate events, cross-window search, or row-label
/// substring matching. Array slices do not materialize the entire table.
private struct ScopedTableRows {
    let target: BGTarget
    let session: LockInfo
    let table: AXUIElement
    let identifier: String

    static func resolve(target: BGTarget, session: LockInfo, identifier: String) throws -> Self {
        try verifyFocusTarget(session)
        guard !identifier.isEmpty, identifier.utf8.count <= MCPInputContract.maximumTableIDBytes,
              let root = target.axWin, axWindowId(root) == session.windowId else {
            try refuseFocusScope("Expected an exact document and nonempty table AXIdentifier.")
        }
        var queue = [root], seen = Set<AXUIElement>(), matches: [AXUIElement] = []
        var head = 0
        while head < queue.count {
        try checkCommandDeadline()
            guard head < 2000, queue.count <= 4000 else {
                try refuseFocusScope("Table discovery budget exhausted.")
            }
            let node = queue[head]; head += 1
            guard seen.insert(node).inserted, sameWindow(node, target) else { continue }
            let role = str(node, kAXRoleAttribute) ?? ""
            if role == "AXTable" {
                if str(node, "AXIdentifier") == identifier { matches.append(node) }
                // Do not enumerate every row while discovering tables.
                continue
            }
            if !CFEqual(node, root), ["AXWindow", "AXSheet", "AXMenu", "AXMenuBar", "AXApplication", "AXOutline"].contains(role) { continue }
            queue += try array(node, kAXChildrenAttribute, maximum: 2000, optional: true)
        }
        guard matches.count == 1, let match = matches.first else {
            try refuseFocusScope("Missing or ambiguous table AXIdentifier.")
        }
        return Self(target: target, session: session, table: match, identifier: identifier)
    }

    /// Use the public bounded array API. A failed required attribute is
    /// unknown, not an empty array.
    static func count(_ node: AXUIElement, _ key: String) throws -> Int {
        var n: CFIndex = 0
        let status = AXUIElementGetAttributeValueCount(node, key as CFString, &n)
        guard status == .success, n >= 0 else {
            try refuseFocusScope("Cannot establish \(key) count (AX \(status.rawValue)).")
        }
        return n
    }

    static func array(_ node: AXUIElement, _ key: String, maximum: Int, optional: Bool = false) throws -> [AXUIElement] {
        var n: CFIndex = 0
        let status = AXUIElementGetAttributeValueCount(node, key as CFString, &n)
        if optional && (status == .attributeUnsupported || status == .noValue) { return [] }
        guard status == .success, n >= 0, n <= maximum else {
            try refuseFocusScope("Cannot read bounded \(key) array (AX \(status.rawValue)).")
        }
        if n == 0 { return [] }
        return try slice(node, key, start: 0, count: n)
    }

    static func slice(_ node: AXUIElement, _ key: String, start: Int, count: Int) throws -> [AXUIElement] {
        if count == 0 { return [] }
        var raw: CFArray?
        let status = AXUIElementCopyAttributeValues(node, key as CFString, start, count, &raw)
        guard status == .success, let rows = raw as? [AXUIElement], rows.count == count else {
            try refuseFocusScope("Cannot read exact \(key) slice (AX \(status.rawValue)).")
        }
        return rows
    }

    func live() throws {
        let other = try Self.resolve(target: target, session: session, identifier: identifier)
        guard CFEqual(table, other.table) else { try refuseFocusScope("Table instance changed.") }
    }

    func owns(_ row: AXUIElement) -> Bool {
        str(row, kAXRoleAttribute) == "AXRow" && sameWindow(row, target) &&
            (axElement(attr(row, kAXParentAttribute)).map { CFEqual($0, table) } ?? false)
    }

    func row(at index: Int, total: Int) throws -> AXUIElement {
        guard index >= 0, index < total,
              let row = try Self.slice(table, "AXRows", start: index, count: 1).first,
              owns(row) else { try refuseFocusScope("Row is outside the proven table.") }
        return row
    }

    /// Only the first cell's exact readable text is used as an independent
    /// guard against an index referring to a recycled or reordered row.
    func firstCellText(_ row: AXUIElement) throws -> String? {
        guard owns(row), let first = try Self.array(row, kAXChildrenAttribute, maximum: 64).first,
              str(first, kAXRoleAttribute) == "AXCell", sameWindow(first, target),
              axElement(attr(first, kAXParentAttribute)).map({ CFEqual($0, row) }) == true else { return nil }
        let text = try Self.array(first, kAXChildrenAttribute, maximum: 32).filter {
            ["AXStaticText", "AXTextField"].contains(str($0, kAXRoleAttribute) ?? "") &&
                sameWindow($0, target) &&
                axElement(attr($0, kAXParentAttribute)).map { CFEqual($0, first) } == true
        }.compactMap { axStringValue($0) }
        if text.count == 1 { return text[0] }
        if text.isEmpty { return axStringValue(first) }
        return nil
    }

    func selected() throws -> [AXUIElement] {
        let rows = try Self.array(table, "AXSelectedRows", maximum: 256)
        guard rows.allSatisfy(owns) else { try refuseFocusScope("Selection includes an unproven row.") }
        return rows
    }

    func visible() throws -> [AXUIElement] {
        let rows = try Self.array(table, "AXVisibleRows", maximum: 512)
        guard rows.allSatisfy(owns) else { try refuseFocusScope("Visible rows include an unproven row.") }
        return rows
    }

    func inspect(offset: Int, limit: Int) throws -> [String: Any] {
        let total = try Self.count(table, "AXRows")
        guard offset >= 0, offset <= total, (1...MCPInputContract.maximumPageSize).contains(limit) else {
            try fail("Invalid table page.", code: 4)
        }
        let rows = try Self.slice(table, "AXRows", start: offset, count: min(limit, total - offset))
        let selectedRows = try selected()
        let visibleRows = try visible()
        let items: [[String: Any]] = try rows.enumerated().map { i, row in
            guard owns(row) else { try refuseFocusScope("Page contains an unproven row.") }
            return ["index": offset + i,
                    "firstCellText": try firstCellText(row) as Any? ?? NSNull(),
                    "visible": visibleRows.contains { CFEqual($0, row) },
                    "selected": selectedRows.contains { CFEqual($0, row) }]
        }
        try live()
        guard try Self.count(table, "AXRows") == total else {
            try refuseFocusScope("Row count changed during page inspection.")
        }
        return ["tableId": identifier, "totalRows": total, "offset": offset,
                "rows": items, "visibleCount": visibleRows.count, "selectedCount": selectedRows.count,
                "selectionWritable": axSettable(table, "AXSelectedRows"), "verified": true]
    }

    /// Find the nearest reciprocal scroll-area ancestor of this table.
    /// Never scroll another list in the same window.
    func verticalBar() throws -> AXUIElement {
        var node = table
        var seen = Set<AXUIElement>()
        for _ in 0..<40 {
            guard seen.insert(node).inserted,
                  let parent = axElement(attr(node, kAXParentAttribute)),
                  sameWindow(parent, target),
                  try Self.array(parent, kAXChildrenAttribute, maximum: 2000).contains(where: { CFEqual($0, node) })
            else { try refuseFocusScope("Cannot prove the table scroll-area ancestry.") }
            let role = str(parent, kAXRoleAttribute) ?? ""
            if role == "AXScrollArea" {
                guard let bar = axElement(attr(parent, kAXVerticalScrollBarAttribute)),
                      str(bar, kAXRoleAttribute) == "AXScrollBar",
                      sameWindow(bar, target),
                      axElement(attr(bar, kAXParentAttribute)).map({ CFEqual($0, parent) }) == true,
                      axSettable(bar, kAXValueAttribute) else {
                    try refuseFocusScope("Table has no proven writable vertical scrollbar.")
                }
                return bar
            }
            guard !["AXWindow", "AXSheet", "AXApplication", "AXTable", "AXOutline", "AXMenu"].contains(role) else {
                try refuseFocusScope("No scoped table scroll-area ancestor.")
            }
            node = parent
        }
        try refuseFocusScope("Table scroll ancestry exceeded its budget.")
    }

    func scroll(fraction: Double) throws -> [String: Any] {
        guard fraction.isFinite, (0...1).contains(fraction) else { try fail("Scroll fraction must be between 0 and 1.", code: 4) }
        let bar = try verticalBar()
        // AXScrollBar's normalized value has the documented 0...1 range.
        // If the provider advertises min/max, honor its actual bounds.
        let lo = (attr(bar, kAXMinValueAttribute) as? NSNumber)?.doubleValue ?? 0
        let hi = (attr(bar, kAXMaxValueAttribute) as? NSNumber)?.doubleValue ?? 1
        guard lo.isFinite, hi.isFinite, hi > lo,
              let before = (attr(bar, kAXValueAttribute) as? NSNumber)?.doubleValue,
              before.isFinite, (lo...hi).contains(before) else {
            try refuseFocusScope("Cannot read valid table scrollbar range and value.")
        }
        let requested = lo + (hi - lo) * fraction
        let originalSelection = try selected()
        let transaction = try ScopedAXTransaction(target: target, session: session)
        try live()
        guard CFEqual(try verticalBar(), bar),
              (attr(bar, kAXValueAttribute) as? NSNumber)?.doubleValue == before else {
            try refuseFocusScope("Table scrollbar changed before write.")
        }
        let currentSelection = try selected()
        guard currentSelection.count == originalSelection.count,
              zip(currentSelection, originalSelection).allSatisfy({ CFEqual($0, $1) }) else {
            try refuseFocusScope("Table selection changed before scroll.")
        }
        let activity = try transaction.check()
        let status = try deadlineAXSet(bar, kAXValueAttribute as CFString, NSNumber(value: requested))
        guard status == .success else { try fail("Table scrollbar returned AX error; inspect before retrying.", code: 5) }
        for _ in 0..<20 {
            try live()
            guard CFEqual(try verticalBar(), bar) else { try fail("Scrollbar changed after dispatch; inspect before retrying.", code: 5) }
            if let after = (attr(bar, kAXValueAttribute) as? NSNumber)?.doubleValue,
               after.isFinite, abs(after - requested) <= max(0.0001, (hi - lo) * 0.002) {
                let selection = try selected()
                guard selection.count == originalSelection.count,
                      zip(selection, originalSelection).allSatisfy({ CFEqual($0, $1) }) else {
                    try fail("Scroll dispatched; selection changed unexpectedly. Inspect target.", code: 5)
                }
                return ["tableId": identifier, "fraction": fraction, "before": before,
                        "after": after, "visibleCount": try visible().count,
                        "selectionUnchanged": true, "verified": true,
                        "action": "AXValue", "scopedActivity": activity]
            }
            sleepMs(25)
        }
        try fail("Table scrollbar dispatched but value was not verified; inspect before retrying.", code: 5)
    }

    func select(index: Int, expected: String) throws -> [String: Any] {
        guard !expected.isEmpty, expected.utf8.count <= MCPInputContract.maximumCellBytes else {
            try fail("Expected exact first-cell text.", code: 4)
        }
        let total = try Self.count(table, "AXRows")
        let original = try row(at: index, total: total)
        guard try firstCellText(original) == expected else {
            try refuseFocusScope("Row identity does not match expected first-cell text.")
        }
        guard try visible().contains(where: { CFEqual($0, original) }) else {
            try refuseFocusScope("Row is not provider-visible. Reveal it before selecting.")
        }
        guard axSettable(table, "AXSelectedRows") else { try refuseFocusScope("Table selection is not writable.") }
        let before = try selected()
        let transaction = try ScopedAXTransaction(target: target, session: session)
        try live()
        guard try Self.count(table, "AXRows") == total,
              CFEqual(try row(at: index, total: total), original),
              try firstCellText(original) == expected,
              try visible().contains(where: { CFEqual($0, original) }) else {
            try refuseFocusScope("Row changed before selection.")
        }
        let current = try selected()
        guard current.count == before.count, zip(current, before).allSatisfy({ CFEqual($0, $1) }),
              axSettable(table, "AXSelectedRows") else { try refuseFocusScope("Table selection changed before write.") }
        let activity = try transaction.check()
        let status = try deadlineAXSet(table, "AXSelectedRows" as CFString, [original] as CFArray)
        guard status == .success else { try fail("Table AXSelectedRows returned \(status.rawValue); inspect before retrying.", code: 5) }
        for _ in 0..<15 {
            try live()
            let after = try selected()
            if after.count == 1, CFEqual(after[0], original),
               try Self.count(table, "AXRows") == total,
               CFEqual(try row(at: index, total: total), original),
               try firstCellText(original) == expected {
                return ["tableId": identifier, "index": index, "firstCellText": expected,
                        "selectedCount": 1, "verified": true, "action": "AXSelectedRows", "scopedActivity": activity]
            }
            sleepMs(25)
        }
        try fail("Table selection dispatched but exact readback failed; inspect before retrying.", code: 5)
    }
}

func scopedTableRows(target: BGTarget, session: LockInfo, identifier: String,
                     offset: Int, limit: Int, selectIndex: Int?, expected: String?, scrollFraction: Double?) throws -> [String: Any] {
    let table = try ScopedTableRows.resolve(target: target, session: session, identifier: identifier)
    if let selectIndex, let expected { return try table.select(index: selectIndex, expected: expected) }
    if let scrollFraction { return try table.scroll(fraction: scrollFraction) }
    return try table.inspect(offset: offset, limit: limit)
}
