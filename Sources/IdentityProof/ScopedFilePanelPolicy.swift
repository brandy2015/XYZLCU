import Foundation

/// Deterministic requirements for an attached file panel and final file path.
public enum ScopedFilePanelPolicy {
    public static func permitsSheet(count: Int, correctIdentifier: Bool,
                                    sameProcess: Bool, directParent: Bool,
                                    distinctWindow: Bool, visibleOwnedWindow: Bool) -> Bool {
        count == 1 && correctIdentifier && sameProcess && directParent &&
        distinctWindow && visibleOwnedWindow
    }

    public enum ContentMode: Equatable {
        case outline, singleColumn, unsupported
    }

    public static func contentMode(listViewCount: Int, columnViewCount: Int,
                                   columnListCount: Int) -> ContentMode {
        if listViewCount == 1 && columnViewCount == 0 && columnListCount == 0 { return .outline }
        if listViewCount == 0 && columnViewCount == 1 && columnListCount == 1 { return .singleColumn }
        return .unsupported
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
}
