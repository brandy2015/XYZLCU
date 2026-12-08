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

    static func resolve(_ target: BGTarget, _ session: LockInfo) throws -> Self {
        try verifyFocusTarget(session)
        guard let root = target.axWin, axWindowId(root) == target.windowId else {
            try refuseFocusScope("Bind the original document window, not the transient panel.")
        }
        let sheets = children(root).filter { str($0, kAXRoleAttribute) == "AXSheet" }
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

    func rowName(_ row: AXUIElement) -> String? {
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

    func selected(_ outline: AXUIElement) -> [AXUIElement] {
        (attr(outline, "AXSelectedRows") as? [AXUIElement]) ?? []
    }

    func selectRow(_ outline: AXUIElement, _ row: AXUIElement,
                   transaction: ScopedAXTransaction, expectedLocation: String,
                   expectedSelection: [AXUIElement]) throws -> String {
        _ = try checkWrite(outline, transaction: transaction)
        let currentSelection = selected(outline)
        guard try location() == expectedLocation,
              currentSelection.count == expectedSelection.count,
              zip(currentSelection, expectedSelection).allSatisfy({ CFEqual($0.0, $0.1) }) else {
            try refuseFocusScope("Panel location or selection changed before mutation.")
        }
        guard owns(row), try rows(outline).contains(where: { CFEqual($0, row) }) else {
            try refuseFocusScope("Row is not a proven member of the current outline.")
        }
        let activity = try transaction.check()
        let result = try deadlineAXSet(outline, "AXSelectedRows" as CFString, [row] as CFArray)
        guard result == .success else { try fail("AXSelectedRows failed: \(result.rawValue)", code: 5) }
        return activity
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
        var paths = Set<String>()
        for candidate in candidates where owns(candidate) {
            for key in ["AXURL", "AXDocument"] {
                guard let raw = attr(candidate, key) else { continue }
                if let url = raw as? URL, url.isFileURL {
                    paths.insert(url.standardizedFileURL.path)
                } else if let value = raw as? String, let url = URL(string: value), url.isFileURL {
                    paths.insert(url.standardizedFileURL.path)
                }
            }
        }
        return paths.count == 1 ? paths.first : nil
    }

    func inspect() throws -> [String: Any] {
        if let browser = try columnBrowser() { return try inspectColumns(browser) }
        let outline = try outlines(sidebar: false)
        let chosen = selected(outline)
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
                "location": try location(), "selectedNames": names,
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
        let selection = selected(outline)
        let row = try exactRow(outline, name)
        let activity = try selectRow(outline, row, transaction: transaction,
                                     expectedLocation: before, expectedSelection: selection)
        for _ in 0..<30 {
            let current = try live()
            if try current.location() == name {
                return ["verified": true, "panelWindowId": Int(sheetID), "location": name, "action": "AXSelectedRows", "scopedActivity": activity]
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
        let outline = try outlines(sidebar: false)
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
        if let browser = try columnBrowser() {
            guard let absolutePath, !useRowSelection else {
                try refuseFocusScope("ColumnView requires --select-path with explicit provider path proof.")
            }
            return try selectColumnFile(browser, path: absolutePath)
        }
        let transaction = try ScopedAXTransaction(target: target, session: session, additionalWindows: [sheetID])
        let outline = try outlines(sidebar: false)
        let before = try location()
        let selection = selected(outline)
        let row = try absolutePath.map { try exactPathRow(outline, $0) } ?? exactRow(outline, name)
        let activity: String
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
            let current = selected(outline)
            guard try location() == before, current.count == selection.count,
                  zip(current, selection).allSatisfy({ CFEqual($0.0, $0.1) }),
                  urlEvidence(row) == absolutePath else {
                try refuseFocusScope("File selection changed before row selection.")
            }
            activity = try transaction.check()
            let status = try deadlineAXSet(row, kAXSelectedAttribute as CFString, kCFBooleanTrue)
            guard status == .success else { try fail("AXSelected failed: \(status.rawValue)", code: 5) }
        } else {
            activity = try selectRow(outline, row, transaction: transaction,
                                     expectedLocation: before, expectedSelection: selection)
        }
        for _ in 0..<30 {
            let current = try live()
            guard try current.location() == before else {
                try refuseFocusScope("Directory changed during selection.")
            }
            let currentOutline = try current.outlines(sidebar: false)
            let chosen = current.selected(currentOutline)
            if chosen.count == 1, current.rowName(chosen[0]) == name, current.owns(chosen[0]),
               absolutePath == nil || current.urlEvidence(chosen[0]) == absolutePath {
                var result = try current.inspect()
                result["action"] = useRowSelection ? "AXSelected" : "AXSelectedRows"
                result["scopedActivity"] = activity
                // Selection is not an upload. Do not press OK automatically.
                return result
            }
            sleepMs(100)
        }
        try fail("File selection dispatched but exact row readback failed.", code: 5)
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
            try verifyFocusTarget(session)
            if let root = target.axWin, !children(root).contains(where: { CFEqual($0, sheet) }) {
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
        if let browser = try columnBrowser() {
            return try confirmColumnFile(browser, expected: expected, transaction: transaction)
        }
        let outline = try outlines(sidebar: false)
        let chosen = selected(outline)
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
              selected(outline).count == 1,
              selected(outline).first.map({ CFEqual($0, chosen[0]) }) == true,
              urlEvidence(chosen[0]) == expected.path else {
            try refuseFocusScope("Selection changed or confirmation is unavailable.")
        }
        let activity = try transaction.check()
        let result = try deadlineAXPerform(button, kAXPressAction as CFString)
        guard result == .success else { try fail("Panel confirmation failed: \(result.rawValue)", code: 5) }
        for _ in 0..<30 {
            try verifyFocusTarget(session)
            if let root = target.axWin, !children(root).contains(where: { CFEqual($0, sheet) }) {
                return ["verified": true, "panelClosed": true, "file": expected.path,
                        "action": "AXPress", "uploadVerified": false, "scopedActivity": activity,
                        "reason": "Panel accepted selection; verify the web application's upload result separately."]
            }
            sleepMs(100)
        }
        try fail("Confirmation dispatched but panel closure not verified.", code: 5)
    }
}

func scopedFilePanel(target: BGTarget, session: LockInfo, location: String?,
                     filename: String?, selectPath: String?, rowSelectPath: String?, expandPath: String?, cancel: Bool,
                     confirmPath: String?) throws -> [String: Any] {
    for label in [location, filename, selectPath, rowSelectPath, expandPath, confirmPath].compactMap({ $0 }) {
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
    return try panel.inspect()
}

// macOS OpenPanel column view exposes AXBrowser > AXList > AXGroup instead of
// an AXOutline/ListView. All writes below still require reciprocal ownership,
// complete bounded discovery, an exact provider file URL, and fresh readback.
private extension ScopedFilePanel {
    struct ColumnSelection {
        let list: AXUIElement
        let items: [AXUIElement]
        let chosen: [AXUIElement]
        let readable: Bool
        let writable: Bool
    }

    func columnBrowser() throws -> AXUIElement? {
        let all = try panelControls()
        let columns = all.filter {
            str($0, kAXRoleAttribute) == "AXBrowser" && str($0, "AXIdentifier") == "ColumnView"
        }
        if columns.isEmpty { return nil }
        guard columns.count == 1, let browser = columns.first, owns(browser),
              !all.contains(where: {
                  str($0, kAXRoleAttribute) == "AXOutline" && str($0, "AXIdentifier") == "ListView"
              }) else {
            try refuseFocusScope("Ambiguous panel file views.")
        }
        return browser
    }

    func columnName(_ item: AXUIElement) throws -> String? {
        guard owns(item), str(item, kAXRoleAttribute) == "AXGroup" else { return nil }
        let children = try boundedLegacyAttribute(item, kAXChildrenAttribute, remaining: 64, width: 64,
                                                  operation: "Column item name")
        let names = children.filter {
            owns($0) && ["AXTextField", "AXStaticText"].contains(str($0, kAXRoleAttribute) ?? "")
        }.compactMap(axStringValue)
        return names.count == 1 ? names.first : nil
    }

    func columnPath(_ item: AXUIElement) throws -> String? {
        guard owns(item) else { return nil }
        let direct = try boundedLegacyAttribute(item, kAXChildrenAttribute, remaining: 64, width: 64,
                                                operation: "Column item path")
        var paths = Set<String>()
        for node in [item] + direct where owns(node) {
            for key in ["AXURL", "AXDocument"] {
                guard let raw = attr(node, key) else { continue }
                let url = (raw as? URL) ?? (raw as? String).flatMap { URL(string: $0) }
                if let url, url.isFileURL { paths.insert(url.standardizedFileURL.path) }
            }
        }
        return paths.count == 1 ? paths.first : nil
    }

    func columns(_ browser: AXUIElement) throws -> [ColumnSelection] {
        let lists = try nodes(from: browser, limit: 1024, stopAt: ["AXList", "AXOutline", "AXTable"]).filter { str($0, kAXRoleAttribute) == "AXList" }
        guard !lists.isEmpty, lists.count <= 64, lists.allSatisfy({ owns($0) }) else {
            try refuseFocusScope("Column lists are unavailable or ownership is ambiguous.")
        }
        return try lists.map { list in
            let items = try boundedLegacyAttribute(list, kAXChildrenAttribute, remaining: 4096, width: 4096,
                                                    operation: "Column list")
                .filter { str($0, kAXRoleAttribute) == "AXGroup" }
            // Unsupported selection readback is NOT proof of an empty selection.
            // Inspection can report that limitation; selection and acceptance fail closed.
            var selectedCount: CFIndex = 0
            let readStatus = AXUIElementGetAttributeValueCount(list, kAXSelectedChildrenAttribute as CFString, &selectedCount)
            let readable = readStatus == .success
            guard readable || [.attributeUnsupported, .noValue, .notImplemented].contains(readStatus) else {
                try fail("Column selection metadata unavailable; no complete selection proof.", code: 5)
            }
            let selected = readable ? try boundedLegacyAttribute(list, kAXSelectedChildrenAttribute, remaining: 4096, width: 4096,
                                                       operation: "Column selection") : []
            guard (!readable || selected.count == selectedCount), items.allSatisfy({ owns($0) }),
                  selected.allSatisfy({ item in owns(item) && items.contains(where: { CFEqual($0, item) }) }) else {
                try refuseFocusScope("Column selection is not a proven list member.")
            }
            return ColumnSelection(list: list, items: items, chosen: selected, readable: readable,
                                   writable: readable && axSettable(list, kAXSelectedChildrenAttribute))
        }
    }

    func inspectColumns(_ browser: AXUIElement) throws -> [String: Any] {
        let lists = try columns(browser)
        let button = try unique(id: "OKButton", role: "AXButton")
        let enabled = (attr(button, kAXEnabledAttribute) as? NSNumber)?.boolValue == true
        let selected = lists.flatMap(\.chosen)
        let paths = try selected.compactMap { try columnPath($0) }
        let files = paths.filter { path in
            guard let v = try? URL(fileURLWithPath: path).resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]) else { return false }
            return v.isRegularFile == true && v.isSymbolicLink != true
        }
        let allReadable = lists.allSatisfy(\.readable) && paths.count == selected.count
        let exactFile = files.count == 1 && allReadable &&
            ScopedFilePanelPolicy.permitsColumnSelection(expectedPath: files[0], selectedPaths: paths)
        let state = !allReadable ? "unprovenSelection" :
            exactFile ? ScopedFilePanelPolicy.selectionState(selectedCount: 1, pathCount: 1, confirmEnabled: enabled) :
            selected.isEmpty ? "empty" : files.isEmpty ? "noProvenSelectedFile" : "multipleOrUnprovenFiles"
        return ["verified": true, "panelWindowId": Int(sheetID), "viewMode": "column",
                "location": try location(), "columnCount": lists.count,
                "columns": try lists.map { c in
                    ["itemCount": c.items.count, "selectedCount": c.chosen.count,
                     "selectedChildrenReadable": c.readable, "selectedChildrenWritable": c.writable,
                     "providerPathSampleCount": min(16, c.items.count),
                     "providerPathCountInSample": try c.items.prefix(16).compactMap { try columnPath($0) }.count] as [String: Any]
                },
                "selectedNames": try selected.compactMap { try columnName($0) },
                "selectedPaths": exactFile ? files : [], "allSelectedColumnPaths": paths,
                "confirmEnabled": enabled, "selectionState": state]
    }

    func columnSelectionMatches(_ before: [ColumnSelection], _ after: [ColumnSelection]) -> Bool {
        before.count == after.count && zip(before, after).allSatisfy { a, b in
            a.readable && b.readable && CFEqual(a.list, b.list) && a.chosen.count == b.chosen.count &&
            zip(a.chosen, b.chosen).allSatisfy { CFEqual($0, $1) }
        }
    }

    func selectedPathProofs(_ lists: [ColumnSelection]) throws -> [String] {
        guard lists.allSatisfy(\.readable) else {
            try refuseFocusScope("Column selection readback is unavailable.")
        }
        return try lists.flatMap(\.chosen).map { item in
            guard let p = try columnPath(item) else {
                try refuseFocusScope("Selected column item lacks an exact provider file URL.")
            }
            return p
        }
    }

    func selectColumnFile(_ browser: AXUIElement, path: String) throws -> [String: Any] {
        let expected = URL(fileURLWithPath: path).standardizedFileURL
        let values = try expected.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard path.hasPrefix("/"), values.isRegularFile == true, values.isSymbolicLink != true else {
            try refuseFocusScope("Column selection requires a regular non-symlink file.")
        }
        let transaction = try ScopedAXTransaction(target: target, session: session, additionalWindows: [sheetID])
        let beforeLocation = try location()
        let before = try columns(browser)
        var matches: [(ColumnSelection, AXUIElement)] = []
        for column in before {
            for item in column.items {
                if try columnName(item) == expected.lastPathComponent, try columnPath(item) == expected.path {
                    matches.append((column, item))
                }
            }
        }
        guard before.allSatisfy(\.readable), matches.count == 1, let (column, item) = matches.first, column.writable else {
            try refuseFocusScope("ColumnView has no unique writable selection with the exact provider file URL.")
        }
        let others = before.filter { !CFEqual($0.list, column.list) }
        // --select-path explicitly replaces selection in the target list,
        // matching the existing outline route. Other columns must still
        // prove they select only strict ancestors of the expected file.
        guard ScopedFilePanelPolicy.permitsColumnAncestors(expectedPath: expected.path,
                                                         selectedPaths: try selectedPathProofs(others)) else {
            try refuseFocusScope("Other column selections are not proven ancestors of the requested file.")
        }
        _ = try checkWrite(column.list, transaction: transaction)
        guard try location() == beforeLocation, try columnPath(item) == expected.path,
              try columnSelectionMatches(before, columns(browser)) else {
            try refuseFocusScope("Column view changed before selection.")
        }
        let activity = try transaction.check()
        let status = try deadlineAXSet(column.list, kAXSelectedChildrenAttribute as CFString, [item] as CFArray)
        // Some providers return an AX error after applying this selection.
        // Do not replay it. Only report verified selection if the exact file
        // and all other selected paths are independently read back.
        for _ in 0..<30 {
            let current = try live()
            guard try current.location() == beforeLocation, let currentBrowser = try current.columnBrowser() else {
                try refuseFocusScope("Column location changed after selection.")
            }
            let after = try current.columns(currentBrowser)
            if try ScopedFilePanelPolicy.permitsColumnSelection(expectedPath: expected.path,
                         selectedPaths: current.selectedPathProofs(after)) {
                var result = try current.inspectColumns(currentBrowser)
                guard (result["selectedPaths"] as? [String]) == [expected.path] else {
                    try fail("Column selection changed during final readback.", code: 5)
                }
                result["action"] = "AXSelectedChildren"
                result["providerStatus"] = status.rawValue
                result["providerReturnedSuccess"] = status == .success
                result["scopedActivity"] = activity
                result["uploadVerified"] = false
                if status != .success {
                    result["reason"] = "AX provider returned an error, but exact selection was independently verified; no retry sent."
                }
                return result
            }
            sleepMs(100)
        }
        try fail("Column selection returned \(status.rawValue) without exact path readback; outcome uncertain, no retry sent.", code: 5)
    }

    func confirmColumnFile(_ browser: AXUIElement, expected: URL,
                           transaction: ScopedAXTransaction) throws -> [String: Any] {
        let before = try columns(browser)
        let selectedPaths = try selectedPathProofs(before)
        guard ScopedFilePanelPolicy.permitsColumnSelection(expectedPath: expected.path, selectedPaths: selectedPaths) else {
            try refuseFocusScope("Column selection cannot prove exactly one intended file plus ancestor directories.")
        }
        let button = try unique(id: "OKButton", role: "AXButton")
        _ = try checkWrite(button, transaction: transaction)
        guard (attr(button, kAXEnabledAttribute) as? NSNumber)?.boolValue == true,
              axActions(button).contains("AXPress"),
              try columnSelectionMatches(before, columns(browser)),
              try selectedPathProofs(columns(browser)) == selectedPaths else {
            try refuseFocusScope("Column selection changed or confirmation is unavailable.")
        }
        let activity = try transaction.check()
        let status = try deadlineAXPerform(button, kAXPressAction as CFString)
        guard status == .success else {
            try fail("Column confirmation returned \(status.rawValue); inspect before retrying.", code: 5)
        }
        for _ in 0..<30 {
            try verifyFocusTarget(session)
            if let root = target.axWin, !children(root).contains(where: { CFEqual($0, sheet) }) {
                return ["verified": true, "panelClosed": true, "file": expected.path, "action": "AXPress",
                        "uploadVerified": false, "scopedActivity": activity]
            }
            sleepMs(100)
        }
        try fail("Column confirmation dispatched but panel closure not verified.", code: 5)
    }
}
