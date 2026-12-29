import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// Executes unified `xyzlcu mobile` commands built by MobileControlPolicy.

func executeMobileCommand() throws {
    let subRaw = args.first
    if subRaw != nil { args.removeFirst() }
    let subcommand: MobileControlPolicy.Subcommand
    switch MobileControlPolicy.parseSubcommand(subRaw ?? "devices") {
    case .failure(let error): try failPolicy("mobile refused: \(error.rawValue)", code: 4, policy: error.rawValue)
    case .success(let value): subcommand = value
    }
    let platform: MobileControlPolicy.Platform
    switch MobileControlPolicy.parsePlatform(option("--platform") ?? inferMobilePlatform()) {
    case .failure(let error): try failPolicy("mobile refused: \(error.rawValue)", code: 4, policy: error.rawValue)
    case .success(let value):
        guard let value else {
            try failPolicy("mobile requires --platform ios|android", code: 4,
                           policy: MobileControlPolicy.Failure.unknownPlatform.rawValue)
        }
        platform = value
    }
    let guideMode = try currentGuideMode()
    switch MobileControlPolicy.admit(subcommand: subcommand, guideMode: guideMode,
                                     namedSession: namedAgentSession != nil) {
    case .failure(let error): try failPolicy("mobile refused: \(error.rawValue)", code: 6, policy: error.rawValue)
    case .success: break
    }
    let device = option("--device") ?? option("--udid") ?? option("--serial")
    let output = try pathOption("--out", "-o")
    let x = try optionalDouble(option("--x") ?? firstNumericArg())
    let y = try optionalDouble(option("--y") ?? firstNumericArg())
    let x2 = try optionalDouble(option("--x2") ?? firstNumericArg())
    let y2 = try optionalDouble(option("--y2") ?? firstNumericArg())
    let duration = option("--duration").flatMap(Int.init)
    let text = option("--text") ?? (subcommand == .type ? args.joined(separator: " ") : nil)
    let key = option("--query") ?? (subcommand == .key ? args.first : nil)
    let url = option("--url") ?? (subcommand == .openURL ? args.first : nil)
    let app = option("--bundle") ?? option("--package") ?? (subcommand == .launch ? args.first : nil)
    try rejectUnknownOptions("mobile")

    let idb = ["1", "true", "on", "yes"].contains((envv("XYZLCU_MOBILE_IDB") ?? "").lowercased())
    let invocation: MobileControlPolicy.Invocation
    switch MobileControlPolicy.build(platform: platform, subcommand: subcommand, device: device,
                                     x: x, y: y, x2: x2, y2: y2, durationMs: duration,
                                     text: text, key: key, url: url, app: app, output: output,
                                     idbEnabled: idb) {
    case .failure(let error):
        try failPolicy("mobile refused: \(error.rawValue)", code: 4, policy: error.rawValue)
    case .success(let value):
        invocation = value
    }

    if subcommand == .screenshot, platform == .android, let output {
        let (code, data, err) = try runProcess(invocation.executable, invocation.arguments, timeout: 20)
        if code != 0 {
            try fail("adb screenshot failed: \(String(decoding: err, as: UTF8.self))", code: 4)
        }
        try data.write(to: URL(fileURLWithPath: output), options: .atomic)
        var receipt = MobileControlPolicy.receipt(invocation, guideMode: guideMode)
        receipt["ok"] = true
        receipt["path"] = output
        receipt["bytes"] = data.count
        out(receipt)
        return
    }

    let (code, stdout, stderr) = try runProcess(invocation.executable, invocation.arguments, timeout: 20)
    var receipt = MobileControlPolicy.receipt(invocation, guideMode: guideMode)
    receipt["ok"] = code == 0
    receipt["exit"] = Int(code)
    if subcommand == .screenshot, platform == .ios, let output {
        receipt["path"] = output
    } else if let text = String(data: stdout, encoding: .utf8), !text.isEmpty {
        if subcommand == .devices, let obj = try? JSONSerialization.jsonObject(with: stdout) {
            receipt["devices"] = obj
        } else {
            receipt["stdout"] = String(text.prefix(8000))
        }
    }
    if code != 0 {
        receipt["stderr"] = String(decoding: stderr, as: UTF8.self)
        out(receipt)
        try fail("mobile \(subcommand.rawValue) failed", code: 4)
    }
    out(receipt)
}

func inferMobilePlatform() -> String? {
    if FileManager.default.isExecutableFile(atPath: "/usr/bin/xcrun") { return "ios" }
    return nil
}

func optionalDouble(_ raw: String?) throws -> Double? {
    guard let raw else { return nil }
    return try dbl(raw)
}

func firstNumericArg() -> String? {
    guard let first = args.first, Double(first) != nil else { return nil }
    args.removeFirst()
    return first
}
