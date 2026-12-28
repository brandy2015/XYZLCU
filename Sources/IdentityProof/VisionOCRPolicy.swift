import Foundation

/// Pure Apple Vision OCR policy: language tags, region parsing, text matching,
/// and conversion of Vision's normalized bottom-left boxes into window-relative
/// and global top-left points. The VNRecognizeTextRequest call lives on macOS.
public enum VisionOCRPolicy {
    public static let schema = "xyzlcu-vision-ocr-v1"
    public static let defaultLanguages = ["zh-Hans", "en-US"]
    public static let defaultMinConfidence: Double = 0.30
    public static let maxBlocks = 256

    public enum Failure: String, Equatable, Error, Sendable {
        case missingTarget = "OCR_REQUIRES_WINDOW"
        case invalidRegion = "OCR_INVALID_REGION"
        case invalidLanguage = "OCR_INVALID_LANGUAGE"
        case invalidConfidence = "OCR_INVALID_CONFIDENCE"
        case noMatch = "OCR_NO_MATCH"
        case ambiguous = "OCR_AMBIGUOUS"
        case visionUnavailable = "OCR_VISION_UNAVAILABLE"
        case privateRefused = "OCR_PRIVATE_REQUIRES_WINDOW"
    }

    public struct Box: Equatable, Sendable {
        public var x: Double
        public var y: Double
        public var w: Double
        public var h: Double
        public init(x: Double, y: Double, w: Double, h: Double) {
            self.x = x; self.y = y; self.w = w; self.h = h
        }
        public var centerX: Double { x + w / 2 }
        public var centerY: Double { y + h / 2 }
        public var object: [String: Any] {
            ["x": x, "y": y, "w": w, "h": h, "cx": centerX, "cy": centerY]
        }
    }

    public struct Block: Equatable, Sendable {
        public var text: String
        public var confidence: Double
        public var window: Box
        public var global: Box
        public init(text: String, confidence: Double, window: Box, global: Box) {
            self.text = text
            self.confidence = confidence
            self.window = window
            self.global = global
        }
        public var object: [String: Any] {
            [
                "text": text,
                "confidence": confidence,
                "window": window.object,
                "global": global.object,
            ]
        }
    }

    public struct Region: Equatable, Sendable {
        public var x: Double
        public var y: Double
        public var w: Double
        public var h: Double
        public init(x: Double, y: Double, w: Double, h: Double) {
            self.x = x; self.y = y; self.w = w; self.h = h
        }

        public func fits(windowWidth: Double, windowHeight: Double) -> Bool {
            guard windowWidth.isFinite, windowHeight.isFinite,
                  x >= 0, y >= 0, w > 0, h > 0 else { return false }
            return x + w > x && y + h > y && x + w <= windowWidth && y + h <= windowHeight
        }
    }

