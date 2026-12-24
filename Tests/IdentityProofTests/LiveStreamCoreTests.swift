import XCTest
@testable import IdentityProof

final class LiveStreamCoreTests: XCTestCase {
    func testRingBufferKeepsLatestAndHonoursCapacity() {
        let ring = FrameRingBuffer(capacity: 3)
        let bounds = LiveFrameBounds(x: 10, y: 20, w: 100, h: 80, windowId: 7)
        for i in 1...5 {
            ring.push(jpeg: Data([UInt8(i)]), width: 8, height: 8, bounds: bounds,
                      hash: UInt64(i), timestampMs: Int64(i * 10))
        }
        XCTAssertEqual(ring.snapshot().map(\.sequence), [3, 4, 5])
        XCTAssertEqual(ring.latest()?.sequence, 5)
        XCTAssertEqual(ring.latest()?.jpeg, Data([5]))
        XCTAssertEqual(ring.latest()?.bounds.windowId, 7)
        XCTAssertNil(ring.frame(sequence: 1))
        XCTAssertEqual(ring.frame(sequence: 4)?.timestampMs, 40)
        let status = ring.status()
        XCTAssertEqual(status.count, 3)
        XCTAssertEqual(status.capacity, 3)
        XCTAssertEqual(status.published, 5)
        XCTAssertEqual(status.latestSequence, 5)
        ring.noteSkippedIdentical()
        XCTAssertEqual(ring.status().skippedIdentical, 1)
        ring.reset()
        XCTAssertNil(ring.latest())
        XCTAssertEqual(ring.peekSequence(), 1)
    }

    func testRingBufferLatestReadIsIndependentOfWriter() {
        let ring = FrameRingBuffer(capacity: 4)
        let bounds = LiveFrameBounds(x: 0, y: 0, w: 10, h: 10)
        let group = DispatchGroup()
        for i in 0..<40 {
            group.enter()
            DispatchQueue.global().async {
                ring.push(jpeg: Data([UInt8(i % 250)]), width: 2, height: 2, bounds: bounds,
                          hash: UInt64(i), timestampMs: Int64(i))
                _ = ring.latest()
                group.leave()
            }
        }
        XCTAssertEqual(group.wait(timeout: .now() + 2), .success)
        XCTAssertNotNil(ring.latest())
        XCTAssertLessThanOrEqual(ring.status().count, 4)
    }

    func testAverageHashDetectsIdenticalAndChangedFrames() {
        let width = 16, height = 16
        let dark = [UInt8](repeating: 10, count: width * height)
        var light = dark
        light[0] = 250
        light[1] = 250
        let a = FrameChangeDetector.averageHash(gray: dark, width: width, height: height)
        let b = FrameChangeDetector.averageHash(gray: dark, width: width, height: height)
        let c = FrameChangeDetector.averageHash(gray: light, width: width, height: height)
        XCTAssertEqual(a, b)
        XCTAssertNotNil(a)
        XCTAssertTrue(FrameChangeDetector.isDuplicate(previous: a, current: b!))
        XCTAssertFalse(FrameChangeDetector.isDuplicate(previous: nil, current: a!))
        XCTAssertGreaterThan(FrameChangeDetector.hamming(a!, c!), 0)
        XCTAssertNil(FrameChangeDetector.averageHash(gray: [], width: 0, height: 0))
    }

    func testBGRADownsampleAndStreamConfigParsing() {
        var bgra = [UInt8](repeating: 0, count: 2 * 2 * 4)
        // pixel 0: BGRA white
        bgra[0] = 255; bgra[1] = 255; bgra[2] = 255; bgra[3] = 255
        let gray = FrameChangeDetector.grayscaleBGRA(bgra, width: 2, height: 2, bytesPerRow: 8)
        XCTAssertEqual(gray?.first, 255)
        XCTAssertEqual(gray?[1], 0)

        switch LiveStreamPolicy.parse(fps: "5", quality: "0.6", windowId: "42", displayId: nil, app: "Safari") {
        case .success(let config):
            XCTAssertEqual(config.fps, 5)
            XCTAssertEqual(config.windowId, 42)
            XCTAssertEqual(config.app, "Safari")
            XCTAssertEqual(config.frameIntervalSeconds, 0.2, accuracy: 1e-9)
        case .failure:
            XCTFail("valid stream config")
        }
        switch LiveStreamPolicy.parse(fps: "1", quality: nil, windowId: nil, displayId: nil, app: nil) {
        case .failure(let error): XCTAssertEqual(error, .invalidFPS)
        case .success: XCTFail("fps below 2 refused")
        }
        switch LiveStreamPolicy.parse(fps: "11", quality: nil, windowId: nil, displayId: nil, app: nil) {
        case .failure(let error): XCTAssertEqual(error, .invalidFPS)
        case .success: XCTFail("fps above 10 refused")
        }
        switch LiveStreamPolicy.parse(fps: nil, quality: "0.1", windowId: nil, displayId: nil, app: nil) {
        case .failure(let error): XCTAssertEqual(error, .invalidQuality)
        case .success: XCTFail("low quality refused")
        }
        switch LiveStreamPolicy.parse(fps: nil, quality: nil, windowId: "3", displayId: "1", app: nil) {
        case .failure(let error): XCTAssertEqual(error, .invalidTarget)
        case .success: XCTFail("window+display refused")
        }
        let status = LiveStreamPolicy.statusObject(running: false, config: nil, buffer: nil)
        XCTAssertEqual(status["running"] as? Bool, false)
        XCTAssertEqual(status["schema"] as? String, LiveStreamPolicy.schema)
    }
}
