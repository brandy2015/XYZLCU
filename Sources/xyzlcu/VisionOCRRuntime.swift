import AppKit
import CoreGraphics
import Foundation
import ImageIO
#if canImport(Vision)
import Vision
#endif
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// macOS Vision OCR. Full screenshots stay on-device; results are text blocks
/// with confidence plus window-relative and global point boxes.

func executeOCRCommand() throws {
    let rawLang = option("--lang")
    let explicitLang = rawLang != nil
    let langs: [String]
    switch VisionOCRPolicy.parseLanguages(rawLang) {
    case .failure(let error): try failPolicy("ocr refused: \(error.rawValue)", code: 4, policy: error.rawValue)
    case .success(let value): langs = value
    }
    let region: VisionOCRPolicy.Region?
    switch VisionOCRPolicy.parseRegion(option("--region")) {
    case .failure(let error): try failPolicy("ocr refused: \(error.rawValue)", code: 4, policy: error.rawValue)
    case .success(let value): region = value
    }
    let minConfidence: Double
    switch VisionOCRPolicy.parseConfidence(option("--min-confidence")) {
    case .failure(let error): try failPolicy("ocr refused: \(error.rawValue)", code: 4, policy: error.rawValue)
    case .success(let value): minConfidence = value
    }
    let privateMode = flag("--private")
    let query = option("--query")
    let contains = flag("--contains")
    let windowTitle = option("--window-title") ?? option("--window")
    let windowIdRaw = option("--window-id")
    _ = option("--app")
    try rejectUnknownOptions("ocr")

    let windowIdHint = windowIdRaw.flatMap(Int.init) ?? args.first.flatMap(Int.init)
    let hasTarget = bgMode || commandTargetPid != nil || explicitGlobalApp != nil || windowIdHint != nil || readLock() != nil
    switch VisionOCRPolicy.admit(hasWindowTarget: hasTarget, privateMode: privateMode) {
    case .failure(let error): try failPolicy("ocr refused: \(error.rawValue)", code: 4, policy: error.rawValue)
    case .success: break
    }

    bgCaptureOnly = true
    bgAllowOffscreenAX = true
    // `--window-id N` alone identifies the window, as it does for `screenshot --private`:
    // resolve its owner pid so bgTarget does not demand --app/--pid or a lock.
    var ocrAppHint = explicitGlobalApp
    if ocrAppHint == nil, commandTargetPid == nil, !bgMode, commandFocusLock == nil, readLock() == nil,
       let wid = windowIdHint, wid > 0, let info = cgWindowInfo(CGWindowID(wid)),
       let owner = info[kCGWindowOwnerPID as String] as? Int, owner > 0 {
        ocrAppHint = "pid:\(owner)"
    }
    let t = try bgTarget(appHint: ocrAppHint, titleHint: windowTitle, windowIdHint: windowIdHint)
    try guardSessionScope(bundleId: t.app?.bundleIdentifier)
    let blocks = try withBackgroundWindowRestore(t) {
        try recognizeWindowText(t, languages: langs, region: region, minConfidence: minConfidence, privateMode: privateMode, explicitLanguages: explicitLang)
    }
    if let query, !query.isEmpty {
        switch VisionOCRPolicy.lookup(blocks, query: query, contains: contains, minConfidence: minConfidence) {
        case .failure(let error): try failPolicy("ocr found no matching text", code: 4, policy: error.rawValue)
        case .success(let hits):
            var receipt = VisionOCRPolicy.receipt(blocks: hits, languages: langs, privateMode: privateMode, region: region)
            receipt["query"] = query
            receipt["contains"] = contains
            receipt["pid"] = Int(t.pid)
            receipt["windowId"] = Int(t.windowId)
            out(receipt)
            return
        }
    }
    var receipt = VisionOCRPolicy.receipt(blocks: blocks, languages: langs, privateMode: privateMode, region: region)
    receipt["pid"] = Int(t.pid)
    receipt["windowId"] = Int(t.windowId)
    receipt["app"] = t.appName
    out(receipt)
}

