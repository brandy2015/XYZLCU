import AppKit
import CoreGraphics
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

func ocrPadImage(_ image: CGImage, pad: Int) -> CGImage? {
    guard pad > 0 else { return image }
    let width = image.width + pad * 2
    let height = image.height + pad * 2
    guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                              bytesPerRow: 0, space: image.colorSpace ?? CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    ctx.setFillColor(CGColor(gray: 1, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    ctx.interpolationQuality = .none
    ctx.draw(image, in: CGRect(x: pad, y: pad, width: image.width, height: image.height))
    return ctx.makeImage()
}

func ocrUpscaleImage(_ image: CGImage, factor: Double) -> CGImage? {
    guard factor > 1.01 else { return image }
    let width = max(1, Int((Double(image.width) * factor).rounded()))
    let height = max(1, Int((Double(image.height) * factor).rounded()))
    guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                              bytesPerRow: 0, space: image.colorSpace ?? CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    ctx.interpolationQuality = .high
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    return ctx.makeImage()
}

var ocrForceFreshCapture = false

func captureWindowImageForOCR(_ t: BGTarget, privateMode: Bool, pinWindow: Bool = false) throws -> (CGImage, CGRect) {
    let plan = OCRCapturePolicy.plan(privateMode: privateMode, backingScale: 2)
    let request = SCKCaptureRequest(expectedWindowPID: pinWindow ? t.pid : nil)
    try request.requireCapturePermission()
    ocrForceFreshCapture = true
    defer { ocrForceFreshCapture = false }
    guard let (image, rect) = captureSCK(.window(t.windowId, t.frame), scale: plan.captureScale, request: request) else {
        try request.requireCapturePermission()
        let reason: String
        if let phase = request.timeoutPhase { reason = "\(phase.rawValue) timeout" }
        else if let code = request.providerCode { reason = "provider code \(code)" }
        else if request.errorMessage == "Target window is not available to ScreenCaptureKit" { reason = "window unavailable" }
        else if request.errorMessage == "Window ownership or geometry changed" { reason = "window changed" }
        else { reason = "missing capture" }
        try failPolicy("Window capture for OCR failed (\(reason)). No display crop was used.", code: 2,
                       policy: "OCR_CAPTURE_FAILED")
    }
    try request.requireCapturePermission()
    _ = plan
    return (image, rect)
}
