import Foundation

/// Single-app / single-window private capture. Unrelated windows must not be
/// substituted with a display crop when the window route fails.
public enum PrivateCapturePolicy {
    public static let schema = "xyzlcu-private-capture-v1"

    public enum Failure: String, Equatable, Error {
        case missingTarget = "PRIVATE_CAPTURE_REQUIRES_WINDOW"
        case displayRefused = "PRIVATE_CAPTURE_REFUSES_DISPLAY"
        case regionRefused = "PRIVATE_CAPTURE_REFUSES_REGION"
        case fallbackRefused = "PRIVATE_CAPTURE_REFUSES_DISPLAY_FALLBACK"
    }

    public static func admit(privateMode: Bool, hasWindowTarget: Bool, hasDisplay: Bool,
                             hasRegion: Bool, usedDisplayFallback: Bool) -> Result<[String: Any], Failure> {
        guard privateMode else {
            return .success(["schema": schema, "private": false])
        }
        if hasDisplay { return .failure(.displayRefused) }
        if hasRegion { return .failure(.regionRefused) }
        if !hasWindowTarget { return .failure(.missingTarget) }
        if usedDisplayFallback { return .failure(.fallbackRefused) }
        return .success([
            "schema": schema,
            "private": true,
            "unrelatedWindowsMasked": true,
            "route": "sck-window",
            "displayFallback": false,
        ])
    }
}
