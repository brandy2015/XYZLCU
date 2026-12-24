import Foundation

/// Named concurrent lanes. The default lane (no `--lane`) keeps today's
/// single lock file. A named lane has its own focus/lock binding and visual
/// clone label. Two lanes cannot own the exact same window.
public enum LanePolicy {
    public static let schema = "xyzlcu-lane-v1"
    public static let defaultLane = "default"
    public static let maxNameLength = 24

    public enum Failure: String, Equatable, Error, Sendable {
        case invalidName = "LANE_INVALID_NAME"
        case windowBusy = "LANE_WINDOW_BUSY"
        case missingLane = "LANE_REQUIRED"
    }

    public struct Binding: Equatable, Sendable {
        public var lane: String
        public var pid: Int32
        public var windowId: UInt32
        public init(lane: String, pid: Int32, windowId: UInt32) {
            self.lane = lane
            self.pid = pid
            self.windowId = windowId
        }
    }

    public static func normalize(_ raw: String?) -> Result<String, Failure> {
        guard let raw else { return .success(defaultLane) }
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if name.isEmpty || name == defaultLane { return .success(defaultLane) }
        guard validName(name) else { return .failure(.invalidName) }
        return .success(name)
    }

    public static func validName(_ name: String) -> Bool {
        let bytes = Array(name.utf8)
        guard (1...maxNameLength).contains(bytes.count), let first = bytes.first,
              (97...122).contains(first) || (48...57).contains(first) else { return false }
        return bytes.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 95 }
    }

    public static func isDefault(_ lane: String) -> Bool {
        lane == defaultLane || lane.isEmpty
    }

    public static func lockRelativePath(lane: String) -> String {
        isDefault(lane) ? "lock.json" : "lanes/\(lane)/lock.json"
    }

    public static func cloneKey(base: String, lane: String) -> String {
        isDefault(lane) ? base : base + "#lane:" + lane
    }

    public static func cloneLabel(appLabel: String?, lane: String) -> String? {
        guard !isDefault(lane) else { return appLabel }
        if let appLabel, !appLabel.isEmpty { return appLabel + " · " + lane }
        return lane
    }

    /// Refuse when another lane already holds the same pid+window.
    public static func admit(lane: String, pid: Int32, windowId: UInt32,
                             existing: [Binding]) -> Result<Void, Failure> {
        guard validName(lane) || isDefault(lane) else { return .failure(.invalidName) }
        for binding in existing where binding.windowId == windowId && binding.pid == pid {
            if binding.lane != lane { return .failure(.windowBusy) }
        }
        return .success(())
    }

    public static func receipt(lane: String, pid: Int32?, windowId: UInt32?) -> [String: Any] {
        var object: [String: Any] = [
            "schema": schema,
            "lane": isDefault(lane) ? defaultLane : lane,
            "defaultLane": isDefault(lane),
        ]
        if let pid { object["pid"] = Int(pid) }
        if let windowId { object["windowId"] = Int(windowId) }
        return object
    }
}
