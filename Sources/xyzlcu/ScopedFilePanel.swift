import AppKit
import ApplicationServices
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// Explicitly attached, same-process NSOpenPanel only. No global input or
/// window-geometry inference. The document focus lock is never replaced.
private struct ScopedFilePanel {
    let target: BGTarget
    let session: LockInfo
    let sheet: AXUIElement
    let sheetID: CGWindowID

    /// Unlike the optional discovery helper, this read must prove a complete
    /// array. Unsupported/noValue/transport errors cannot establish absence.
    static func requiredArray(_ element: AXUIElement, _ attribute: String,
                              maximum: Int, operation: String) throws -> [AXUIElement] {
        try checkCommandDeadline()
        var count: CFIndex = 0
        guard AXUIElementGetAttributeValueCount(element, attribute as CFString, &count) == .success,
              count >= 0, count <= maximum else {
            try refuseFocusScope("\(operation): required array count unavailable or over budget.")
        }
        var items: [AXUIElement]?
        if count == 0 {
            items = []
        } else {
            try checkCommandDeadline()
            var raw: CFArray?
            if AXUIElementCopyAttributeValues(element, attribute as CFString, 0, count, &raw) == .success {
                items = raw as? [AXUIElement]
            }
        }
        try checkCommandDeadline()
        var finalCount: CFIndex = 0
        let finalStatus = AXUIElementGetAttributeValueCount(element, attribute as CFString, &finalCount)
        guard let complete = ScopedFilePanelPolicy.completeSnapshot(
            declaredCount: count, elements: items,
            finalCount: finalStatus == .success ? finalCount : nil, maximum: maximum) else {
            try refuseFocusScope("\(operation): required array changed or could not be read completely.")
        }
        return complete
    }

    /// A successful read of the original document's direct children is
    /// required after dispatch. Detachment is not receiving-app acceptance.
    func panelWasDetached() throws -> Bool {
        do {
            try checkCommandDeadline()
            try verifyFocusTarget(session)
            guard let root = target.axWin, axWindowId(root) == target.windowId,
                  Self.pid(root) == target.pid else {
                try fail("Original document unavailable.", code: 5)
            }
            let direct = try Self.requiredArray(root, kAXChildrenAttribute, maximum: 1024,
                                                operation: "Post-dispatch document children")
            return !direct.contains(where: { CFEqual($0, sheet) })
        } catch let error as XErr {
            // Preserve deadline and scope codes; this failure follows dispatch
            // and cannot establish that the provider did nothing.
            throw XErr(msg: "Panel action already dispatched; outcome uncertain; do not retry. \(error.msg)",
                       code: error.code, hint: error.hint, policyCode: error.policyCode)
        }
    }

    static func resolve(_ target: BGTarget, _ session: LockInfo) throws -> Self {
        try verifyFocusTarget(session)
        guard let root = target.axWin, axWindowId(root) == target.windowId else {
            try refuseFocusScope("Bind the original document window, not the transient panel.")
        }
        let sheets = try requiredArray(root, kAXChildrenAttribute, maximum: 1024,
                                       operation: "Document children").filter { str($0, kAXRoleAttribute) == "AXSheet" }
        guard let sheet = sheets.first, let wid = axWindowId(sheet),
              let info = cgWindowInfo(wid),
              ScopedFilePanelPolicy.permitsSheet(count: sheets.count,
                correctIdentifier: str(sheet, "AXIdentifier") == "open-panel",
                sameProcess: pid(sheet) == target.pid,
                directParent: axElement(attr(sheet, kAXParentAttribute)).map { CFEqual($0, root) } ?? false,
                distinctWindow: wid != target.windowId,
                visibleOwnedWindow: info[kCGWindowOwnerPID as String] as? Int == Int(target.pid) &&
                    info[kCGWindowIsOnscreen as String] as? Bool == true) else {
            try refuseFocusScope("Expected one visible open-panel sheet attached to the locked document.")
        }
        return Self(target: target, session: session, sheet: sheet, sheetID: wid)
    }

    static func pid(_ node: AXUIElement) -> pid_t? {
        var pid: pid_t = 0
        return AXUIElementGetPid(node, &pid) == .success ? pid : nil
    }

    func live() throws -> Self {
        let current = try Self.resolve(target, session)
        guard current.sheetID == sheetID, CFEqual(current.sheet, sheet) else {
            try refuseFocusScope("File panel changed; observe again.")
        }
        return current
    }

