import Foundation

/// Deterministic requirements for an attached file panel and final file path.
public enum ScopedFilePanelPolicy {
    public static func permitsSheet(count: Int, correctIdentifier: Bool,
                                    sameProcess: Bool, directParent: Bool,
                                    distinctWindow: Bool, visibleOwnedWindow: Bool) -> Bool {
        count == 1 && correctIdentifier && sameProcess && directParent &&
        distinctWindow && visibleOwnedWindow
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
