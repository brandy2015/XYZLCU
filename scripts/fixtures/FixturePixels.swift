import Foundation
import CoreGraphics
import ImageIO
import CryptoKit
let args = Array(CommandLine.arguments.dropFirst())
guard args.count == 1,
      let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: args[0]) as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
      image.width > 0, image.height > 0, image.width <= 4096, image.height <= 4096,
      let color = CGColorSpace(name: CGColorSpace.sRGB) else { exit(2) }
var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
let rendered = bytes.withUnsafeMutableBytes { pointer -> Bool in
    guard let context = CGContext(data: pointer.baseAddress, width: image.width, height: image.height,
        bitsPerComponent: 8, bytesPerRow: image.width * 4, space: color,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return false }
    context.translateBy(x: 0, y: CGFloat(image.height)); context.scaleBy(x: 1, y: -1)
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return true
}
guard rendered else { exit(3) }
let digest = SHA256.hash(data: Data(bytes)).map { String(format: "%02x", $0) }.joined()
// The left margin of the owned capture fixture exposes its controlled color marker.
let sample = 4 * ((image.height / 2) * image.width + image.width / 50)
let value: [String: Any] = ["sha256": digest, "width": image.width, "height": image.height,
    "format": "rgba8-srgb-top-left-tight-v1", "sampleRGBA": Array(bytes[sample..<(sample + 4)])]
let data = try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
print(String(data: data, encoding: .utf8)!)
