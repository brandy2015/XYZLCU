import AppKit
import ScreenCaptureKit

func isWindowCaptureDenial(_ error: Error) -> Bool {
    var current: NSError? = error as NSError
    for _ in 0..<4 {
        guard let value = current else { break }
        if value.domain == SCStreamErrorDomain && value.code == SCStreamError.Code.userDeclined.rawValue { return true }
        current = value.userInfo[NSUnderlyingErrorKey] as? NSError
    }
    return false
}

func windowCaptureDenial() -> XErr {
    let host = responsibleProcessInfo()["name"] as? String ?? "当前宿主"
    let hint = MacPermission.screenRecording.settingsGuidance(host: host)
    return XErr(msg: "ScreenCaptureKit 拒绝了窗口捕获，系统预检通过也不能证明可截图。\(hint) 可用辅助功能读取文字。",
                code: 2, hint: hint, policyCode: "WINDOW_CAPTURE_DENIED")
}

func windowCaptureReport(preflight: Bool, probe: Bool, previousDenial: Bool) throws -> [String: Any] {
    var report: [String: Any] = ["verified": false, "attempted": false,
                               "status": preflight ? (previousDenial ? "previouslyDenied" : "notTested") : "preflightDenied"]
    guard probe else { return report }
    guard let focus = commandFocusLock else { try refuseFocusScope("Window probe requires an explicit focus binding.") }
    try verifyFocusTarget(focus)
    try guardSessionScope(bundleId: focus.bundleId)
    guard let info = focusWindowInfo(focus) else { try refuseFocusScope("Window is no longer visible.") }
    report["windowId"] = Int(focus.windowId)
    guard preflight else { return report }
    let rect = cgBounds(info)
    let scale = min(1, 160 / max(1, rect.width, rect.height))
    let request = SCKCaptureRequest()
    try guardUnlocked()
    try checkCommandDeadline()
    report["attempted"] = true
    let captured = autoreleasepool {
        captureSCK(.window(focus.windowId, rect), scale: scale, request: request, freshProbe: true) != nil
    }
    try verifyFocusTarget(focus)
    try guardSessionScope(bundleId: focus.bundleId)
    try guardUnlocked()
    if request.denied { report["status"] = "denied" }
    else if request.timedOut { report["status"] = "timeout" }
    else if !request.checkPermission() { report["status"] = "permissionChanged" }
    else if captured {
        report["status"] = "verified"
        report["verified"] = true
    } else { report["status"] = "unavailable" }
    return report
}
