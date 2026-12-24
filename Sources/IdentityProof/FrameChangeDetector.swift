import Foundation

/// Perceptual average-hash change detector for live frames. Identical or
/// near-identical frames are skipped so the ring buffer only stores changes.
public enum FrameChangeDetector {
    public static let hashSide = 8
    public static let defaultHammingThreshold = 2

    /// 64-bit average hash of an 8×8 grayscale sample. `gray` is row-major,
    /// length at least `width * height`. Returns nil for empty or truncated input.
    public static func averageHash(gray: [UInt8], width: Int, height: Int) -> UInt64? {
        guard width > 0, height > 0, gray.count >= width * height else { return nil }
        var samples = [UInt8](repeating: 0, count: hashSide * hashSide)
        for y in 0..<hashSide {
            let srcY = min(height - 1, (y * height) / hashSide)
            for x in 0..<hashSide {
                let srcX = min(width - 1, (x * width) / hashSide)
                samples[y * hashSide + x] = gray[srcY * width + srcX]
            }
        }
        let sum = samples.reduce(0) { $0 + Int($1) }
        let mean = sum / samples.count
        var hash: UInt64 = 0
        for (index, value) in samples.enumerated() where Int(value) >= mean {
            hash |= (1 as UInt64) << index
        }
        return hash
    }

    /// Downsample BGRA (or BGRX) bytes to grayscale using the Rec. 601 luma.
    public static func grayscaleBGRA(_ bytes: [UInt8], width: Int, height: Int, bytesPerRow: Int) -> [UInt8]? {
        guard width > 0, height > 0, bytesPerRow >= width * 4, bytes.count >= bytesPerRow * height else { return nil }
        var gray = [UInt8](repeating: 0, count: width * height)
        for y in 0..<height {
            let row = y * bytesPerRow
            for x in 0..<width {
                let i = row + x * 4
                let b = Int(bytes[i])
                let g = Int(bytes[i + 1])
                let r = Int(bytes[i + 2])
                gray[y * width + x] = UInt8((r * 30 + g * 59 + b * 11) / 100)
            }
        }
        return gray
    }

    public static func hamming(_ a: UInt64, _ b: UInt64) -> Int {
        (a ^ b).nonzeroBitCount
    }

    /// True when the new hash is close enough to skip storing a new JPEG.
    public static func isDuplicate(previous: UInt64?, current: UInt64,
                                   threshold: Int = defaultHammingThreshold) -> Bool {
        guard let previous else { return false }
        return hamming(previous, current) <= max(0, threshold)
    }
}