    /// Follow only explicit parent/child links, never app siblings or
    /// menu trees. A sheet's provider may expose another internal CG ID.
    func owns(_ node: AXUIElement) -> Bool {
        var cursor = node
        var seen = Set<AXUIElement>()
        for _ in 0..<80 {
            guard Self.pid(cursor) == target.pid, seen.insert(cursor).inserted else { return false }
            if CFEqual(cursor, sheet) { return true }
            let role = str(cursor, kAXRoleAttribute) ?? ""
            guard !["AXWindow", "AXApplication", "AXSheet", "AXMenu", "AXMenuBar", "AXMenuItem"].contains(role),
                  let parent = axElement(attr(cursor, kAXParentAttribute)),
                  linkedChildren(parent).contains(where: { CFEqual($0, cursor) }) else { return false }
            cursor = parent
        }
        return false
    }

    // AppKit outline providers may publish expanded rows via AXRows or
    // AXDisclosedRows rather than the ordinary AXChildren attribute.
    // Restrict these additional edges to outline/row roles; owns() still
    // requires the exact reciprocal parent link and same-process chain.
    func linkedChildren(_ node: AXUIElement) -> [AXUIElement] {
        var result = children(node)
        let role = str(node, kAXRoleAttribute) ?? ""
        let attribute: String? = role == "AXOutline" ? "AXRows" : (role == "AXRow" ? "AXDisclosedRows" : nil)
        if let attribute, let rows = attr(node, attribute) as? [AXUIElement] {
            for row in rows where str(row, kAXRoleAttribute) == "AXRow" &&
                !result.contains(where: { CFEqual($0, row) }) {
                result.append(row)
            }
        }
        return result
    }

    func rows(_ outline: AXUIElement) throws -> [AXUIElement] {
        // Column view exposes file items as direct AXGroup children of a
        // proven AXList, not outline rows. Do not search sibling columns.
        if str(outline, kAXRoleAttribute) == "AXList" {
            guard owns(outline), axSettable(outline, "AXSelectedChildren") else {
                try refuseFocusScope("Column list is no longer writable and owned.")
            }
            let items = try boundedLegacyAttribute(outline, kAXChildrenAttribute, remaining: 4096, width: 4096, operation: "Column list")
            guard items.count <= 6000 else {
                try refuseFocusScope("Column item search exceeded its bounded budget.")
            }
            return items.filter { str($0, kAXRoleAttribute) == "AXGroup" && owns($0) }
        }
        var queue = linkedChildren(outline).filter { str($0, kAXRoleAttribute) == "AXRow" }
        var seen = Set<AXUIElement>(), result: [AXUIElement] = [], head = 0
        while head < queue.count {
            try checkCommandDeadline()
            guard head < 6000, queue.count <= 12000 else {
                try refuseFocusScope("Outline row search exceeded its bounded budget.")
            }
            let row = queue[head]; head += 1
            guard seen.insert(row).inserted, owns(row) else { continue }
            result.append(row)
            if (attr(row, "AXDisclosing") as? NSNumber)?.boolValue == true {
                queue += linkedChildren(row).filter { str($0, kAXRoleAttribute) == "AXRow" }
            }
        }
        return result
    }

    func nodes(from root: AXUIElement? = nil, limit: Int = 6000,
               stopAt: Set<String> = []) throws -> [AXUIElement] {
        var queue = [root ?? sheet], seen = Set<AXUIElement>(), result: [AXUIElement] = [], head = 0
        while head < queue.count {
        try checkCommandDeadline()
            guard head < limit, queue.count <= limit * 2 else {
                try refuseFocusScope("File panel search budget exceeded.")
            }
            let node = queue[head]; head += 1
            guard seen.insert(node).inserted else { continue }
            guard Self.pid(node) == target.pid else { continue }
            let role = str(node, kAXRoleAttribute) ?? ""
            if !CFEqual(node, sheet), ["AXWindow", "AXSheet", "AXApplication", "AXMenu", "AXMenuBar", "AXMenuItem"].contains(role) { continue }
            result.append(node)
            if !CFEqual(node, root ?? sheet), stopAt.contains(role) { continue }
            let next = try boundedLegacyAttribute(node, kAXChildrenAttribute,
                remaining: limit * 2 - queue.count, width: limit,
                operation: "Attached file panel")
            queue += next
        }
        return result
    }

    // Fixed controls are outside the large file-row and sidebar subtrees.
    // Complete bounded discovery of this projection avoids repeatedly asking
    // the provider for every filename and cell merely to identify a view.
    func panelControls() throws -> [AXUIElement] {
        try nodes(limit: 1024, stopAt: ["AXOutline", "AXBrowser", "AXTable", "AXList", "AXRow", "AXColumn"])
    }

