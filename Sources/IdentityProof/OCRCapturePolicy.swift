import Foundation

/// Capture and pre-OCR geometry so `--private` window OCR keeps the same
/// fidelity as a regular window capture: native backing scale, no live-frame
/// downscale reuse, edge padding, and optional 2× upscale of 1× buffers.
public enum OCRCapturePolicy {
    public static let schema = "xyzlcu-ocr-capture-v1"
    public static let padPixels = 16
    public static let minimumPixelsPerPoint = 1.5
    public static let upscaleFactor = 2.0

    public struct Plan: Equatable, Sendable {
        public var captureScale: Double
        public var reuseLiveFrame: Bool
        public var padPixels: Int
        public var upscale: Double
        public var recognitionAccurate: Bool
        public var languageCorrection: Bool
        public var privateMode: Bool
        public init(captureScale: Double, reuseLiveFrame: Bool, padPixels: Int, upscale: Double,
                    recognitionAccurate: Bool, languageCorrection: Bool, privateMode: Bool) {
            self.captureScale = captureScale
            self.reuseLiveFrame = reuseLiveFrame
            self.padPixels = padPixels
            self.upscale = upscale
            self.recognitionAccurate = recognitionAccurate
            self.languageCorrection = languageCorrection
            self.privateMode = privateMode
        }
    }

    /// Window OCR always captures at native point scale (`1`). Private mode
    /// never reuses a possibly downscaled live stream frame.
    public static func plan(privateMode: Bool, backingScale: Double) -> Plan {
        _ = backingScale
        return Plan(
            captureScale: 1.0,
            reuseLiveFrame: !privateMode,
            padPixels: padPixels,
            upscale: 1.0,
            recognitionAccurate: true,
            languageCorrection: false,
            privateMode: privateMode
        )
    }

    public static func pixelsPerPoint(imageWidth: Double, windowWidth: Double) -> Double {
        guard imageWidth > 0, windowWidth > 0 else { return 1 }
        return imageWidth / windowWidth
    }

    public static func upscaleFactor(pixelsPerPoint: Double) -> Double {
        pixelsPerPoint + 1e-9 < minimumPixelsPerPoint ? upscaleFactor : 1
    }

    public static func liveFrameUsable(frameWidth: Int, frameHeight: Int,
                                       expectedWidth: Int, expectedHeight: Int) -> Bool {
        guard frameWidth > 0, frameHeight > 0, expectedWidth > 0, expectedHeight > 0 else { return false }
        return frameWidth + 1 >= expectedWidth && frameHeight + 1 >= expectedHeight
    }

    public static func paddedSize(width: Int, height: Int, pad: Int = padPixels) -> (width: Int, height: Int) {
        (max(1, width + pad * 2), max(1, height + pad * 2))
    }

    /// Shift Vision boxes back after padding so window coordinates stay aligned.
    public static func unpadNormalized(x: Double, y: Double, w: Double, h: Double,
                                       imageWidth: Double, imageHeight: Double,
                                       pad: Double) -> (x: Double, y: Double, w: Double, h: Double)? {
        guard imageWidth > pad * 2, imageHeight > pad * 2, pad >= 0 else { return nil }
        let innerW = imageWidth - pad * 2
        let innerH = imageHeight - pad * 2
        let px = x * imageWidth - pad
        let py = y * imageHeight - pad
        let pw = w * imageWidth
        let ph = h * imageHeight
        return (px / innerW, py / innerH, pw / innerW, ph / innerH)
    }
}
