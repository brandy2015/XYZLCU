import Foundation

/// Names added for local plans, grounding, background strokes, and lanes.
/// Runtime MCP registration lives in the macOS core; this catalog keeps the
/// Linux unit tests aligned with the published tool list.
public enum MCPToolCatalog {
    public static let parityTools: [String] = [
        "run_plan", "locate", "locate_click", "drag", "stroke",
    ]

    public static let readOnlyParityTools: Set<String> = ["locate"]

    public static func registers(_ name: String) -> Bool {
        parityTools.contains(name)
    }
}