    public static func parseLanguages(_ raw: String?) -> Result<[String], Failure> {
        guard let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .success(defaultLanguages)
        }
        var out: [String] = []
        var seen = Set<String>()
        for part in raw.split(separator: ",") {
            let tag = part.trimmingCharacters(in: .whitespacesAndNewlines)
            guard looksLikeLanguage(tag) else { return .failure(.invalidLanguage) }
            if seen.insert(tag).inserted { out.append(tag) }
        }
        return out.isEmpty ? .failure(.invalidLanguage) : .success(out)
    }

    /// Fast mode requires an explicit and complete comma-separated list.
    /// Bound parsing before allocating substrings from a long MCP argument.
    public static func validFastLanguageList(_ raw: String) -> Bool {
        guard raw.utf8.count <= 2048 else { return false }
        let tags = raw.split(separator: ",", omittingEmptySubsequences: false)
        return (1...64).contains(tags.count) && tags.allSatisfy {
            looksLikeLanguage($0.trimmingCharacters(in: .whitespaces))
        }
    }

    /// Resolve the tags offered by this revision of Vision. Never drop an
    /// unsupported language or silently downgrade a region-specific tag.
    public static func fastLanguages(requested: [String], supported: [String]) -> [String]? {
        guard !requested.isEmpty else { return nil }
        var result: [String] = []
        for tag in requested {
            guard looksLikeLanguage(tag),
                  let found = supported.first(where: { $0.caseInsensitiveCompare(tag) == .orderedSame }) else {
                return nil
            }
            if !result.contains(found) { result.append(found) }
        }
        return result
    }

    public static func looksLikeLanguage(_ tag: String) -> Bool {
        let parts = tag.split(separator: "-", omittingEmptySubsequences: false)
        guard (1...3).contains(parts.count) else { return false }
        guard let lang = parts.first, (2...3).contains(lang.count),
              lang.utf8.allSatisfy({ ($0 >= 0x61 && $0 <= 0x7A) || ($0 >= 0x41 && $0 <= 0x5A) }) else {
            return false
        }
        return parts.dropFirst().allSatisfy { part in
            (2...8).contains(part.count) && part.utf8.allSatisfy {
                ($0 >= 0x41 && $0 <= 0x5A) || ($0 >= 0x61 && $0 <= 0x7A) || ($0 >= 0x30 && $0 <= 0x39)
            }
        }
    }

    public static func parseRegion(_ raw: String?) -> Result<Region?, Failure> {
        guard let raw else {
            return .success(nil)
        }
        let parts = raw.split(separator: ",", omittingEmptySubsequences: false).map {
            $0.trimmingCharacters(in: .whitespaces)
        }
        guard parts.count == 4,
              let x = Double(parts[0]), let y = Double(parts[1]),
              let w = Double(parts[2]), let h = Double(parts[3]),
              x.isFinite, y.isFinite, w.isFinite, h.isFinite, x >= 0, y >= 0, w > 0, h > 0 else {
            return .failure(.invalidRegion)
        }
        return .success(Region(x: x, y: y, w: w, h: h))
    }

    public static func parseConfidence(_ raw: String?) -> Result<Double, Failure> {
        guard let raw, !raw.isEmpty else { return .success(defaultMinConfidence) }
        guard let value = Double(raw), value.isFinite, (0...1).contains(value) else {
            return .failure(.invalidConfidence)
        }
        return .success(value)
    }

    public static func admit(hasWindowTarget: Bool, privateMode: Bool) -> Result<Void, Failure> {
        if privateMode && !hasWindowTarget { return .failure(.privateRefused) }
        return hasWindowTarget ? .success(()) : .failure(.missingTarget)
    }

    /// Vision reports normalized boxes with origin at the lower-left of the image.
    /// Vision uses the bottom-left of the sampled pixels. Always report the
    /// top-left of the whole window as the local origin, including for crops.
    public static func boxes(normalizedX: Double, normalizedY: Double, normalizedW: Double, normalizedH: Double,
                             imageWidth: Double, imageHeight: Double,
                             windowOriginX: Double, windowOriginY: Double,
                             windowWidth: Double, windowHeight: Double,
                             region: Region? = nil) -> (window: Box, global: Box)? {
        guard imageWidth > 0, imageHeight > 0, windowWidth > 0, windowHeight > 0,
              [normalizedX, normalizedY, normalizedW, normalizedH, windowOriginX, windowOriginY,
               imageWidth, imageHeight, windowWidth, windowHeight].allSatisfy(\.isFinite),
              region?.fits(windowWidth: windowWidth, windowHeight: windowHeight) != false,
              normalizedW > 0, normalizedH > 0 else { return nil }
        let scaleX = (region?.w ?? windowWidth) / imageWidth
        let scaleY = (region?.h ?? windowHeight) / imageHeight
        let px = normalizedX * imageWidth
        let pyTop = (1 - normalizedY - normalizedH) * imageHeight
        let pw = normalizedW * imageWidth
        let ph = normalizedH * imageHeight
        let window = Box(x: (region?.x ?? 0) + px * scaleX, y: (region?.y ?? 0) + pyTop * scaleY,
                         w: pw * scaleX, h: ph * scaleY)
        let global = Box(x: windowOriginX + window.x, y: windowOriginY + window.y, w: window.w, h: window.h)
        guard [window.x, window.y, window.w, window.h, global.x, global.y].allSatisfy(\.isFinite),
              window.w > 0, window.h > 0 else { return nil }
        return (window, global)
    }

    public static func matches(_ text: String, query: String, contains: Bool) -> Bool {
        let hay = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !hay.isEmpty, !needle.isEmpty else { return false }
        if contains { return hay.localizedCaseInsensitiveContains(needle) }
        return hay.compare(needle, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }

    public static func filter(_ blocks: [Block], minConfidence: Double) -> [Block] {
        Array(blocks.filter { $0.confidence + 1e-9 >= minConfidence }.prefix(maxBlocks))
    }

    public static func lookup(_ blocks: [Block], query: String, contains: Bool,
                              minConfidence: Double) -> Result<[Block], Failure> {
        let hits = filter(blocks, minConfidence: minConfidence).filter { matches($0.text, query: query, contains: contains) }
        if hits.isEmpty { return .failure(.noMatch) }
        return .success(hits)
    }

    public static func uniqueHit(_ blocks: [Block], query: String, contains: Bool,
                                 minConfidence: Double) -> Result<Block, Failure> {
        switch lookup(blocks, query: query, contains: contains, minConfidence: minConfidence) {
        case .failure(let error): return .failure(error)
        case .success(let hits):
            guard hits.count == 1 else { return .failure(.ambiguous) }
            return .success(hits[0])
        }
    }

    public static func receipt(blocks: [Block], languages: [String], privateMode: Bool,
                               region: Region?) -> [String: Any] {
        var object: [String: Any] = [
            "schema": schema,
            "ok": true,
            "engine": "VNRecognizeTextRequest",
            "languages": languages,
            "private": privateMode,
            "count": blocks.count,
            "blocks": blocks.map(\.object),
            "screenshotSentToLLM": false,
        ]
        if let region {
            object["region"] = ["x": region.x, "y": region.y, "w": region.w, "h": region.h]
        }
        return object
    }
}
