import AppKit
import CoreGraphics
import Foundation
import ImageIO
#if canImport(Vision)
import Vision

private let visionBudget = OCRRecognitionBudget()
#endif
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// macOS Vision OCR. Full screenshots stay on-device; results are text blocks
/// with confidence plus window-relative and global point boxes.

/// Reject malformed filters before capture. A dropped query, region or
/// selector could otherwise return a much wider selection of text.
func ocrArgumentError(_ input: [String: Any]) -> String? {
    let flags = ["private", "contains", "join_lines", "fast", "one_shot", "background", "assert_no_contention",
                 "allow_foreground", "allow_global"]
    let strings = ["app", "region", "lang", "query", "lane"]
    let allowed = Set(flags + strings + ["window_id", "pid", "min_confidence"])
    guard Set(input.keys).isSubset(of: allowed), input["app"] == nil || input["pid"] == nil else {
        return "Unknown or conflicting ocr argument."
    }
    for key in flags where input[key] != nil {
        guard let value = input[key] as? NSNumber, CFGetTypeID(value) == CFBooleanGetTypeID() else {
            return "Invalid ocr boolean for \(key)."
        }
    }
    for key in strings where input[key] != nil {
        guard let value = input[key] as? String, !value.utf8.contains(0),
              !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return "Invalid ocr value for \(key)."
        }
    }
    for key in ["pid", "window_id"] where input[key] != nil {
        let maximum = key == "pid" ? Int(Int32.max) : Int(UInt32.max)
        guard let raw = input[key], MCPInputContract.integer(raw, in: 1...maximum) != nil else {
            return "Invalid ocr identifier."
        }
    }
    if let raw = input["min_confidence"] {
        guard let number = raw as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
              number.doubleValue.isFinite, (0...1).contains(number.doubleValue) else {
            return "Invalid ocr min_confidence. Supply a number from 0 to 1."
        }
    }
    return nil
}