    func unique(id: String, role: String) throws -> AXUIElement {
        let matches = try panelControls().filter {
            str($0, "AXIdentifier") == id && str($0, kAXRoleAttribute) == role
        }
        guard matches.count == 1, let match = matches.first, owns(match) else {
            try refuseFocusScope("Missing or ambiguous panel control: \(id)")
        }
        return match
    }

    func checkWrite(_ node: AXUIElement, transaction: ScopedAXTransaction) throws -> String {
        _ = try live()
        try guardLockFailure()
        guard owns(node) else { try refuseFocusScope("Control is outside the proven panel subtree.") }
        return try transaction.check()
    }

    func outlines(sidebar: Bool) throws -> AXUIElement {
        let matches = try panelControls().filter {
            str($0, kAXRoleAttribute) == "AXOutline" &&
            (sidebar ? str($0, "AXIdentifier") != "ListView" : str($0, "AXIdentifier") == "ListView") &&
            axSettable($0, "AXSelectedRows")
        }
        guard matches.count == 1, let match = matches.first, owns(match) else {
            try refuseFocusScope("Expected one writable panel outline.")
        }
        return match
    }

    func completeColumnSelection(_ column: AXUIElement) throws -> [AXUIElement] {
        let selected = try Self.requiredArray(column, kAXSelectedChildrenAttribute,
                                              maximum: 4096, operation: "Column selection")
        let items = try Self.requiredArray(column, kAXChildrenAttribute,
                                           maximum: 4096, operation: "Column list")
        guard selected.allSatisfy({ item in
            owns(item) && str(item, kAXRoleAttribute) == "AXGroup" &&
            items.contains(where: { CFEqual($0, item) })
        }) else {
            try refuseFocusScope("Column selection is not a proven list member.")
        }
        return selected
    }

    /// Resolve the active file column from provider paths and the selected
    /// ancestor-directory chain, never from geometry, order or guessed names.
    func fileContents() throws -> AXUIElement {
        let all = try panelControls()
        let listViews = all.filter {
            str($0, kAXRoleAttribute) == "AXOutline" && str($0, "AXIdentifier") == "ListView"
        }
        let browsers = all.filter {
            str($0, kAXRoleAttribute) == "AXBrowser" && str($0, "AXIdentifier") == "ColumnView"
        }
        let columns: [AXUIElement]
        if browsers.count == 1, let browser = browsers.first, owns(browser) {
            columns = try nodes(from: browser, limit: 1024, stopAt: ["AXList", "AXOutline", "AXTable", "AXRow"]).filter {
                str($0, kAXRoleAttribute) == "AXList"
            }
        } else {
            columns = []
        }
        let mode = ScopedFilePanelPolicy.contentMode(
            listViewCount: listViews.count, columnViewCount: browsers.count,
            columnListCount: columns.count)
        if mode == .outline, let outline = listViews.first,
           owns(outline), axSettable(outline, "AXSelectedRows") {
            return outline
        }
        if mode == .singleColumn, let column = columns.first,
           owns(column), axSettable(column, "AXSelectedChildren") {
            _ = try completeColumnSelection(column)
            return column
        }
        if mode == .multipleColumns {
            guard columns.allSatisfy({ owns($0) && axSettable($0, "AXSelectedChildren") }) else {
                try refuseFocusScope("Column ownership or selection support is unavailable.")
            }
            var directorySelections: [String?] = []
            for column in columns {
                let selection = try completeColumnSelection(column)
                guard selection.count <= 1 else {
                    try refuseFocusScope("Column selection is ambiguous or unowned.")
                }
                directorySelections.append(selection.first.flatMap(urlEvidence).flatMap(ScopedFilePanelPolicy.canonicalDirectory))
            }
            let displayed = try location()
            var candidates: [AXUIElement] = []
            for index in columns.indices {
                guard let directory = ScopedFilePanelPolicy.ancestorDirectory(selected: directorySelections, excluding: index),
                      displayed == URL(fileURLWithPath: directory).lastPathComponent ||
                        displayed == FileManager.default.displayName(atPath: directory) else { continue }
                let items = try rows(columns[index])
                let parents = Set(items.compactMap(urlEvidence).compactMap {
                    ScopedFilePanelPolicy.canonicalDirectory(URL(fileURLWithPath: $0).deletingLastPathComponent().path)
                })
                if parents == [directory] { candidates.append(columns[index]) }
            }
            if candidates.count == 1, let active = candidates.first { return active }
            try refuseFocusScope("No unique active column matches the provider directory and selected ancestors.")
        }
        try refuseFocusScope("Expected one owned writable ListView outline or a proven ColumnView directory chain.")
    }

