#!/bin/bash
# Run from the repository root. No window access. Compile the recognition
# function with an in-memory capture fixture and the real Vision framework.
set -euo pipefail
if [[ $# -gt 1 || ( $# -eq 1 && "$1" != --fast && "$1" != --extended ) ]]; then
    echo 'usage: scripts/test-vision.sh [--fast | --extended]' >&2
    exit 2
fi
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
func captureWindowImageForOCR(_ t: BGTarget, privateMode: Bool, pinWindow: Bool = false) throws -> (CGImage, CGRect) {
    if t.mode == "split" && !pinWindow { exit(1) }
    if t.mode == "capture-error" {
        throw XErr(msg: "fixture capture error", code: 2, policyCode: "FIXTURE")
    }
    if t.mode == "slow-capture" { Thread.sleep(forTimeInterval: 0.05) }
    return (sample, CGRect(x: 0, y: 0, width: 500, height: 100))
}

func makeSample() -> (CGImage, Double) {
    guard let context = CGContext(data: nil, width: 1000, height: 200, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { exit(2) }
    context.setFillColor(CGColor(gray: 1, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: 1000, height: 200))
    context.textPosition = CGPoint(x: 40, y: 60)
    let line = NSAttributedString(string: "HELLO VISION", attributes: [.font: NSFont.systemFont(ofSize: 110)])
    let row = CTLineCreateWithAttributedString(line)
    CTLineDraw(row, context)
    let end = CTLineGetOffsetForStringIndex(row, 5, nil)
    let begin = CTLineGetOffsetForStringIndex(row, 6, nil)
    guard let sample = context.makeImage() else { exit(2) }
    return (sample, (40 + (end + begin) / 2) / 2)
}
let (sample, split) = makeSample()
let fast = CommandLine.arguments.dropFirst().first == "--fast"
// Extended mode diagnoses slow accurate recognition separately. Never
// change the default test threshold, negative cases or production budgets.
let normalMS = CommandLine.arguments.dropFirst().first == "--extended" ? 120_000 : 10_000
print("Vision recognition level", fast ? "fast" : "accurate", "normal budget", normalMS, "ms")
private let visionBudget = OCRRecognitionBudget()
for (mode, ms) in [("capture-error", 10000), ("slow-capture", 10), ("short", 1), ("normal", normalMS)] {
    if mode == "normal" { Thread.sleep(forTimeInterval: 1) }
    guard let start = SocketExchangeBudget.monotonicMilliseconds() else { exit(2) }
    activeCommandDeadline = CommandDeadline(milliseconds: start + Int64(ms))
    defer {
        if let end = SocketExchangeBudget.monotonicMilliseconds() { print(mode, end-start, "ms") }
    }
    do {
        let blocks = try recognizeWindowText(BGTarget(mode: mode), languages: ["en-US"], region: nil,
                                             minConfidence: 0, privateMode: true, explicitLanguages: true, fast: fast)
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
// Force two independent crops of the same sample at the whitespace.
// This exercises real Vision with separate word observations even if an
// uncropped request on this OS returns a single intact line.
guard let start = SocketExchangeBudget.monotonicMilliseconds() else { exit(2) }
activeCommandDeadline = CommandDeadline(milliseconds: start + Int64(normalMS))
do {
    var blocks: [VisionOCRPolicy.Block] = []
    for region in [VisionOCRPolicy.Region(x: 0, y: 0, w: split, h: 100),
                   VisionOCRPolicy.Region(x: split, y: 0, w: 500 - split, h: 100)] {
        let part = try recognizeWindowText(BGTarget(mode: "split"), languages: ["en-US"], region: region,
                                           minConfidence: 0, privateMode: true, explicitLanguages: true,
                                           lineGrouping: true, fast: fast)
        guard part.count == 1 else { print("unexpected crop result", part.map(\.text)); exit(1) }
        blocks += part
    }
    let lines = try VisionOCRPolicy.groupedLines(blocks, minConfidence: 0)
    guard blocks.map(\.text) == ["HELLO", "VISION"], lines.count == 1,
          lines.first?.block.text == "HELLO VISION", lines.first?.sourceIndices == [0, 1] else {
        print("split result", blocks.map(\.object), lines.map(\.object))
        exit(1)
    }
    print("PASS: two independently recognized crops composed HELLO VISION")
    if let end = SocketExchangeBudget.monotonicMilliseconds() { print("split", end-start, "ms") }
} catch {
    print("split recognition failed", error)
    exit(1)
}
SWIFT
sed -n '/^func recognizeWindowText/,$p' Sources/xyzlcu/VisionOCRRuntime.swift >> "$D/main.swift"
sed '/^var ocrForceFreshCapture/,$d' Sources/xyzlcu/OCRCaptureRuntime.swift >> "$D/main.swift"
sed '/^func beginCommandDeadline/,$d' Sources/xyzlcu/CommandDeadlineScope.swift >> "$D/main.swift"
swiftc Sources/IdentityProof/{CommandDeadline,OCRCapturePolicy,VisionOCRPolicy,VisionOCRLines,OCRRecognitionBudget,VisionTextRecognition}.swift \
    Sources/xyzlcu/BoundedSocketIO.swift "$D/main.swift" -o "$D/probe"
"$D/probe" "$@"
