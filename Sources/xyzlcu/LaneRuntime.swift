import AppKit
import CoreGraphics
import Darwin
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// Per-command lane binding. Default lane keeps `lock.json`. Named lanes
/// isolate focus/lock state and refuse two owners of the same window.
var activeLane: String = LanePolicy.defaultLane

func laneRootDirectory() -> String {
    (socketPath() as NSString).deletingLastPathComponent
}

func applyLane(from argv: [String]) throws -> [String] {
    var rest = argv
    var found: String? = nil
    let options = rest.prefix { $0 != "--" }
    if let i = options.firstIndex(of: "--lane") {
        guard i + 1 < options.endIndex else {
            throw XErr(msg: "--lane requires a name", code: 1, policyCode: "ARGUMENT_ERROR")
        }
        found = rest[i + 1]
        rest.removeSubrange(i...i + 1)
    } else if let env = ProcessInfo.processInfo.environment["XYZLCU_LANE"], !env.isEmpty {
        found = env
    }
    if let found {
        switch LanePolicy.normalize(found) {
        case .failure(let error):
            throw XErr(msg: "Invalid --lane name", code: 4, policyCode: error.rawValue)
        case .success(let lane):
            activeLane = lane
        }
    }
    if !LanePolicy.isDefault(activeLane) {
        let dir = laneRootDirectory() + "/lanes/" + activeLane
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
    }
    return rest
}

func resetLane() {
    activeLane = LanePolicy.defaultLane
}

func laneLockPath() -> String {
    laneRootDirectory() + "/" + LanePolicy.lockRelativePath(lane: activeLane)
}

func laneRegistryPath() -> String {
    laneRootDirectory() + "/lane-windows.json"
}

func loadLaneBindings() -> [LanePolicy.Binding] {
    guard let data = FileManager.default.contents(atPath: laneRegistryPath()),
          let rows = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { return [] }
    return rows.compactMap { row in
        guard let lane = row["lane"] as? String,
              let pid = row["pid"] as? Int,
              let window = row["windowId"] as? Int,
              pid > 0, window > 0 else { return nil }
        return LanePolicy.Binding(lane: lane, pid: Int32(pid), windowId: UInt32(window))
    }
}

func saveLaneBindings(_ bindings: [LanePolicy.Binding]) {
    let rows: [[String: Any]] = bindings.map {
        ["lane": $0.lane, "pid": Int($0.pid), "windowId": Int($0.windowId)]
    }
    guard let data = try? JSONSerialization.data(withJSONObject: rows, options: [.sortedKeys]) else { return }
    try? data.write(to: URL(fileURLWithPath: laneRegistryPath()), options: .atomic)
    chmod(laneRegistryPath(), 0o600)
}

func admitLaneWindow(pid: pid_t, windowId: CGWindowID) throws {
    var existing = loadLaneBindings().filter { binding in
        let path = laneRootDirectory() + "/" + LanePolicy.lockRelativePath(lane: binding.lane)
        return FileManager.default.fileExists(atPath: path)
    }
    existing.removeAll { $0.lane == activeLane }
    switch LanePolicy.admit(lane: activeLane, pid: pid, windowId: windowId, existing: existing) {
    case .failure(let error):
        throw XErr(msg: "Window \(windowId) is already bound to another lane", code: 6, policyCode: error.rawValue)
    case .success:
        existing.append(.init(lane: activeLane, pid: pid, windowId: windowId))
        saveLaneBindings(existing)
    }
}

func releaseLaneWindow() {
    let remaining = loadLaneBindings().filter { $0.lane != activeLane }
    saveLaneBindings(remaining)
}

func laneDecorateClone(_ identity: CursorHighlightPolicy.CloneIdentity) -> CursorHighlightPolicy.CloneIdentity {
    guard !LanePolicy.isDefault(activeLane) else { return identity }
    let key = LanePolicy.cloneKey(base: identity.cloneKey, lane: activeLane)
    let label = LanePolicy.cloneLabel(appLabel: identity.appLabel, lane: activeLane)
    return CursorHighlightPolicy.CloneIdentity(cloneKey: key, appLabel: label,
                                               colorIndex: CursorHighlightPolicy.deterministicColorIndex(for: key))
}