    func selectionAttribute(_ list: AXUIElement) -> String {
        str(list, kAXRoleAttribute) == "AXList" ? "AXSelectedChildren" : "AXSelectedRows"
    }

    func rowName(_ row: AXUIElement) -> String? {
        if str(row, kAXRoleAttribute) == "AXGroup" {
            guard owns(row), let parent = axElement(attr(row, kAXParentAttribute)),
                  str(parent, kAXRoleAttribute) == "AXList",
                  children(parent).contains(where: { CFEqual($0, row) }) else { return nil }
            let names = children(row).filter {
                str($0, kAXRoleAttribute) == "AXTextField" && owns($0)
            }.compactMap { axStringValue($0) }
            return names.count == 1 ? names.first : nil
        }
        guard str(row, kAXRoleAttribute) == "AXRow" else { return nil }
        // First cell is the name column. Never match another column, partial
        // label, or metadata text such as file size or modification date.
        guard let cell = children(row).first,
              str(cell, kAXRoleAttribute) == "AXCell" else { return nil }
        let values = children(cell).filter {
            ["AXStaticText", "AXTextField"].contains(str($0, kAXRoleAttribute) ?? "")
        }.compactMap { axStringValue($0) }
        return values.count == 1 ? values.first : nil
    }

    func exactRow(_ outline: AXUIElement, _ name: String) throws -> AXUIElement {
        let matches = try rows(outline).filter { rowName($0) == name }
        guard matches.count == 1, let row = matches.first, owns(row) else {
            try refuseFocusScope("Missing or ambiguous exact file-panel row: \(name)")
        }
        return row
    }

    func selected(_ outline: AXUIElement) throws -> [AXUIElement] {
        if selectionAttribute(outline) == "AXSelectedChildren" {
            return try completeColumnSelection(outline)
        }
        return try Self.requiredArray(outline, "AXSelectedRows", maximum: 6000,
                                      operation: "Outline selection")
    }

    func selectRow(_ outline: AXUIElement, _ row: AXUIElement,
                   transaction: ScopedAXTransaction, expectedLocation: String,
                   expectedSelection: [AXUIElement]) throws -> (activity: String, status: AXError) {
        _ = try checkWrite(outline, transaction: transaction)
        let currentSelection = try selected(outline)
        guard try location() == expectedLocation,
              currentSelection.count == expectedSelection.count,
              zip(currentSelection, expectedSelection).allSatisfy({ CFEqual($0.0, $0.1) }) else {
            try refuseFocusScope("Panel location or selection changed before mutation.")
        }
        guard owns(row), try rows(outline).contains(where: { CFEqual($0, row) }) else {
            try refuseFocusScope("Row is not a proven member of the current outline.")
        }
        let attribute = selectionAttribute(outline)
        guard axSettable(outline, attribute) else {
            try refuseFocusScope("Selection attribute is no longer writable.")
        }
        if attribute == "AXSelectedChildren" {
            guard CFEqual(try fileContents(), outline) else {
                try refuseFocusScope("Column identity changed before selection.")
            }
            let latestSelection = try completeColumnSelection(outline)
            guard ScopedFilePanelPolicy.matchesSelection(latestSelection, expected: expectedSelection, equal: CFEqual) else {
                try refuseFocusScope("Column identity or selection readback is unavailable.")
            }
        }
        let activity = try transaction.check()
        let result = try deadlineAXSet(outline, attribute as CFString, [row] as CFArray)
        // AppKit providers may return an error after changing the selection.
        // Callers must observe the result once and never replay automatically.
        return (activity, result)
    }

    func location() throws -> String {
        axStringValue(try unique(id: "where popup", role: "AXPopUpButton")) ?? ""
    }

    func urlEvidence(_ node: AXUIElement) -> String? {
        var candidates = [node]
        if let cell = children(node).first, str(cell, kAXRoleAttribute) == "AXCell" {
            candidates.append(cell)
            candidates += children(cell).filter {
                ["AXStaticText", "AXTextField", "AXImage"].contains(str($0, kAXRoleAttribute) ?? "")
            }
        }
        if str(node, kAXRoleAttribute) == "AXGroup" {
            candidates += children(node).filter { str($0, kAXRoleAttribute) == "AXTextField" }
        }
        var paths = Set<String>()
        for candidate in candidates where owns(candidate) {
            for key in ["AXURL", "AXDocument"] {
                guard let raw = attr(candidate, key) else { continue }
                let url = (raw as? URL) ?? (raw as? String).flatMap { URL(string: $0) }
                guard let url, url.isFileURL,
                      let path = ScopedFilePanelPolicy.providerFilePath(url) else { continue }
                paths.insert(path)
            }
        }
        return paths.count == 1 ? paths.first : nil
    }

