// Fixture host. Pixel inspection is restricted to its own active focus-border helper.
import AppKit
import ApplicationServices
import ScreenCaptureKit
import Darwin

func emit(_ object: [String: Any]) {
    let data = try! JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    print(String(data: data, encoding: .utf8)!)
}
private struct BorderCheckError: LocalizedError {
    let errorDescription: String?
    init(_ reason: String) { errorDescription = reason }
}

@available(macOS 14.2, *)
@MainActor private func borderPixels(pid: pid_t, id: CGWindowID) async throws -> [String: Any] {
    // The integration harness places this executable, the owned fixture app
    // and its isolated lock.json in the same private temporary directory.
    let work = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL.deletingLastPathComponent()
    let fixture = work.appendingPathComponent("XYZLCUIdentityFixture.app").standardizedFileURL
    let lockPath = work.appendingPathComponent("lock.json")
    let session: String
    func validate(expected: String?) throws -> String {
        let record = try JSONSerialization.jsonObject(with: Data(contentsOf: lockPath)) as? [String: Any]
        var birth = proc_bsdinfo()
        guard let record, let nonce = record["focusSession"] as? String,
              UUID(uuidString: nonce) != nil, expected == nil || expected == nonce,
              record["borderPID"] as? Int32 == pid,
              proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &birth, Int32(MemoryLayout.size(ofValue: birth))) == Int32(MemoryLayout.size(ofValue: birth)),
              birth.pbi_pid == UInt32(pid), birth.pbi_uid == getuid(),
              record["borderStart"] as? String == "\(birth.pbi_start_tvsec).\(birth.pbi_start_tvusec)",
              let owner = record["pid"] as? Int32,
              let app = NSRunningApplication(processIdentifier: owner), app.bundleIdentifier == "com.xyztech.xyzlcu.identity-fixture",
              app.bundleURL?.standardizedFileURL.path == fixture.path else {
            throw BorderCheckError("Not the active border of this integration fixture")
        }
        let rows = CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]] ?? []
        guard rows.contains(where: { $0[kCGWindowNumber as String] as? UInt32 == id &&
            $0[kCGWindowOwnerPID as String] as? Int32 == pid && $0[kCGWindowLayer as String] as? Int == 0 }) else {
            throw BorderCheckError("Overlay window ID and helper PID did not match")
        }
        return nonce
    }
    session = try validate(expected: nil)
    let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
    guard let window = content.windows.first(where: { $0.windowID == id && $0.owningApplication?.processID == pid && $0.windowLayer == 0 }),
          window.frame.width >= 32, window.frame.height >= 32, window.frame.width <= 2048, window.frame.height <= 2048 else {
        throw BorderCheckError("Cannot obtain the owned overlay window")
    }
    let filter = SCContentFilter(desktopIndependentWindow: window)
    let config = SCStreamConfiguration()
    let width = Int(window.frame.width), height = Int(window.frame.height)
    config.width = width
    config.height = height
    config.includeChildWindows = false
    config.ignoreShadowsSingleWindow = true
    config.shouldBeOpaque = false
    config.showsCursor = false
    config.pixelFormat = kCVPixelFormatType_32BGRA

    func rgba() async throws -> [UInt8] {
        _ = try validate(expected: session)
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        _ = try validate(expected: session)
        guard image.width == width, image.height == height else { throw BorderCheckError("Unexpected capture dimensions") }
        let bytesPerRow = width * 4
        var bytes = [UInt8](repeating: 0, count: height * bytesPerRow)
        try bytes.withUnsafeMutableBytes { buffer in
            let layout = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height,
                                          bitsPerComponent: 8, bytesPerRow: bytesPerRow,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: layout) else {
                throw BorderCheckError("Could not decode overlay pixels")
            }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return bytes
    }
    let first = try await rgba()
    try await Task.sleep(nanoseconds: 650_000_000)
    let second = try await rgba()
    var coloredA = 0, coloredB = 0, opaqueInterior = 0, changed = 0
    for y in 0..<height {
        for x in 0..<width {
            let offset = (y * width + x) * 4
            let distance = min(min(x, width - 1 - x), min(y, height - 1 - y))
            if distance < 12 {
                func color(_ bytes: [UInt8]) -> Bool {
                    Int(bytes[offset+2]) > Int(bytes[offset]) + 20 && bytes[offset+2] > 100 && bytes[offset+3] > 80
                }
                let a = color(first), b = color(second)
                if a { coloredA += 1 }; if b { coloredB += 1 }
                if a || b, (0..<3).contains(where: { abs(Int(first[offset+$0]) - Int(second[offset+$0])) > 16 }) {
                    changed += 1
                }
            } else if max(first[offset+3], second[offset+3]) > 12 { opaqueInterior += 1 }
        }
    }
    let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    let passed = min(coloredA, coloredB) >= 20 && opaqueInterior == 0 && (reduced || changed >= 8)
    return ["status": passed ? "PASS" : "FAIL", "coloredEdgePixels": min(coloredA, coloredB),
            "opaqueInteriorPixels": opaqueInterior, "changedEdgePixels": changed, "reduceMotion": reduced]
}

