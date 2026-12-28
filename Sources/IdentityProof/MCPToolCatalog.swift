import Foundation

/// Names added for local plans, grounding, background strokes, and lanes.
/// Runtime MCP registration lives in the macOS core; this catalog keeps the
/// Linux unit tests aligned with the published tool list.
public enum MCPToolCatalog {
    public static let parityTools: [String] = [
        "run_plan", "locate", "locate_click", "drag", "stroke",
    ]

    public static let liveTools: [String] = [
        "live_stream_start", "live_stream_stop", "live_stream_status", "live_latest_frame", "checked_click",
    ]

    public static let readOnlyParityTools: Set<String> = ["locate"]
    public static let readOnlyObservationTools: Set<String> = ["observe", "verify_text"]
    public static let readOnlyLiveTools: Set<String> = [
        "live_stream_status", "live_latest_frame",
    ]

    public static func registers(_ name: String) -> Bool {
        parityTools.contains(name) || liveTools.contains(name) || readOnlyObservationTools.contains(name)
    }
}
