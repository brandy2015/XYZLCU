import Foundation
import AppKit
import ImageIO
import UniformTypeIdentifiers

// The only image used in the opt-in preview selftests. No file or
// clipboard input can be supplied to those tests.
enum QuickImageSample {
    enum Failure: Error { case failed }
    static let lines = ["MANGO PROJECT", "周五评审", "Prepare the checklist"]

    static func data(blank: Bool = false) throws -> Data {
        guard let context = CGContext(data: nil, width: 1440, height: 450, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw Failure.failed }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 1440, height: 450))
        for (i, value) in (blank ? [] : lines).enumerated() {
            context.textPosition = CGPoint(x: 55, y: 340 - 130 * i)
            let line = NSAttributedString(string: value,
                                          attributes: [.font: NSFont.systemFont(ofSize: 68), .foregroundColor: NSColor.black])
            CTLineDraw(CTLineCreateWithAttributedString(line), context)
        }
        let data = NSMutableData()
        guard let image = context.makeImage(),
              let sink = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            throw Failure.failed
        }
        CGImageDestinationAddImage(sink, image, nil)
        guard CGImageDestinationFinalize(sink) else { throw Failure.failed }
        return data as Data
    }
}