    func inspect() throws -> [String: Any] {
        let outline = try fileContents()
        let chosen = try selected(outline)
        let button = try unique(id: "OKButton", role: "AXButton")
        func state(_ node: AXUIElement) -> [String: Any] {
            var attributes: CFArray?
            _ = AXUIElementCopyAttributeNames(node, &attributes)
            return ["role": str(node, kAXRoleAttribute) ?? "",
                    "enabled": (attr(node, kAXEnabledAttribute) as? NSNumber) as Any? ?? NSNull(),
                    "focused": (attr(node, kAXFocusedAttribute) as? NSNumber) as Any? ?? NSNull(),
                    "selected": (attr(node, kAXSelectedAttribute) as? NSNumber) as Any? ?? NSNull(),
                    "selectedWritable": axSettable(node, kAXSelectedAttribute),
                    "focusedWritable": axSettable(node, kAXFocusedAttribute),
                    "actions": axActions(node),
                    "attributes": (attributes as? [String]) ?? []]
        }
        let selectedStates = chosen.map { row -> [String: Any] in
            var details = state(row)
            if let cell = children(row).first {
                details["nameCell"] = state(cell)
                details["nameChildren"] = children(cell).filter { owns($0) }.map(state)
            }
            return details
        }
        let enabled = (attr(button, kAXEnabledAttribute) as? NSNumber)?.boolValue == true
        let names = chosen.compactMap(rowName)
        let paths = chosen.compactMap(urlEvidence)
        return ["verified": true, "panelWindowId": Int(sheetID),
                "location": try location(), "selectionAttribute": selectionAttribute(outline),
                "viewMode": selectionAttribute(outline) == "AXSelectedChildren" ? "column" : "outline",
                "selectedNames": names,
                "selectedPaths": paths, "confirmEnabled": enabled,
                "selectionState": ScopedFilePanelPolicy.selectionState(
                    selectedCount: chosen.count, pathCount: paths.count, confirmEnabled: enabled),
                "outlineState": state(outline), "selectedRowStates": selectedStates,
                "confirmState": state(button)]
    }

    func navigate(_ name: String) throws -> [String: Any] {
        let transaction = try ScopedAXTransaction(target: target, session: session, additionalWindows: [sheetID])
        let outline = try outlines(sidebar: true)
        let before = try location()
        let selection = try selected(outline)
        let row = try exactRow(outline, name)
        let receipt = try selectRow(outline, row, transaction: transaction,
                                    expectedLocation: before, expectedSelection: selection)
        for _ in 0..<30 {
            try checkCommandDeadline()
            let current = try live()
            if try current.location() == name {
                return ["verified": true, "panelWindowId": Int(sheetID), "location": name,
                        "action": "AXSelectedRows", "providerStatus": receipt.status.rawValue,
                        "scopedActivity": receipt.activity]
            }
            sleepMs(100)
        }
        try fail("Sidebar selection dispatched, but location readback did not match; inspect before retrying.", code: 5)
    }

    /// Require an explicit provider path for disambiguating visible rows.
    /// Never infer a path from the displayed folder name or sidebar location.
    func exactPathRow(_ outline: AXUIElement, _ path: String) throws -> AXUIElement {
        guard path.hasPrefix("/") else { try fail("Expected an absolute path.", code: 4) }
        let expected = URL(fileURLWithPath: path).standardizedFileURL
        let matches = try rows(outline).filter {
            rowName($0) == expected.lastPathComponent && urlEvidence($0) == expected.path
        }
        guard matches.count == 1, let row = matches.first, owns(row) else {
            try refuseFocusScope("No unique visible row has the requested absolute path.")
        }
        return row
    }

