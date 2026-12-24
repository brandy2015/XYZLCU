import Foundation

/// Capture visibility of XYZLCU display-only overlays (cursor clones, keyboard
/// clones, target marks, focus border). Default is excluded from screenshots so
/// vision models never see agent chrome. Debug screenshots can opt in.
public enum OverlayCapturePolicy {
    public static let schema = "xyzlcu-overlay-capture-v1"

    /// `XYZLCU_OVERLAY_IN_CAPTURE=1` (also true/on/yes) makes overlays visible
    /// in screenshots. Missing, empty, or any other value keeps them hidden.
    public static func includeInCapture(_ value: String?) -> Bool {
        guard let raw = value?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !raw.isEmpty else {
            return false
        }
        return ["1", "true", "on", "yes"].contains(raw)
    }

    /// AppKit `NSWindow.SharingType` token. `.none` is the public equivalent of
    /// content protection used by capture-invisible overlays.
    public static func sharingTypeName(includeInCapture: Bool) -> String {
        includeInCapture ? "readOnly" : "none"
    }

    /// ScreenCaptureKit may still capture `sharingType = .none` windows.
    /// Display/region filters should exclude XYZLCU helper windows unless the
    /// debug capture flag is set. Window-only filters already omit other PIDs.
    public static func excludeHelperWindowsFromDisplayCapture(includeInCapture: Bool) -> Bool {
        !includeInCapture
    }

    public static func receipt(includeInCapture: Bool) -> [String: Any] {
        [
            "schema": schema,
            "includeInCapture": includeInCapture,
            "sharingType": sharingTypeName(includeInCapture: includeInCapture),
            "overlays": ["cursor-clone", "keyboard-clone", "target-mark", "focus-border"],
        ]
    }
}