func executeOCRCommand() throws {
    let rawLang = option("--lang")
    let explicitLang = rawLang != nil
    let fast = flag("--fast")
    if fast, let rawLang, !VisionOCRPolicy.validFastLanguageList(rawLang) {
        try failPolicy("ocr --fast requires 1 to 64 language tags, up to 2048 bytes.", code: 4,
                       policy: VisionOCRPolicy.Failure.invalidLanguage.rawValue)
    }
    let langs: [String]
    switch VisionOCRPolicy.parseLanguages(rawLang) {
    case .failure(let error): try failPolicy("ocr refused: \(error.rawValue)", code: 4, policy: error.rawValue)
    case .success(let value):
        if fast {
            guard explicitLang else {
                try failPolicy("ocr --fast needs an explicit --lang, for example en-US.", code: 4,
                               policy: "OCR_FAST_LANGUAGE_REQUIRED")
            }
            #if canImport(Vision)
            try checkCommandDeadline()
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .fast
            let supported: [String]
            do { supported = try request.supportedRecognitionLanguages() }
            catch {
                try failPolicy("Vision could not resolve supported fast recognition languages.", code: 5,
                               policy: "OCR_FAST_LANGUAGES_UNAVAILABLE")
            }
            try checkCommandDeadline()
            guard let resolved = VisionOCRPolicy.fastLanguages(requested: value, supported: supported) else {
                let available = supported.filter(VisionOCRPolicy.looksLikeLanguage).prefix(32).joined(separator: ", ")
                try failPolicy("Unsupported fast recognition language. Available on this Mac: \(available)",
                               code: 4, policy: "OCR_FAST_LANGUAGE_UNSUPPORTED")
            }
            langs = resolved
            #else
            try failPolicy("Apple Vision OCR is unavailable on this platform", code: 4,
                           policy: VisionOCRPolicy.Failure.visionUnavailable.rawValue)
            #endif
        } else { langs = value }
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
    let joinLines = flag("--join-lines")
    if (joinLines || fast) && (!VisionOCRPolicy.validLineQuery(query) || (contains && query == nil)) {
        try failPolicy("Use a single nonempty OCR query up to 4096 bytes. --contains needs --query.",
                       code: 4, policy: VisionOCRPolicy.LineFailure.invalidQuery.rawValue)
    }
    let windowTitle = option("--window-title") ?? option("--window")
    let windowIdRaw = option("--window-id")
    _ = option("--app")
    try rejectUnknownOptions("ocr")

    guard args.isEmpty || (args.count == 1 && windowIdRaw == nil), !unminimizeRestoreFlag else {
        try failPolicy("OCR expects one window selector and refuses window restoration.",
                       code: 4, policy: "ARGUMENT_ERROR")
    }
    let windowIdHint = try groundingWindowID(windowIdRaw ?? args.first)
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
    if ocrAppHint == nil, commandTargetPid == nil, commandFocusLock == nil, readLock() == nil,
       let wid = windowIdHint, wid > 0, let info = cgWindowInfo(CGWindowID(wid)),
       let owner = info[kCGWindowOwnerPID as String] as? Int, owner > 0 {
        ocrAppHint = "pid:\(owner)"
    }
    let t = try bgTarget(appHint: ocrAppHint, titleHint: windowTitle, windowIdHint: windowIdHint)
    try guardSessionScope(bundleId: t.app?.bundleIdentifier)
    let birth = joinLines || fast ? try groundingBirth(t) : nil
    try OneShotOCR.verifyWorkerTarget(t, birth: birth)
    if let birth { try verifyGroundingWindow(t, birth: birth, origin: t.frame) }
    var timings = [String: Int64]()
    let blocks = try withBackgroundWindowRestore(t) {
        // Preserve low-confidence boxes as separators. Never group a prefix.
        try recognizeWindowText(t, languages: langs, region: region, minConfidence: joinLines ? 0 : minConfidence,
                                privateMode: privateMode, explicitLanguages: explicitLang,
                                lineGrouping: joinLines, fast: fast, timing: { timings = $0 })
    }
    if let birth { try verifyGroundingWindow(t, birth: birth, origin: t.frame) }
    if joinLines, let birth {
        do {
            var receipt = try VisionOCRPolicy.lineReceipt(blocks: blocks, languages: langs,
                                                           privateMode: privateMode, region: region,
                                                           minConfidence: minConfidence, query: query, contains: contains)
            receipt["pid"] = Int(t.pid)
            receipt["windowId"] = Int(t.windowId)
            // Lets clients distinguish a shared capture process from the target app.
            receipt["captureExecutorPID"] = Int(getpid())
            if query == nil { receipt["app"] = t.appName }
            if fast { receipt["recognitionLevel"] = "fast" }
            if !timings.isEmpty { receipt["timingMs"] = timings }
            try verifyGroundingWindow(t, birth: birth, origin: t.frame)
            out(receipt)
            return
        } catch let error as VisionOCRPolicy.LineFailure {
            try failPolicy("Could not group a complete OCR sample. Refine the region.", code: 5, policy: error.rawValue)
        } catch VisionOCRPolicy.Failure.noMatch {
            try failPolicy("ocr found no matching line", code: 4, policy: VisionOCRPolicy.Failure.noMatch.rawValue)
        }
    }
    if let query, !query.isEmpty {
        switch VisionOCRPolicy.lookup(blocks, query: query, contains: contains, minConfidence: minConfidence) {
        case .failure(let error): try failPolicy("ocr found no matching text", code: 4, policy: error.rawValue)
        case .success(let hits):
            var receipt = VisionOCRPolicy.receipt(blocks: hits, languages: langs, privateMode: privateMode, region: region)
            receipt["query"] = query
            receipt["contains"] = contains
            if fast { receipt["recognitionLevel"] = "fast" }
            receipt["pid"] = Int(t.pid)
            receipt["windowId"] = Int(t.windowId)
            if !timings.isEmpty { receipt["timingMs"] = timings }
            out(receipt)
            return
        }
    }
    var receipt = VisionOCRPolicy.receipt(blocks: blocks, languages: langs, privateMode: privateMode, region: region)
    receipt["pid"] = Int(t.pid)
    receipt["windowId"] = Int(t.windowId)
    receipt["app"] = t.appName
    if fast { receipt["recognitionLevel"] = "fast" }
    if !timings.isEmpty { receipt["timingMs"] = timings }
    out(receipt)
}

func ocrFallbackHit(query: String, contains: Bool, appHint: String? = nil) throws -> (VisionOCRPolicy.Block, BGTarget) {
    bgCaptureOnly = true
    bgAllowOffscreenAX = true
    let t = try bgTarget(appHint: appHint ?? explicitGlobalApp)
    let blocks = try withBackgroundWindowRestore(t) {
        try recognizeWindowText(t, languages: VisionOCRPolicy.defaultLanguages, region: nil,
                                         minConfidence: VisionOCRPolicy.defaultMinConfidence, privateMode: true,
                                         requireComplete: true)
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
                         minConfidence: Double, privateMode: Bool, explicitLanguages: Bool = false,
                         requireComplete: Bool = false, lineGrouping: Bool = false, fast: Bool = false,
                         checkCancellation: (() throws -> Void)? = nil,
                         timing: (([String: Int64]) -> Void)? = nil) throws -> [VisionOCRPolicy.Block] {
#if canImport(Vision)
    if #available(macOS 13.0, *) {
        try checkCommandDeadline()
        let started = SocketExchangeBudget.monotonicMilliseconds()
        let (image, rect) = try captureWindowImageForOCR(t, privateMode: privateMode, pinWindow: lineGrouping || fast)
        let captured = SocketExchangeBudget.monotonicMilliseconds()
        try checkCommandDeadline()
        try checkCancellation?()
        var cgImage = image
        let origin = rect
        var sampleRegion: VisionOCRPolicy.Region?
        var contentWidth = Double(image.width), contentHeight = Double(image.height)
        if let region {
            guard region.fits(windowWidth: rect.width, windowHeight: rect.height) else {
                try failPolicy("OCR region outside captured window", code: 4,
                               policy: VisionOCRPolicy.Failure.invalidRegion.rawValue)
            }
            let scaleX = Double(image.width) / rect.width
            let scaleY = Double(image.height) / rect.height
            let crop = CGRect(x: region.x * scaleX, y: region.y * scaleY,
                              width: region.w * scaleX, height: region.h * scaleY).integral
                .intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
            guard !crop.isEmpty, let cut = image.cropping(to: crop) else {
                try failPolicy("OCR region crop failed", code: 4,
                               policy: VisionOCRPolicy.Failure.invalidRegion.rawValue)
            }
            cgImage = cut
            // Account for the actual integral pixel crop on fractional scales.
            let x = crop.minX / scaleX, y = crop.minY / scaleY
            sampleRegion = .init(x: x, y: y, w: min(rect.width - x, Double(cut.width) / scaleX),
                                 h: min(rect.height - y, Double(cut.height) / scaleY))
        }
        let pps = OCRCapturePolicy.pixelsPerPoint(imageWidth: Double(cgImage.width),
                                                  windowWidth: max(sampleRegion?.w ?? origin.width, 1))
        if let scaled = ocrUpscaleImage(cgImage, factor: OCRCapturePolicy.upscaleFactor(pixelsPerPoint: pps)) {
            cgImage = scaled
        }
        contentWidth = Double(cgImage.width)
        contentHeight = Double(cgImage.height)
        var pad = 0
        if region != nil, let padded = ocrPadImage(cgImage, pad: OCRCapturePolicy.padPixels) {
            cgImage = padded
            pad = OCRCapturePolicy.padPixels
        }
        try checkCommandDeadline()
        let prepared = SocketExchangeBudget.monotonicMilliseconds()
        guard let deadline = activeCommandDeadline else {
            try failPolicy("OCR requires a command deadline", code: 75, policy: "COMMAND_DEADLINE_EXPIRED")
        }
        do {
            let blocks: [VisionOCRPolicy.Block] = try visionBudget.run(
                deadline: deadline, now: { SocketExchangeBudget.monotonicMilliseconds() },
                checkCancellation: checkCancellation
            ) { [cgImage, origin, contentWidth, contentHeight, sampleRegion, pad] cancellation in
                try autoreleasepool {
                    try recognizeOCRImage(cgImage, origin: origin, region: sampleRegion, contentWidth: contentWidth,
                                          contentHeight: contentHeight, pad: pad,
                                          languages: explicitLanguages ? languages : nil,
                                          minConfidence: minConfidence, requireComplete: requireComplete,
                                          lineGrouping: lineGrouping, fast: fast,
                                          cancellation: cancellation)
                }
            }
            try checkCommandDeadline()
            if let timing, let started, let captured, let prepared, let finished = SocketExchangeBudget.monotonicMilliseconds() {
                timing(["capture": captured - started, "preparation": prepared - captured,
                        "recognition": finished - prepared])
            }
            return blocks
        } catch OCRRecognitionBudget.Failure.expired {
            try failPolicy("OCR recognition deadline expired. Cancellation is best effort.",
                           code: 75, policy: "COMMAND_DEADLINE_EXPIRED")
        } catch OCRRecognitionBudget.Failure.busy {
            try failPolicy("Previous OCR recognition still running", code: 75, policy: "OCR_RECOGNITION_BUSY")
        }
    }
#endif
    try failPolicy("Apple Vision OCR is unavailable on this platform", code: 4,
                   policy: VisionOCRPolicy.Failure.visionUnavailable.rawValue)
}

#if canImport(Vision)
@Sendable private func recognizeOCRImage(_ cgImage: CGImage, origin: CGRect, region: VisionOCRPolicy.Region?,
                                         contentWidth: Double, contentHeight: Double, pad: Int, languages: [String]?,
                                         minConfidence: Double, requireComplete: Bool, lineGrouping: Bool, fast: Bool,
                                         cancellation: OCRRecognitionBudget.Cancellation)
    throws -> [VisionOCRPolicy.Block] {
    let observations = try cancellation.recognize(cgImage, languages: languages, fast: fast)
    // Check the raw count before low-confidence blocks are discarded.
    if lineGrouping && observations.count > VisionOCRPolicy.maxBlocks {
        try failPolicy("Too many OCR blocks to group. Refine the region.", code: 5,
                       policy: VisionOCRPolicy.LineFailure.incomplete.rawValue)
    }
    if requireComplete && observations.count > VisionOCRPolicy.maxBlocks {
        try failPolicy("OCR sample exceeded its limit. Refine the target.", code: 5, policy: "LOCATE_INCOMPLETE")
    }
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
            windowWidth: Double(origin.width), windowHeight: Double(origin.height), region: region
        ) else { continue }
        let confidence = Double(candidate.confidence)
        if !lineGrouping && confidence + 1e-9 < minConfidence { continue }
        blocks.append(.init(text: candidate.string, confidence: confidence,
                            window: converted.window, global: converted.global))
    }
    if lineGrouping && observations.count != blocks.count {
        try failPolicy("A Vision observation is missing its candidate or box.", code: 5,
                       policy: VisionOCRPolicy.LineFailure.incomplete.rawValue)
    }
    return blocks
}
#endif
