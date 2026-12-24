import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// Deterministic requirements for an attached file panel and final file path.
public enum ScopedFilePanelPolicy {
    public static func permitsSheet(count: Int, correctIdentifier: Bool,
                                    sameProcess: Bool, directParent: Bool,
                                    distinctWindow: Bool, visibleOwnedWindow: Bool) -> Bool {
        count == 1 && correctIdentifier && sameProcess && directParent &&
        distinctWindow && visibleOwnedWindow
    }

    /// Required array evidence: unavailable reads and changing counts are
    /// never proof of empty selection or of an absent attached sheet.
    public static func completeSnapshot<Element>(declaredCount: Int?, elements: [Element]?,
                                                  finalCount: Int?, maximum: Int) -> [Element]? {
        guard let declaredCount, let elements, let finalCount,
              maximum >= 0, declaredCount >= 0, declaredCount <= maximum,
              declaredCount == elements.count, finalCount == declaredCount else { return nil }
        return elements
    }

    /// A single complete observation must match both cardinality and identity.
    /// Zip alone ignores a trailing newly selected element.
    public static func matchesSelection<Element>(_ actual: [Element], expected: [Element],
                                                  equal: (Element, Element) -> Bool) -> Bool {
        actual.count == expected.count && zip(actual, expected).allSatisfy { equal($0.0, $0.1) }
    }

    public enum ContentMode: Equatable {
        case outline, singleColumn, multipleColumns, unsupported
    }

    public static func contentMode(listViewCount: Int, columnViewCount: Int,
                                   columnListCount: Int) -> ContentMode {
        if listViewCount == 1 && columnViewCount == 0 && columnListCount == 0 { return .outline }
        if listViewCount == 0 && columnViewCount == 1 && columnListCount == 1 { return .singleColumn }
        if listViewCount == 0 && columnViewCount == 1 && columnListCount > 1 && columnListCount <= 64 { return .multipleColumns }
        return .unsupported
    }

    /// Resolve existing directory aliases (including macOS /var) for ancestor
    /// proof only. File selection and acceptance still compare the exact
    /// standardized provider file path and refuse a final symlink.
    public static func canonicalDirectory(_ path: String) -> String? {
        guard path.hasPrefix("/"), let resolved = realpath(path, nil) else { return nil }
        defer { free(resolved) }
        let canonical = String(cString: resolved)
        var directory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: canonical, isDirectory: &directory),
              directory.boolValue else { return nil }
        return canonical
    }

    /// Other columns must each select a different existing ancestor directory.
    /// The deepest must equal the candidate's independently observed parent.
    public static func ancestorDirectory(selected: [String?], excluding index: Int) -> String? {
        guard selected.count > 1, selected.count <= 64, selected.indices.contains(index) else { return nil }
        let others = selected.indices.filter { $0 != index }.compactMap { selected[$0] }
        guard others.count == selected.count - 1, Set(others).count == others.count,
              others.allSatisfy({ $0.hasPrefix("/") }) else { return nil }
        let ordered = others.sorted { $0.count < $1.count }
        guard zip(ordered, ordered.dropFirst()).allSatisfy({ pair in
            pair.1.hasPrefix(pair.0 == "/" ? "/" : pair.0 + "/") && pair.0 != pair.1
        }) else { return nil }
        return ordered.last
    }

    /// Resolve a provider file-reference URL through Foundation. Never infer
    /// a path from a displayed name. Refuse nonlocal or unresolved references.
    public static func providerFilePath(_ url: URL) -> String? {
        guard url.isFileURL, url.host == nil || url.host == "" || url.host == "localhost",
              let pathURL = (url as NSURL).filePathURL,
              pathURL.isFileURL else { return nil }
        let path = pathURL.standardizedFileURL.path
        guard path.hasPrefix("/"), !path.hasPrefix("/.file/id=") else { return nil }
        return path
    }

    /// Inspection status only; confirmation still independently proves the exact
    /// expected regular-file path, ownership, action and enabled state.
    public static func selectionState(selectedCount: Int, pathCount: Int,
                                      confirmEnabled: Bool) -> String {
        if selectedCount == 0 { return "empty" }
        if selectedCount != 1 { return "multiple" }
        if pathCount != 1 { return "unprovenPath" }
        return confirmEnabled ? "singlePathAndEnabled" : "singlePathButConfirmationDisabled"
    }

    public static func permitsConfirmation(expectedPath: String, name: String?,
                                           selectedPaths: [String?],
                                           regularFile: Bool, symbolicLink: Bool) -> Bool {
        guard expectedPath.hasPrefix("/"), regularFile, !symbolicLink,
              selectedPaths.count == 1,
              let selectedPath = selectedPaths[0],
              selectedPath.hasPrefix("/"),
              let name else { return false }
        let expected = URL(fileURLWithPath: expectedPath).standardizedFileURL
        let selected = URL(fileURLWithPath: selectedPath).standardizedFileURL
        return expected.path == selected.path && name == expected.lastPathComponent
    }
    /// Other column selections must be distinct, strict ancestor directories
    /// of the exact expected file; never infer from displayed names.
    public static func permitsColumnAncestors(expectedPath: String, selectedPaths: [String]) -> Bool {
        guard expectedPath.hasPrefix("/"), Set(selectedPaths).count == selectedPaths.count else { return false }
        let expected = URL(fileURLWithPath: expectedPath).standardizedFileURL.pathComponents
        return selectedPaths.allSatisfy { path in
            guard path.hasPrefix("/") else { return false }
            let url = URL(fileURLWithPath: path).standardizedFileURL
            let components = url.pathComponents
            guard components.count < expected.count,
                  Array(expected.prefix(components.count)) == components,
                  let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
                  values.isDirectory == true, values.isSymbolicLink != true else { return false }
            return true
        }
    }

    public static func permitsColumnSelection(expectedPath: String, selectedPaths: [String]) -> Bool {
        guard expectedPath.hasPrefix("/"), selectedPaths.filter({ $0 == expectedPath }).count == 1 else { return false }
        return permitsColumnAncestors(expectedPath: expectedPath,
                                     selectedPaths: selectedPaths.filter { $0 != expectedPath })
    }
}
