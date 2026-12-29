import CryptoKit
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// One volatile baseline per serialized executor. No old titles, values, raw
/// summary lines, AX elements, screenshots or caller-supplied data are retained.
struct FocusedObservationBaseline {
    let scope: Data
    let token: String
    let lines: [Data]
    let elements: [Data]
    let generation: UUID?
    let limit: Int
    let profile: ObservationProfile
}

var lastObservationBaseline: FocusedObservationBaseline?

private func deltaDigest(_ data: Data) -> Data {
    Data(SHA256.hash(data: data))
}

private func deltaJSON(_ value: Any, pretty: Bool = false) throws -> Data {
    var flags: JSONSerialization.WritingOptions = [.sortedKeys, .withoutEscapingSlashes]
    if pretty { flags.insert(.prettyPrinted) }
    return try JSONSerialization.data(withJSONObject: value, options: flags)
}

func observationDeltaScope(focus: LockInfo, limit: Int, guarded: Bool,
                           profile: ObservationProfile) throws -> Data {
    guard let session = focus.focusSession, let birth = focus.processStart else {
        try refuseFocusScope("A focused observation needs a session and process identity.")
    }
    let fields = ["xyzlcu-observation-delta-v1", session, birth, String(focus.pid), String(focus.windowId),
                  activeLane, String(limit), guarded ? "guarded" : "numbered"] + profile.scopeFields
    return deltaDigest(try JSONEncoder().encode(fields))
}

private func currentBaseline(focus: LockInfo, limit: Int, title: String, profile: ObservationProfile,
                             lines: [String], elements: [CompactElementSnapshot],
                             rows: [[String: Any]]) throws -> FocusedObservationBaseline {
    let scope = try observationDeltaScope(focus: focus, limit: limit, guarded: axRefGeneration != nil,
                                          profile: profile)
    let lineHashes = lines.map { deltaDigest(Data($0.utf8)) }
    let elementHashes = try zip(elements, rows).map { element, projected in
        var row = projected
        // Ref generation changes on every pass. Compare the stable projection
        // and send the new, complete refs separately on every guarded patch.
        row["ref"] = element.ref.index
        if let labelDigest = element.labelDigest { row["labelDigest"] = labelDigest.base64EncodedString() }
        return deltaDigest(try deltaJSON(row))
    }
    var digest = SHA256()
    digest.update(data: scope)
    // Provider traversal counts can change while the returned window, lines
    // and controls are byte-identical. Keep visited as a diagnostic only.
    digest.update(data: deltaDigest(try JSONEncoder().encode([title, String(lines.count), String(elements.count)])))
    for value in lineHashes { digest.update(data: value) }
    for value in elementHashes { digest.update(data: value) }
    let token = digest.finalize().map { String(format: "%02x", $0) }.joined()
    return FocusedObservationBaseline(scope: scope, token: token, lines: lineHashes,
                                      elements: elementHashes, generation: axRefGeneration?.id,
                                      limit: limit, profile: profile)
}

/// The caller performs its usual final focus check before publishing. On a
/// publication error, publishFocusedRead restores the old baseline and slots.
func addObservationDelta(_ result: inout [String: Any], prior: String?, focus: LockInfo,
                         limit: Int, title: String, lines: [String], profile: ObservationProfile,
                         complete: Bool) throws {
    try checkCommandDeadline()
    result["unchanged"] = false
    let old = lastObservationBaseline
    lastObservationBaseline = nil
    guard complete, lines.count <= ObservationDelta.maximumRows, axRefSnapshots.count <= ObservationDelta.maximumRows,
          lines.allSatisfy({ !$0.utf8.contains(10) }), let rows = result["elements"] as? [[String: Any]],
          rows.count == axRefSnapshots.count else {
        result["delta"] = ["mode": "unavailable", "reason": "incomplete"]
        result["refsAvailable"] = false
        result["elements"] = axRefSnapshots.map { $0.object.filter { $0.key != "ref" } }
        resetCompactRefs(pid: 0)
        return
    }
    let current = try currentBaseline(focus: focus, limit: limit, title: title, profile: profile,
                                      lines: lines, elements: axRefSnapshots, rows: rows)
    lastObservationBaseline = current
    result["snapshot"] = current.token
    result["refsAvailable"] = !rows.isEmpty
    guard let prior, let old, old.scope == current.scope, old.token == prior else {
        result["delta"] = ["mode": "full", "reason": prior == nil ? "initial" : "baseline_unavailable"]
        return
    }

    result["delta"] = ["mode": "full", "reason": "patch_budget"]
    guard let lineHunks = ObservationDelta.hunks(from: old.lines, to: current.lines),
          let elementHunks = ObservationDelta.hunks(from: old.elements, to: current.elements),
          lineHunks.count + elementHunks.count <= ObservationDelta.maximumHunks else { return }
    let lineEdits = lineHunks.compactMap { $0.object(in: lines) }
    let elementEdits = elementHunks.compactMap { $0.object(in: rows) }
    guard lineEdits.count == lineHunks.count, elementEdits.count == elementHunks.count else { return }
    var patch: [String: Any] = [
        "mode": "patch", "base": prior, "lineCount": lines.count,
        "lines": lineEdits, "elements": elementEdits,
    ]
    if current.generation != nil { patch["refs"] = axRefSnapshots.map { $0.ref.token } }
    try checkCommandDeadline()
    let bytes = try deltaJSON(patch, pretty: true).count
    guard bytes <= ObservationDelta.maximumBytes else { return }
    // Compare the actual output encoding, including indentation. Only send a
    // patch when it saves space over a full response.
    var candidate = result
    candidate["unchanged"] = current.token == prior
    candidate["delta"] = patch
    candidate.removeValue(forKey: "summary")
    candidate.removeValue(forKey: "elements")
    if try ObservationDelta.fits(lineHunks: lineHunks.count, elementHunks: elementHunks.count,
                                 bytes: deltaJSON(candidate, pretty: true).count,
                                 fullBytes: deltaJSON(result, pretty: true).count) {
        result = candidate
    }
}
