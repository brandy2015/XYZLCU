#!/bin/bash
# Run from the repository root. No window access. Compile the recognition
# function with an in-memory capture fixture and the real Vision framework.
set -euo pipefail
D=$(mktemp -d)
trap 'rm -f "$D/main.swift" "$D/probe"; rmdir "$D"' EXIT
cat > "$D/main.swift" <<'SWIFT'
import AppKit
import Vision
import os

struct BGTarget { let mode: String }
struct XErr: Error { let msg: String; let code: Int32; let policyCode: String }
func failPolicy(_ message: String, code: Int32, policy: String) throws -> Never {
    throw XErr(msg: message, code: code, policyCode: policy)
}
func captureWindowImageForOCR(_ t: BGTarget, privateMode: Bool) throws -> (CGImage, CGRect) {
    if t.mode == "capture-error" {
        throw XErr(msg: "fixture capture error", code: 2, policyCode: "FIXTURE")
    }
    if t.mode == "slow-capture" { Thread.sleep(forTimeInterval: 0.05) }
    return (sample, CGRect(x: 0, y: 0, width: 500, height: 100))
}

func makeSample() -> CGImage {
    guard let context = CGContext(data: nil, width: 1000, height: 200, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { exit(2) }
    context.setFillColor(CGColor(gray: 1, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: 1000, height: 200))
    context.textPosition = CGPoint(x: 40, y: 60)
    let line = NSAttributedString(string: "HELLO VISION", attributes: [.font: NSFont.systemFont(ofSize: 110)])
    CTLineDraw(CTLineCreateWithAttributedString(line), context)
    guard let sample = context.makeImage() else { exit(2) }
    return sample
}
let sample = makeSample()
private let visionBudget = OCRRecognitionBudget()
for (mode, ms) in [("capture-error", 10000), ("slow-capture", 10), ("short", 1), ("normal", 10000)] {
    if mode == "normal" { Thread.sleep(forTimeInterval: 1) }
    guard let start = SocketExchangeBudget.monotonicMilliseconds() else { exit(2) }
    activeCommandDeadline = CommandDeadline(milliseconds: start + Int64(ms))
    defer {
        if let end = SocketExchangeBudget.monotonicMilliseconds() { print(mode, end-start, "ms") }
    }
    do {
        let blocks = try recognizeWindowText(BGTarget(mode: mode), languages: ["en-US"], region: nil,
                                             minConfidence: 0, privateMode: true, explicitLanguages: true)
        print(blocks.map { $0.text })
        guard mode == "normal", blocks.contains(where: { $0.text == "HELLO VISION" }) else { exit(1) }
    } catch let error as XErr {
        print(error)
        switch mode {
        case "capture-error" where error.code == 2: break
        case "short", "slow-capture":
            guard error.code == 75, error.policyCode == "COMMAND_DEADLINE_EXPIRED" else { exit(1) }
        default: exit(1)
        }
    }
}
SWIFT
sed -n '/^func recognizeWindowText/,$p' Sources/xyzlcu/VisionOCRRuntime.swift >> "$D/main.swift"
sed '/^var ocrForceFreshCapture/,$d' Sources/xyzlcu/OCRCaptureRuntime.swift >> "$D/main.swift"
sed '/^func beginCommandDeadline/,$d' Sources/xyzlcu/CommandDeadlineScope.swift >> "$D/main.swift"
swiftc Sources/IdentityProof/{CommandDeadline,OCRCapturePolicy,VisionOCRPolicy,OCRRecognitionBudget,VisionTextRecognition}.swift \
    Sources/xyzlcu/BoundedSocketIO.swift "$D/main.swift" -o "$D/probe"
"$D/probe"