let arguments = Array(CommandLine.arguments.dropFirst())
if arguments.first == "border-pixels", arguments.count == 3,
   let pid = Int32(arguments[1]), pid > 0, let id = UInt32(arguments[2]), id > 0 {
    if #available(macOS 14.2, *), CGPreflightScreenCaptureAccess() {
        Task { @MainActor in
            do { emit(try await borderPixels(pid: pid, id: id)) }
            catch { emit(["status": "FAIL", "reason": error.localizedDescription]) }
            exit(0)
        }
        RunLoop.main.run()
    } else { emit(["status": "SKIP", "reason": "Requires macOS 14.2 and existing Screen Recording access"]) }
} else if arguments.first == "snapshot" {
    let frontmost = NSWorkspace.shared.frontmostApplication
    let pointer = NSEvent.mouseLocation
    emit(["frontmostPID": frontmost.map { Int($0.processIdentifier) } ?? -1,
          "pointerX": pointer.x, "pointerY": pointer.y,
          "accessibility": AXIsProcessTrusted(), "screenRecording": CGPreflightScreenCaptureAccess()])
} else if arguments.first == "frames", arguments.count == 4,
          let targetPID = Int(arguments[1]), let borderPID = Int(arguments[2]), let windowID = Int(arguments[3]) {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
    let frames: [[String: Any]] = list.compactMap { window in
        guard let pid = window[kCGWindowOwnerPID as String] as? Int,
              pid == targetPID || pid == borderPID,
              let bounds = window[kCGWindowBounds as String],
              let id = window[kCGWindowNumber as String] else { return nil }
        return ["pid": pid, "id": id, "bounds": bounds]
    }
    var covers: [[String: Any]] = []
    if let index = list.firstIndex(where: { $0[kCGWindowNumber as String] as? Int == windowID }),
       let rect = list[index][kCGWindowBounds as String] as? NSDictionary,
       let targetFrame = CGRect(dictionaryRepresentation: rect) {
        covers = list[..<index].compactMap { other in
            guard other[kCGWindowOwnerPID as String] as? Int != borderPID,
                  other[kCGWindowLayer as String] as? Int == 0,
                  (other[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let bounds = other[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds),
                  frame.intersects(targetFrame) else { return nil }
            let overlap = frame.intersection(targetFrame)
            return ["overlapWidth": overlap.width, "overlapHeight": overlap.height,
                    "coversTarget": frame.contains(targetFrame)]
        }
    }
    emit(["windows": frames, "occlusion": covers])
} else if arguments.first == "chrome-test-background", arguments.count == 3,
          let browserPID = Int32(arguments[1]), let previousPID = Int32(arguments[2]),
          let browser = NSRunningApplication(processIdentifier: browserPID),
          browser.bundleIdentifier == "com.google.Chrome", browserPID != previousPID {
    // Caller has verified this instance's private profile. Only restore the
    // starting app if Chrome took its place while initializing the test page.
    if browser.isHidden { _ = browser.unhide() }
    let previous = NSRunningApplication(processIdentifier: previousPID)
    if NSWorkspace.shared.frontmostApplication?.processIdentifier == browserPID {
        _ = previous?.activate(options: [])
    }
    emit(["prepared": true])
} else if arguments.first == "chrome-test", arguments.count == 2 {
    let work = URL(fileURLWithPath: arguments[1]).standardizedFileURL
    let profile = work.appendingPathComponent("profile")
    let page = work.appendingPathComponent("fixture.html")
    let chrome = URL(fileURLWithPath: "/Applications/Google Chrome.app")
    guard work.lastPathComponent.hasPrefix("xyzlcu-chrome-"),
          FileManager.default.fileExists(atPath: page.path),
          !FileManager.default.fileExists(atPath: profile.path),
          Bundle(url: chrome)?.bundleIdentifier == "com.google.Chrome" else { exit(2) }
    let config = NSWorkspace.OpenConfiguration()
    config.activates = false
    config.addsToRecentItems = false
    config.promptsUserIfNeeded = false
    config.createsNewApplicationInstance = true
    config.arguments = ["--user-data-dir=" + profile.path, "--no-first-run", "--no-default-browser-check",
                        "--use-mock-keychain", "--disable-background-networking", "--disable-sync",
                        "--disable-component-update", "--disable-extensions", "--app=" + page.absoluteString]
    NSWorkspace.shared.openApplication(at: chrome, configuration: config) { app, error in
        guard let app, error == nil else { fputs("Could not launch the test browser\n", stderr); exit(1) }
        emit(["pid": Int(app.processIdentifier)])
        exit(0)
    }
    RunLoop.main.run()
} else if arguments.first == "launch", arguments.count == 2 {
    let url = URL(fileURLWithPath: arguments[1]).standardizedFileURL
    guard let bundle = Bundle(url: url), bundle.bundleIdentifier == "com.xyztech.xyzlcu.identity-fixture",
          bundle.object(forInfoDictionaryKey: "XYZLCUTestRunID") is String else {
        fputs("refused: not an owned fixture bundle\n", stderr); exit(1)
    }
    let configuration = NSWorkspace.OpenConfiguration()
    configuration.activates = false
    configuration.hides = false
    configuration.addsToRecentItems = false
    configuration.promptsUserIfNeeded = false
    configuration.arguments = []
    configuration.environment = [:]
    configuration.createsNewApplicationInstance = true
    NSWorkspace.shared.openApplication(at: url, configuration: configuration) { app, error in
        if let error = error { fputs("background fixture launch failed: \(error)\n", stderr); exit(1) }
        guard let app = app else { exit(1) }
        emit(["pid": Int(app.processIdentifier), "bundlePath": app.bundleURL?.path ?? "", "activated": false])
        exit(0)
    }
    RunLoop.main.run()
} else {
    fputs("usage: fixture-host snapshot | launch OWNED_FIXTURE_PATH\n", stderr); exit(1)
}
