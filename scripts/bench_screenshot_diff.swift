// Run with python3 scripts/bench_screenshot_diff.py. The driver compiles the
// original and current diffRects functions alongside production Pixels.
import CoreGraphics
import Foundation

private func run(_ width: Int, _ height: Int, pattern: String, samples: Int) -> [String: Any] {
    let tile = 32, columns = (width + tile - 1) / tile
    let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                        bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    let image = ctx.makeImage()!
    let before = Pixels(image)!, after = Pixels(image)!
    precondition(before.bpr == width * 4 && after.bpr == width * 4 && before.p != after.p)
    // Exercise independently allocated production buffers. Input preparation,
    // expected-result calculation, and result validation are outside the timers.
    for pixel in 0..<(width * height) {
        let index = pixel * 4
        let value = UInt8(truncatingIfNeeded: (pixel / 133) ^ pixel)
        before.p[index] = value
        before.p[index + 1] = value ^ 0x29
        before.p[index + 2] = value ^ 0x52
        before.p[index + 3] = 255
    }
    after.p.update(from: before.p, count: width * height * 4)
    var expected = [Bool](repeating: false, count: columns * ((height + tile - 1) / tile))
    func mark(_ x: Int, _ y: Int) {
        let index = (y * width + x) * 4
        after.p[index] = before.p[index] ^ 0x80
        expected[(y / tile) * columns + x / tile] = true
    }
    switch pattern {
    case "sparse":
        for (x, y) in [(0, 0), (31, 17), (32, 17), (33, 32), (width / 2, height / 2), (width - 1, height - 1)]
            where x < width && y < height { mark(x, y) }
    case "panel":
        let x0 = width / 3, y0 = height / 3
        for y in y0..<max(y0 + 1, height * 2 / 3) {
            for x in x0..<max(x0 + 1, width * 2 / 3) { mark(x, y) }
        }
    case "dense":
        for pixel in 0..<(width * height) { after.p[pixel * 4] ^= 0x27 }
        expected = [Bool](repeating: true, count: expected.count)
    case "islands":
        for x in stride(from: 0, to: min(26 * tile, width), by: 2 * tile) { mark(x, 0) }
    default: precondition(pattern == "unchanged")
    }
    let expectedCount = expected.filter { $0 }.count
    let expectedGrid = screenshotChangedTiles(previous: before.p, current: after.p, width: width, height: height, tile: tile)
    precondition(expectedGrid == expected)
    let oracle = referenceDiffRects(before, after)
    precondition(oracle.changedTiles == expectedCount && oracle.totalTiles == expected.count)
    var oldTimes: [Double] = [], newTimes: [Double] = []
    for index in 0..<(samples + 4) {
        for useNew in [index.isMultiple(of: 2), !index.isMultiple(of: 2)] {
            let start = DispatchTime.now().uptimeNanoseconds
            let result = useNew ? diffRects(before, after) : referenceDiffRects(before, after)
            let ms = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
            precondition(result.rects == oracle.rects && result.changedTiles == expectedCount && result.totalTiles == expected.count)
            if index >= 4 {
                if useNew { newTimes.append(ms) } else { oldTimes.append(ms) }
            }
        }
    }
    func median(_ times: [Double]) -> Double { times.sorted()[times.count / 2] }
    return ["size": "\(width)x\(height)", "pattern": pattern, "samples": samples,
            "oldMedianMs": median(oldTimes), "newMedianMs": median(newTimes),
            "changedTiles": expectedCount, "rectangles": oracle.rects.count]
}

@main private enum BenchScreenshotDiff {
    static func main() throws {
        var cases: [[String: Any]] = []
        for (width, height) in [(1, 1), (31, 32), (65, 35), (1920, 1080), (3840, 2160)] {
            for pattern in ["unchanged", "sparse", "panel", "dense", "islands"] {
                let result = run(width, height, pattern: pattern, samples: width >= 1920 ? 51 : 1)
                if width >= 1920 { cases.append(result) }
            }
        }
        let data = try JSONSerialization.data(withJSONObject: cases)
        print(String(decoding: data, as: UTF8.self))
    }
}
