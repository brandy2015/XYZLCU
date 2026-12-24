import XCTest
@testable import IdentityProof

final class MobileControlPolicyTests: XCTestCase {
    typealias P = MobileControlPolicy

    func testParseAndGuideGates() {
        switch P.parseSubcommand("open-url") {
        case .success(let command): XCTAssertEqual(command, .openURL)
        case .failure: XCTFail("open-url")
        }
        switch P.parsePlatform("simulator") {
        case .success(let platform): XCTAssertEqual(platform, .ios)
        case .failure: XCTFail("ios")
        }
        switch P.parsePlatform("adb") {
        case .success(let platform): XCTAssertEqual(platform, .android)
        case .failure: XCTFail("android")
        }
        switch P.admit(subcommand: .tap, guideMode: true, namedSession: false) {
        case .failure(let error): XCTAssertEqual(error, .guideRefused)
        case .success: XCTFail("guide tap")
        }
        switch P.admit(subcommand: .devices, guideMode: true, namedSession: false) {
        case .success: break
        case .failure: XCTFail("guide devices")
        }
        switch P.admit(subcommand: .screenshot, guideMode: false, namedSession: true) {
        case .failure(let error): XCTAssertEqual(error, .namedRefused)
        case .success: XCTFail("named")
        }
    }

    func testAndroidBuilders() {
        switch P.build(platform: .android, subcommand: .devices, device: nil) {
        case .success(let invocation):
            XCTAssertEqual(invocation.argv, ["adb", "devices", "-l"])
        case .failure: XCTFail("adb devices")
        }
        switch P.build(platform: .android, subcommand: .tap, device: "emulator-5554", x: 10, y: 20) {
        case .success(let invocation):
            XCTAssertEqual(invocation.argv, ["adb", "-s", "emulator-5554", "shell", "input", "tap", "10", "20"])
        case .failure: XCTFail("adb tap")
        }
        switch P.build(platform: .android, subcommand: .swipe, device: nil, x: 1, y: 2, x2: 3, y2: 4, durationMs: 250) {
        case .success(let invocation):
            XCTAssertEqual(invocation.arguments.suffix(6), ["swipe", "1", "2", "3", "4", "250"])
        case .failure: XCTFail("adb swipe")
        }
        switch P.build(platform: .android, subcommand: .type, device: nil, text: "hello world") {
        case .success(let invocation):
            XCTAssertEqual(invocation.arguments.last, "hello%sworld")
        case .failure: XCTFail("adb type")
        }
        switch P.build(platform: .android, subcommand: .key, device: nil, key: "enter") {
        case .success(let invocation):
            XCTAssertEqual(invocation.arguments.last, "KEYCODE_ENTER")
        case .failure: XCTFail("adb key")
        }
        switch P.build(platform: .android, subcommand: .openURL, device: nil, url: "https://example.com") {
        case .success(let invocation):
            XCTAssertTrue(invocation.arguments.contains("https://example.com"))
        case .failure: XCTFail("adb url")
        }
        switch P.build(platform: .android, subcommand: .launch, device: nil, app: "com.example.app") {
        case .success(let invocation):
            XCTAssertTrue(invocation.arguments.contains("com.example.app"))
        case .failure: XCTFail("adb launch")
        }
    }

    func testIOSBuildersAndInputRefusal() {
        switch P.build(platform: .ios, subcommand: .devices, device: nil) {
        case .success(let invocation):
            XCTAssertEqual(invocation.argv, ["xcrun", "simctl", "list", "devices", "--json"])
        case .failure: XCTFail("simctl devices")
        }
        switch P.build(platform: .ios, subcommand: .screenshot, device: "booted", output: "/tmp/sim.png") {
        case .success(let invocation):
            XCTAssertEqual(invocation.argv, ["xcrun", "simctl", "io", "booted", "screenshot", "/tmp/sim.png"])
        case .failure: XCTFail("simctl screenshot")
        }
        switch P.build(platform: .ios, subcommand: .openURL, device: nil, url: "https://example.com") {
        case .success(let invocation):
            XCTAssertEqual(invocation.arguments, ["simctl", "openurl", "booted", "https://example.com"])
        case .failure: XCTFail("simctl url")
        }
        switch P.build(platform: .ios, subcommand: .launch, device: nil, app: "com.apple.mobilesafari") {
        case .success(let invocation):
            XCTAssertEqual(invocation.arguments, ["simctl", "launch", "booted", "com.apple.mobilesafari"])
        case .failure: XCTFail("simctl launch")
        }
        switch P.build(platform: .ios, subcommand: .tap, device: "booted", x: 1, y: 2) {
        case .failure(let error): XCTAssertEqual(error, .iosInputUnavailable)
        case .success: XCTFail("simctl has no public tap")
        }
        switch P.build(platform: .ios, subcommand: .tap, device: "booted", x: 1, y: 2, idbEnabled: true) {
        case .success(let invocation):
            XCTAssertEqual(invocation.executable, "idb")
        case .failure: XCTFail("idb tap")
        }
        switch P.build(platform: .android, subcommand: .tap, device: "bad id!", x: 1, y: 2) {
        case .failure(let error): XCTAssertEqual(error, .invalidDevice)
        case .success: XCTFail("bad device")
        }
        switch P.build(platform: .android, subcommand: .openURL, device: nil, url: "javascript:alert(1)") {
        case .failure(let error): XCTAssertEqual(error, .missingURL)
        case .success: XCTFail("bad url")
        }
    }
}