    func expandDirectory(_ path: String) throws -> [String: Any] {
        let transaction = try ScopedAXTransaction(target: target, session: session, additionalWindows: [sheetID])
        let expected = URL(fileURLWithPath: path).standardizedFileURL
        guard path.hasPrefix("/") else { try fail("Expected an absolute directory path.", code: 4) }
        let values = try expected.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard values.isDirectory == true, values.isSymbolicLink != true else {
            try refuseFocusScope("Expected a non-symlink directory.")
        }
        let outline = try fileContents()
        guard selectionAttribute(outline) == "AXSelectedRows" else {
            try refuseFocusScope("Directory disclosure is supported only in ListView.")
        }
        let before = try location()
        let row = try exactPathRow(outline, expected.path)
        if (attr(row, "AXDisclosing") as? NSNumber)?.boolValue == true {
            return ["verified": true, "expanded": true, "changed": false, "directory": expected.path]
        }
        guard axSettable(row, "AXDisclosing") else {
            try refuseFocusScope("Directory row does not expose writable AXDisclosing. No confirmation button pressed.")
        }
        _ = try checkWrite(row, transaction: transaction)
        guard try location() == before, urlEvidence(row) == expected.path,
              (attr(row, "AXDisclosing") as? NSNumber)?.boolValue == false else {
            try refuseFocusScope("Directory row changed before expansion.")
        }
        let activity = try transaction.check()
        let status = try deadlineAXSet(row, "AXDisclosing" as CFString, kCFBooleanTrue)
        guard status == .success else { try fail("AXDisclosing failed: \(status.rawValue)", code: 5) }
        for _ in 0..<30 {
            try checkCommandDeadline()
            let current = try live()
            guard try current.location() == before else { try refuseFocusScope("Directory changed during expansion.") }
            if current.owns(row), current.urlEvidence(row) == expected.path,
               (attr(row, "AXDisclosing") as? NSNumber)?.boolValue == true {
                return ["verified": true, "expanded": true, "changed": true, "directory": expected.path,
                        "action": "AXDisclosing", "scopedActivity": activity]
            }
            sleepMs(100)
        }
        try fail("Directory expansion was dispatched but not verified.", code: 5)
    }

    /// Explicit alternative native selection setter, not file acceptance.
    /// Only use a provider-proven regular file, with no other selected row.
    func selectFile(_ name: String, absolutePath: String? = nil, useRowSelection: Bool = false) throws -> [String: Any] {
        let transaction = try ScopedAXTransaction(target: target, session: session, additionalWindows: [sheetID])
        let outline = try fileContents()
        let before = try location()
        let selection = try selected(outline)
        if selectionAttribute(outline) == "AXSelectedChildren" {
            guard let absolutePath, !useRowSelection else {
                try refuseFocusScope("Column selection requires an exact absolute path and AXSelectedChildren.")
            }
            let values = try URL(fileURLWithPath: absolutePath).resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard values.isRegularFile == true, values.isSymbolicLink != true else {
                try refuseFocusScope("Column selection requires a regular non-symlink file.")
            }
        }
        let row = try absolutePath.map { try exactPathRow(outline, $0) } ?? exactRow(outline, name)
        if selectionAttribute(outline) == "AXSelectedChildren" {
            guard selection.isEmpty || (selection.count == 1 && CFEqual(selection[0], row)) else {
                try refuseFocusScope("Column selection would replace a different file.")
            }
        }
        if selection.count == 1, CFEqual(selection[0], row) {
            var result = try inspect()
            result["action"] = "none"
            result["changed"] = false
            return result
        }
        let receipt: (activity: String, status: AXError)
        if useRowSelection {
            guard let absolutePath, urlEvidence(row) == absolutePath,
                  axSettable(row, kAXSelectedAttribute),
                  selection.isEmpty || (selection.count == 1 && CFEqual(selection[0], row)) else {
                try refuseFocusScope("Row selection requires an exact path and no other selected file.")
            }
            let values = try URL(fileURLWithPath: absolutePath).resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard values.isRegularFile == true, values.isSymbolicLink != true else {
                try refuseFocusScope("Row selection requires a regular non-symlink file.")
            }
            _ = try checkWrite(row, transaction: transaction)
            let current = try selected(outline)
            guard try location() == before, current.count == selection.count,
                  zip(current, selection).allSatisfy({ CFEqual($0.0, $0.1) }),
                  urlEvidence(row) == absolutePath else {
                try refuseFocusScope("File selection changed before row selection.")
            }
            let activity = try transaction.check()
            let status = try deadlineAXSet(row, kAXSelectedAttribute as CFString, kCFBooleanTrue)
            receipt = (activity, status)
        } else {
            receipt = try selectRow(outline, row, transaction: transaction,
                                    expectedLocation: before, expectedSelection: selection)
        }
        for _ in 0..<30 {
            try checkCommandDeadline()
            let current = try live()
            guard try current.location() == before else {
                try refuseFocusScope("Directory changed during selection.")
            }
            let currentOutline = try current.fileContents()
            let chosen = try current.selected(currentOutline)
            if chosen.count == 1, current.rowName(chosen[0]) == name, current.owns(chosen[0]),
               absolutePath == nil || current.urlEvidence(chosen[0]) == absolutePath {
                var result = try current.inspect()
                result["action"] = useRowSelection ? "AXSelected" : current.selectionAttribute(currentOutline)
                result["scopedActivity"] = receipt.activity
                result["providerStatus"] = receipt.status.rawValue
                result["providerReturnedSuccess"] = receipt.status == .success
                result["uploadVerified"] = false
                result["selectionReadbackVerified"] = true
                // Selection is not an upload. Do not press OK automatically.
                return result
            }
            sleepMs(100)
        }
        try fail("File selection dispatched (provider status \(receipt.status.rawValue)) but exact row readback failed; do not retry blindly.", code: 5)
    }