func ocrFallbackHit(query: String, contains: Bool, appHint: String? = nil) throws -> (VisionOCRPolicy.Block, BGTarget) {
    bgCaptureOnly = true
    bgAllowOffscreenAX = true
    let t = try bgTarget(appHint: appHint ?? explicitGlobalApp)
    let blocks = try withBackgroundWindowRestore(t) {
        try recognizeWindowText(t, languages: VisionOCRPolicy.defaultLanguages, region: nil,
                                minConfidence: VisionOCRPolicy.defaultMinConfidence, privateMode: true)
    }
    switch VisionOCRPolicy.uniqueHit(blocks, query: query, contains: contains,
                                     minConfidence: VisionOCRPolicy.defaultMinConfidence) {
    case .failure(let error):
        try failPolicy("OCR fallback refused: \(error.rawValue)", code: 4, policy: error.rawValue)
    case .success(let hit):
        return (hit, t)
    }
}

func recognizeWindowText(_ t: BGTarget, languages: [String], region: VisionOCRPolicy.Region?,
                         minConfidence: Double, privateMode: Bool, explicitLanguages: Bool = false) throws -> [VisionOCRPolicy.Block] {
#if canImport(Vision)
    if #available(macOS 13.0, *) {
        let (image, rect) = try captureWindowImageForOCR(t, privateMode: privateMode)
        var cgImage = image
        var origin = rect
        var contentWidth = Double(image.width), contentHeight = Double(image.height)
        if let region {
            let crop = CGRect(x: region.x * CGFloat(image.width) / max(t.frame.width, 1),
                              y: region.y * CGFloat(image.height) / max(t.frame.height, 1),
                              width: region.w * CGFloat(image.width) / max(t.frame.width, 1),
                              height: region.h * CGFloat(image.height) / max(t.frame.height, 1))
            if let cut = image.cropping(to: crop) {
                cgImage = cut
                origin = CGRect(x: rect.minX + region.x, y: rect.minY + region.y, width: region.w, height: region.h)
            }
        }
        let pps = OCRCapturePolicy.pixelsPerPoint(imageWidth: Double(cgImage.width),
                                                  windowWidth: Double(max(origin.width, 1)))
        if let scaled = ocrUpscaleImage(cgImage, factor: OCRCapturePolicy.upscaleFactor(pixelsPerPoint: pps)) {
            cgImage = scaled
        }
        contentWidth = Double(cgImage.width)
        contentHeight = Double(cgImage.height)
        let pad = region != nil ? OCRCapturePolicy.padPixels : 0
        if pad > 0, let padded = ocrPadImage(cgImage, pad: pad) { cgImage = padded }
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        let ocr = VNRecognizeTextRequest()
        ocr.recognitionLevel = .accurate
        ocr.usesLanguageCorrection = true
        ocr.automaticallyDetectsLanguage = true
        if explicitLanguages { ocr.recognitionLanguages = languages }
        try handler.perform([ocr])
        let observations = ocr.results ?? []
        var blocks: [VisionOCRPolicy.Block] = []
        let imageW = Double(cgImage.width), imageH = Double(cgImage.height)
        for observation in observations.prefix(VisionOCRPolicy.maxBlocks) {
            guard let candidate = observation.topCandidates(1).first else { continue }
            let box = observation.boundingBox
            let unpadded = OCRCapturePolicy.unpadNormalized(
                x: Double(box.origin.x), y: Double(box.origin.y),
                w: Double(box.size.width), h: Double(box.size.height),
                imageWidth: imageW, imageHeight: imageH, pad: Double(pad)
            ) ?? (Double(box.origin.x), Double(box.origin.y), Double(box.size.width), Double(box.size.height))
            guard let converted = VisionOCRPolicy.boxes(
                normalizedX: unpadded.0, normalizedY: unpadded.1,
                normalizedW: unpadded.2, normalizedH: unpadded.3,
                imageWidth: contentWidth, imageHeight: contentHeight,
                windowOriginX: Double(origin.minX), windowOriginY: Double(origin.minY),
                windowWidth: Double(origin.width), windowHeight: Double(origin.height)
            ) else { continue }
            let confidence = Double(candidate.confidence)
            if confidence + 1e-9 < minConfidence { continue }
            blocks.append(.init(text: candidate.string, confidence: confidence,
                                window: converted.window, global: converted.global))
        }
        return blocks
    }
#endif
    try failPolicy("Apple Vision OCR is unavailable on this platform", code: 4,
                   policy: VisionOCRPolicy.Failure.visionUnavailable.rawValue)
}
