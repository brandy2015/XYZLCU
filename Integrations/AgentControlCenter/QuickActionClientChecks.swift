import Foundation

/// Pure receipt fixtures. No app lookup, process launch or system permission is required.
@MainActor
func quickActionClientChecks() -> Bool {
    typealias Client = QuickActionClient
    typealias Row = [String: Any]
    guard let window = Client.Window(pid: 1, id: 1),
          let step = try? QuickActionPolicy.parse("Click Save").first else { return false }
    let lookup = Client.Request(core: "", window: window, step: step, review: nil, allowOCR: false)
    let ocr = Client.Request(core: "", window: window, step: step, review: nil, allowOCR: true)
    let list = Client.Request(core: "", window: window, step: QuickActionPolicy.listButtons, review: nil, allowOCR: true)
    func parse(_ request: Client.Request, _ base: Row, _ patch: Row = [:], status: Int32 = 0) -> Client.Reply? {
        guard let data = try? JSONSerialization.data(withJSONObject: base.merging(patch) { _, new in new }) else { return nil }
        return Client.parse(data, request: request, status: status)
    }
    let header: Row = ["ok": true, "schema": "xyzlcu-grounding-v1", "pid": 1, "windowId": 1, "source": "ax"]
    let hit = header.merging(["text": "Save", "role": "AXButton", "id": "", "confidence": 1, "enabled": true,
                              "global": ["x": -80, "y": 110], "window": ["x": 0, "y": 0, "w": 40, "h": 20, "cx": 20, "cy": 10],
                              "canPress": true, "match": String(repeating: "a", count: 64)]) { _, new in new }
    guard case .found(let result) = parse(lookup, hit), let review = result.review,
          result.rect == CGRect(x: -100, y: 100, width: 40, height: 20) else { return false }
    let press = Client.Request(core: "", window: window, step: step, review: review, allowOCR: true)
    let action = hit.merging(["window": "Fixture", "background": true, "clicked": true, "route": "ax-press",
                              "matchChecked": true, "verified": false, "effectVerified": false,
                              "globalEventsPosted": 0, "globalEventsCreated": 0]) { _, new in new }
    guard case .sent = parse(press, action),
          lookup.timeoutMs(nil) == 6_000, ocr.timeoutMs(nil) == 75_000, ocr.timeoutMs("250") == 250,
          press.timeoutMs(nil) == 6_000, list.timeoutMs(nil) == 6_000, !list.usesOCR,
          !Client.Request(core: "", window: window, step: list.step, review: review, allowOCR: false).consistent
    else { return false }
    let invalid: [Row] = [["ok": 1], ["pid": true], ["windowId": true], ["pid": 2], ["windowId": 2],
                          ["canPress": 1], ["match": "bad"], ["text": "Save As"], ["source": "ocr"],
                          ["global": ["x": true, "y": 1]], ["clicked": true, "matchChecked": 1]]
    for patch in invalid {
        guard case .unavailable = parse(lookup, hit, patch), case .uncertain = parse(press, action, patch)
        else { return false }
    }
    for patch: Row in [["clicked": 1], ["globalEventsPosted": false], ["route": "hid"], ["effectVerified": true]] {
        guard case .uncertain = parse(press, action, patch) else { return false }
    }
    var pixels = hit
    pixels["match"] = nil
    pixels["source"] = "ocr"
    pixels["role"] = ""
    pixels["canPress"] = false
    let buttons = header.merging(["buttonLabels": ["Save"], "resultLimitMayTruncate": false]) { _, new in new }
    guard case .found(let readOnly) = parse(ocr, pixels), readOnly.review == nil,
          case .unavailable = parse(lookup, pixels), case .buttons(["Save"]) = parse(list, buttons),
          case .buttons([]) = parse(list, buttons, ["buttonLabels": []]) else { return false }
    for patch: Row in [["source": "ocr"], ["match": review.match], ["buttonLabels": ["Save", "SAVE"]],
                       ["buttonLabels": ["--pid"]], ["buttonLabels": (0...8).map(String.init)],
                       ["resultLimitMayTruncate": 0]] {
        guard case .unavailable = parse(list, buttons, patch) else { return false }
    }
    let failure: Row = ["ok": false, "code": "COMMAND_DEADLINE_EXPIRED"]
    guard case .timeout = parse(ocr, failure, status: 75), case .uncertain = parse(press, failure, status: 75),
          case .refused("LOCATE_INCOMPLETE") = parse(lookup, failure, ["code": "LOCATE_INCOMPLETE"], status: 5),
          case .refused("QUICK_ACTION_STOPPED") = parse(press, failure, ["code": "QUICK_ACTION_STOPPED"], status: 6)
    else { return false }
    return true
}
