import XCTest
@testable import IdentityProof

final class OCRCapturePolicyTests: XCTestCase {
    func testPrivateOCRUsesNativeScaleAndSkipsLiveFrames() {
        let plan = OCRCapturePolicy.plan(privateMode: true, backingScale: 2)
        XCTAssertEqual(plan.captureScale, 1)
        XCTAssertFalse(plan.reuseLiveFrame)
        XCTAssertEqual(plan.padPixels, 16)
        XCTAssertTrue(plan.recognitionAccurate)
        XCTAssertFalse(plan.languageCorrection)
        XCTAssertTrue(plan.privateMode)
    }

    func testRegularOCRMayReuseAFullResolutionLiveFrame() {
        let plan = OCRCapturePolicy.plan(privateMode: false, backingScale: 2)
        XCTAssertTrue(plan.reuseLiveFrame)
        XCTAssertTrue(OCRCapturePolicy.liveFrameUsable(frameWidth: 1600, frameHeight: 1000,
                                                       expectedWidth: 1600, expectedHeight: 1000))
        XCTAssertFalse(OCRCapturePolicy.liveFrameUsable(frameWidth: 800, frameHeight: 500,
                                                        expectedWidth: 1600, expectedHeight: 1000))
    }

    func testOneXCaptureUpscalesBeforeVision() {
        XCTAssertEqual(OCRCapturePolicy.pixelsPerPoint(imageWidth: 800, windowWidth: 800), 1)
        XCTAssertEqual(OCRCapturePolicy.upscaleFactor(pixelsPerPoint: 1), 2)
        XCTAssertEqual(OCRCapturePolicy.upscaleFactor(pixelsPerPoint: 2), 1)
    }

    func testPaddingKeepsLastLineInsideTheVisionBuffer() {
        let padded = OCRCapturePolicy.paddedSize(width: 100, height: 40)
        XCTAssertEqual(padded.width, 132)
        XCTAssertEqual(padded.height, 72)
        let box = OCRCapturePolicy.unpadNormalized(x: 16.0 / 132.0, y: 16.0 / 72.0,
                                                   w: 100.0 / 132.0, h: 40.0 / 72.0,
                                                   imageWidth: 132, imageHeight: 72, pad: 16)
        XCTAssertEqual(box?.x ?? -1, 0, accuracy: 0.0001)
        XCTAssertEqual(box?.y ?? -1, 0, accuracy: 0.0001)
        XCTAssertEqual(box?.w ?? -1, 1, accuracy: 0.0001)
        XCTAssertEqual(box?.h ?? -1, 1, accuracy: 0.0001)
    }
}
