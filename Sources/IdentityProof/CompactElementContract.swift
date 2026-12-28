import Foundation

/// Compact `#N` references published by observe / ax --compact.
/// Indices are 1-based and stay valid only until the next numbering pass.
public struct CompactElementRef: Equatable, Hashable {
    public let index: Int
    public let generation: UUID?

    public init?(index: Int, generation: UUID? = nil) {
        guard index >= 1, index <= 10_000 else { return nil }
        self.index = index
        self.generation = generation
    }

    public var token: String {
        guard let generation else { return "#\(index)" }
        return "#\(index)@\(generation.uuidString.lowercased())"
    }

    /// Legacy numbers keep their spelling. A generation-bound ref must round-trip
    /// byte for byte, so stripping or mangling the suffix cannot select a slot.
    public static func parse(_ raw: String) -> CompactElementRef? {
        if let at = raw.firstIndex(of: "@") {
            guard (39...43).contains(raw.utf8.count),
                  raw.first == "#",
                  let index = Int(raw[raw.index(after: raw.startIndex)..<at]),
                  let generation = UUID(uuidString: String(raw[raw.index(after: at)...])),
                  let ref = CompactElementRef(index: index, generation: generation),
                  ref.token.utf8.elementsEqual(raw.utf8) else { return nil }
            return ref
        }
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("#") { text.removeFirst() }
        if text.hasPrefix("["), text.hasSuffix("]"), text.count >= 3 {
            text = String(text.dropFirst().dropLast())
        }
        guard !text.isEmpty, text.utf8.allSatisfy({ (48...57).contains($0) }),
              text == "0" || text.first != "0",
              let value = Int(text), String(value) == text else { return nil }
        return CompactElementRef(index: value)
    }
}

public struct CompactFrame: Equatable {
    public var x: Int
    public var y: Int
    public var w: Int
    public var h: Int

    public init(x: Int, y: Int, w: Int, h: Int) {
        self.x = x
        self.y = y
        self.w = w
        self.h = h
    }

    public var isUsable: Bool { w > 0 && h > 0 }

    public func drifted(from other: CompactFrame, tolerance: Int) -> Bool {
        abs(x - other.x) > tolerance || abs(y - other.y) > tolerance ||
            abs(w - other.w) > tolerance || abs(h - other.h) > tolerance
    }

    public var object: [String: Int] { ["x": x, "y": y, "w": w, "h": h] }
}

/// Point-in-time identity captured when a compact number is published.
/// Field values and document text are omitted so remote callers keep a small payload.
public struct CompactElementSnapshot: Equatable {
    public var ref: CompactElementRef
    public var role: String
    public var title: String
    public var enabled: Bool?
    public var focused: Bool?
    public var frame: CompactFrame?
    public var pid: Int
    public var windowID: Int?
    /// Never serialized. A guarded read compares the unshortened control
    /// metadata without storing its full text or using AXValue as a label.
    public var labelDigest: Data?

    public init(ref: CompactElementRef, role: String, title: String, enabled: Bool?, focused: Bool?,
                frame: CompactFrame?, pid: Int, windowID: Int?, labelDigest: Data? = nil) {
        self.ref = ref
        self.role = role
        self.title = title
        self.enabled = enabled
        self.focused = focused
        self.frame = frame
        self.pid = pid
        self.windowID = windowID
        self.labelDigest = labelDigest
    }

    public var object: [String: Any] {
        var result: [String: Any] = [
            "ref": ref.token,
            "role": role,
            "title": title,
            "pid": pid,
        ]
        if let enabled { result["enabled"] = enabled } else { result["enabled"] = NSNull() }
        if let focused { result["focused"] = focused } else { result["focused"] = NSNull() }
        if let frame { result["frame"] = frame.object }
        if let windowID { result["windowId"] = windowID }
        return result
    }
}

public enum CompactRecheckFailure: String, Equatable {
    case missing = "ELEMENT_MISSING"
    case roleChanged = "ELEMENT_ROLE_CHANGED"
    case boundsDrift = "ELEMENT_BOUNDS_DRIFT"
    case pidChanged = "ELEMENT_PID_CHANGED"
    case windowChanged = "ELEMENT_WINDOW_CHANGED"
    case disabled = "ELEMENT_DISABLED"
    case unknownEnabled = "ELEMENT_ENABLED_UNKNOWN"
    case generationChanged = "STALE_OBSERVATION"
    case labelChanged = "ELEMENT_LABEL_CHANGED"
}

public enum CompactElementContract {
    public static let boundsTolerance = 2
    public static let schema = "xyzlcu-compact-ref-v1"

    /// Re-verify identity immediately before a planned action. A truncated
    /// observation cannot prove uniqueness; this check only binds one numbered
    /// snapshot to the live node that currently occupies that slot.
    public static func recheck(planned: CompactElementSnapshot, live: CompactElementSnapshot?,
                               requireEnabled: Bool) -> CompactRecheckFailure? {
        guard let live else { return .missing }
        if live.ref.generation != planned.ref.generation { return .generationChanged }
        if live.pid != planned.pid { return .pidChanged }
        if let plannedWindow = planned.windowID, live.windowID != plannedWindow { return .windowChanged }
        if live.role != planned.role { return .roleChanged }
        if live.ref != planned.ref { return .missing }
        if planned.ref.generation != nil {
            guard planned.labelDigest != nil, live.labelDigest == planned.labelDigest else { return .labelChanged }
        }
        switch (planned.frame, live.frame) {
        case (nil, _), (_, nil):
            return .boundsDrift
        case let (plannedFrame?, liveFrame?):
            if !plannedFrame.isUsable || !liveFrame.isUsable { return .boundsDrift }
            if liveFrame.drifted(from: plannedFrame, tolerance: boundsTolerance) { return .boundsDrift }
        }
        if requireEnabled {
            guard let enabled = live.enabled else { return .unknownEnabled }
            if !enabled { return .disabled }
        }
        return nil
    }

    public static func observeEnvelope(pid: Int, window: String, windowID: Int?,
                                       elements: [CompactElementSnapshot],
                                       resourcePartial: Bool, truncated: Bool) -> [String: Any] {
        var result: [String: Any] = [
            "schema": schema,
            "pid": pid,
            "window": window,
            "resourcePartial": resourcePartial,
            "truncated": truncated,
            "elements": elements.map(\.object),
            "count": elements.count,
        ]
        if let windowID { result["windowId"] = windowID }
        return result
    }

    public static func actionReceipt(ref: CompactElementRef, action: String, planned: CompactElementSnapshot,
                                     recheck: CompactRecheckFailure?, dispatched: Bool,
                                     readback: [String: Any]?, verified: Bool?) -> [String: Any] {
        var result: [String: Any] = [
            "schema": schema,
            "ref": ref.token,
            "action": action,
            "target": planned.object,
            "rechecked": recheck == nil,
            "dispatched": dispatched,
        ]
        if let recheck { result["recheck"] = recheck.rawValue }
        if let readback { result["readback"] = readback }
        if let verified { result["verified"] = verified }
        return result
    }
}