    /// An explicit alternative to the confirmation-button route, invoking the
    /// native file item's advertised open action. Never press a disabled OK
    /// control or synthesize input. The provider retains its file-type filters.
    /// Closing the sheet is not evidence that the receiving app saved a file.
    func openFile(path: String) throws -> [String: Any] {
        guard path.hasPrefix("/") else { try fail("Expected an absolute path.", code: 4) }
        let expected = URL(fileURLWithPath: path).standardizedFileURL
        let values = try expected.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true else {
            try refuseFocusScope("Native open requires a regular non-symlink file.")
        }
        let transaction = try ScopedAXTransaction(target: target, session: session, additionalWindows: [sheetID])
        let column = try fileContents()
        guard selectionAttribute(column) == "AXSelectedChildren" else {
            try refuseFocusScope("Native item open requires a proven ColumnView selection.")
        }
        let original = try completeColumnSelection(column)
        let before = try location()
        let row = try exactPathRow(column, expected.path)
        guard original.isEmpty || (original.count == 1 && CFEqual(original[0], row)) else {
            try refuseFocusScope("Native open would replace another selected file.")
        }
        let fields = children(row).filter {
            str($0, kAXRoleAttribute) == "AXTextField" && owns($0) &&
                urlEvidence($0) == expected.path && axStringValue($0) == expected.lastPathComponent
        }
        guard fields.count == 1, let field = fields.first,
              (attr(field, kAXEnabledAttribute) as? NSNumber)?.boolValue == true,
              axActions(row).contains("AXOpen") else {
            try refuseFocusScope("Exact file item does not advertise an enabled native open action.")
        }
        _ = try checkWrite(row, transaction: transaction)
        guard CFEqual(try fileContents(), column), try location() == before,
              CFEqual(try exactPathRow(column, expected.path), row) else {
            try refuseFocusScope("Native file item or directory changed before dispatch.")
        }
        let latestSelection = try completeColumnSelection(column)
        guard ScopedFilePanelPolicy.matchesSelection(latestSelection, expected: original, equal: CFEqual),
              owns(field), urlEvidence(field) == expected.path,
              axStringValue(field) == expected.lastPathComponent,
              (attr(field, kAXEnabledAttribute) as? NSNumber)?.boolValue == true,
              axActions(row).contains("AXOpen") else {
            try refuseFocusScope("Native file item changed before dispatch.")
        }
        let liveValues = try expected.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard liveValues.isRegularFile == true, liveValues.isSymbolicLink != true else {
            try refuseFocusScope("Native open file changed before dispatch.")
        }
        let activity = try transaction.check()
        let status = try deadlineAXPerform(row, "AXOpen" as CFString)
        // The action may have completed even with a provider error. No retry.
        for _ in 0..<30 {
            if try panelWasDetached() {
                return ["verified": true, "panelClosed": true, "requestedFile": expected.path,
                        "action": "AXOpen", "providerStatus": status.rawValue,
                        "scopedActivity": activity, "uploadVerified": false,
                        "acceptanceVerified": false,
                        "reason": "Native item action dispatched and sheet closed; verify the receiving application's exact file result independently."]
            }
            sleepMs(100)
        }
        try fail("Native item action dispatched (provider status \(status.rawValue)), but the panel stayed open. Do not retry or force confirmation; inspect the provider state.", code: 5)
    }

    /// Dismiss only the currently proven attached file panel, without accepting a file.
    func cancel() throws -> [String: Any] {
        let transaction = try ScopedAXTransaction(target: target, session: session, additionalWindows: [sheetID])
        let button = try unique(id: "CancelButton", role: "AXButton")
        _ = try checkWrite(button, transaction: transaction)
        guard (attr(button, kAXEnabledAttribute) as? NSNumber)?.boolValue == true,
              axActions(button).contains("AXPress") else {
            try refuseFocusScope("Panel cancellation is unavailable.")
        }
        let activity = try transaction.check()
        let status = try deadlineAXPerform(button, kAXPressAction as CFString)
        guard status == .success else { try fail("Panel cancellation returned \(status.rawValue).", code: 5) }
        for _ in 0..<30 {
            if try panelWasDetached() {
                return ["verified": true, "panelClosed": true, "cancelled": true,
                        "scopedActivity": activity, "uploadVerified": false]
            }
            sleepMs(100)
        }
        try fail("Cancellation dispatched but panel closure not verified.", code: 5)
    }

