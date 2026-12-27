#if os(macOS)
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import zlib

/// A single explicitly chosen local PNG. The image, path and metadata
/// stay on this worker. The sheet receives only a bounded text snapshot.
enum QuickImageSource {
    typealias Failure = QuickTextSource.Failure
    static let maximumBytes = 8 * 1024 * 1024
    static let maximumEdge = 4096
    static let maximumPixels = 12 * 1024 * 1024
    private static let recognition = OCRRecognitionBudget()

    static func read(_ url: URL, deadline: ContinuousClock.Instant, cancelled: @escaping @Sendable () -> Bool) throws -> QuickTextSource {
        func check() throws {
            guard ContinuousClock.now < deadline else { throw Failure.timeout }
            guard !cancelled() else { throw Failure.stopped }
        }
        try check()
        let data = try QuickTextSource.snapshot(url, allowed: ["png"], limit: maximumBytes, cancelled: cancelled)
        try check()
        let image = try decode(data)
        try check()
        // One continuous deadline covers the I/O, decoding, recognition
        // and delivery. The OCR waiter also checks cancellation during Vision.
        let start = ContinuousClock.now
        let remaining = start.duration(to: deadline).components
        guard (0...120).contains(remaining.seconds) else { throw Failure.timeout }
        let ms = remaining.seconds * 1000 + remaining.attoseconds / 1_000_000_000_000_000
        guard ms > 0 else { throw Failure.timeout }
        do {
            let text: QuickTextSource = try recognition.run(
                deadline: CommandDeadline(milliseconds: ms),
                now: {
                    let delta = start.duration(to: .now).components
                    return delta.seconds * 1000 + delta.attoseconds / 1_000_000_000_000_000
                },
                checkCancellation: check
            ) { token in
                try autoreleasepool {
                    let rows = try token.recognize(image, languages: nil)
                    guard rows.count <= VisionOCRPolicy.maxBlocks else { throw Failure.tooLarge }
                    return try source(lines: rows.map { row in
                        guard let value = row.topCandidates(1).first else { throw Failure.invalidText }
                        return value.string
                    })
                }
            }
            try check()
            return text
        } catch OCRRecognitionBudget.Failure.expired { throw Failure.timeout }
        catch OCRRecognitionBudget.Failure.busy { throw Failure.busy }
    }

    static func source(lines: [String]) throws -> QuickTextSource {
        guard !lines.isEmpty else { throw Failure.invalidText }
        guard lines.count <= VisionOCRPolicy.maxBlocks else { throw Failure.tooLarge }
        var result = Data()
        for line in lines {
            guard !line.isEmpty else { throw Failure.invalidText }
            let budget = QuickTextSource.maximumBytes - result.count - (result.isEmpty ? 0 : 1)
            guard budget > 0, line.utf8.prefix(budget + 1).count <= budget else { throw Failure.tooLarge }
            if !result.isEmpty { result.append(10) }
            result.append(contentsOf: line.utf8)
        }
        return try QuickTextSource(bytes: result)
    }

    // ImageIO can recover pixels from a truncated or corrupt PNG. Reject
    // those files before offering an editable transcript. This is a framing
    // check, not a decoder. ImageIO still owns pixel and orientation handling.
    private static func checkChunks(_ data: Data) throws {
        try data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            let bytes = raw.bindMemory(to: UInt8.self)
            guard let base = bytes.baseAddress else { throw Failure.unsupported }
            func number(_ index: Int) -> Int {
                Int(UInt32(bigEndian: raw.loadUnaligned(fromByteOffset: index, as: UInt32.self)))
            }
            var offset = 8
            var count = 0
            var pixels = false
            var endedPixels = false
            while offset <= bytes.count - 12 {
                count += 1
                guard count <= 4096 else { throw Failure.tooLarge }
                let length = number(offset)
                guard length <= bytes.count - offset - 12 else { throw Failure.unsupported }
                let crc = crc32(0, base.advanced(by: offset + 4), uInt(length + 4))
                guard crc == number(offset + 8 + length) else { throw Failure.unsupported }
                let type = String(decoding: bytes[(offset + 4)..<(offset + 8)], as: UTF8.self)
                offset += 12 + length
                switch type {
                case "IHDR":
                    guard count == 1, length == 13 else { throw Failure.unsupported }
                case "acTL", "fcTL", "fdAT": throw Failure.unsupported
                case "IDAT":
                    guard !endedPixels else { throw Failure.unsupported }
                    pixels = true
                case "IEND":
                    guard pixels, length == 0, offset == bytes.count else { throw Failure.unsupported }
                    return
                default:
                    if pixels { endedPixels = true }
                }
            }
            throw Failure.unsupported
        }
    }

    static func decode(_ data: Data) throws -> CGImage {
        guard data.count <= maximumBytes else { throw Failure.tooLarge }
        // Check signature and IHDR dimensions before invoking a decoder.
        let header = Array(data.prefix(24))
        guard header.count == 24, header.starts(with: [137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82])
        else { throw Failure.unsupported }
        let width = header[16..<20].reduce(0) { $0 * 256 + Int($1) }
        let height = header[20..<24].reduce(0) { $0 * 256 + Int($1) }
        guard width > 0, height > 0 else { throw Failure.unsupported }
        guard width <= maximumEdge, height <= maximumEdge, width * height <= maximumPixels
        else { throw Failure.tooLarge }
        try checkChunks(data)
        let options: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithData(data as CFData, options as CFDictionary),
              CGImageSourceGetType(source) as String? == UTType.png.identifier,
              CGImageSourceGetCount(source) == 1, CGImageSourceGetStatus(source) == .statusComplete
        else { throw Failure.unsupported }
        let thumbnail: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(width, height),
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnail as CFDictionary),
              CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete,
              (image.width == width && image.height == height) || (image.width == height && image.height == width),
              let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw Failure.unsupported }
        // Recognize visible pixels on white, never hidden RGB of transparent pixels.
        let frame = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(frame)
        context.draw(image, in: frame)
        guard let flat = context.makeImage() else { throw Failure.unavailable }
        return flat
    }
}
#endif