    func confirm(path: String) throws -> [String: Any] {
        let transaction = try ScopedAXTransaction(target: target, session: session, additionalWindows: [sheetID])
        let expected = URL(fileURLWithPath: path).standardizedFileURL
        guard path.hasPrefix("/"), !expected.hasDirectoryPath else {
            try fail("Confirm requires an absolute regular-file path.", code: 4)
        }
        let values = try expected.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true else {
            try refuseFocusScope("Expected file is not a regular non-symlink file.")
        }
        let outline = try fileContents()
        let chosen = try selected(outline)
        guard chosen.count == 1, owns(chosen[0]),
              ScopedFilePanelPolicy.permitsConfirmation(expectedPath: expected.path,
                name: rowName(chosen[0]), selectedPaths: chosen.map(urlEvidence),
                regularFile: values.isRegularFile == true, symbolicLink: values.isSymbolicLink == true) else {
            try refuseFocusScope("Cannot prove the selected file's exact absolute path. No upload sent.")
        }
        let button = try unique(id: "OKButton", role: "AXButton")
        _ = try checkWrite(button, transaction: transaction)
        guard (attr(button, kAXEnabledAttribute) as? NSNumber)?.boolValue == true,
              axActions(button).contains("AXPress"),
              CFEqual(try fileContents(), outline) else {
            try refuseFocusScope("Selection changed or confirmation is unavailable.")
        }
        let latestSelection = try selected(outline)
        let liveValues = try expected.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard ScopedFilePanelPolicy.matchesSelection(latestSelection, expected: chosen, equal: CFEqual),
              let current = latestSelection.first, owns(current),
              ScopedFilePanelPolicy.permitsConfirmation(expectedPath: expected.path,
                name: rowName(current), selectedPaths: latestSelection.map(urlEvidence),
                regularFile: liveValues.isRegularFile == true, symbolicLink: liveValues.isSymbolicLink == true),
              (attr(button, kAXEnabledAttribute) as? NSNumber)?.boolValue == true,
              axActions(button).contains("AXPress") else {
            try refuseFocusScope("Selection or exact regular file changed before confirmation.")
        }
        let activity = try transaction.check()
        let result = try deadlineAXPerform(button, kAXPressAction as CFString)
        guard result == .success else { try fail("Panel confirmation failed: \(result.rawValue)", code: 5) }
        for _ in 0..<30 {
            if try panelWasDetached() {
                return ["verified": true, "panelClosed": true, "file": expected.path,
                        "action": "AXPress", "uploadVerified": false, "acceptanceVerified": false, "scopedActivity": activity,
                        "reason": "Confirmation dispatched and original sheet detached; verify the receiving application's exact file result independently."]
            }
            sleepMs(100)
        }
        try fail("Confirmation dispatched but panel closure not verified.", code: 5)
    }
}

func scopedFilePanel(target: BGTarget, session: LockInfo, location: String?,
                     filename: String?, selectPath: String?, rowSelectPath: String?, expandPath: String?, cancel: Bool,
                     confirmPath: String?, openPath: String?) throws -> [String: Any] {
    for label in [location, filename, selectPath, rowSelectPath, expandPath, confirmPath, openPath].compactMap({ $0 }) {
        guard !label.isEmpty, label.utf8.count <= 4096,
              !label.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
            try fail("Invalid file-panel argument.", code: 4)
        }
    }
    let panel = try ScopedFilePanel.resolve(target, session)
    if let location { return try panel.navigate(location) }
    if let filename { return try panel.selectFile(filename) }
    if let selectPath {
        guard selectPath.hasPrefix("/") else { try fail("Expected an absolute path.", code: 4) }
        let expected = URL(fileURLWithPath: selectPath).standardizedFileURL
        return try panel.selectFile(expected.lastPathComponent, absolutePath: expected.path)
    }
    if let rowSelectPath {
        guard rowSelectPath.hasPrefix("/") else { try fail("Expected an absolute path.", code: 4) }
        let expected = URL(fileURLWithPath: rowSelectPath).standardizedFileURL
        return try panel.selectFile(expected.lastPathComponent, absolutePath: expected.path, useRowSelection: true)
    }
    if let expandPath { return try panel.expandDirectory(expandPath) }
    if cancel { return try panel.cancel() }
    if let confirmPath { return try panel.confirm(path: confirmPath) }
    if let openPath { return try panel.openFile(path: openPath) }
    return try panel.inspect()
}
