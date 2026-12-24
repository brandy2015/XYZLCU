import XCTest
@testable import IdentityProof

final class BrowserDOMPolicyTests: XCTestCase {
    typealias P = BrowserDOMPolicy

    func testSubcommandsAndPorts() {
        switch P.parseSubcommand("query") {
        case .success(let command): XCTAssertEqual(command, .query)
        case .failure: XCTFail("query")
        }
        switch P.parseSubcommand("hack") {
        case .failure(let error): XCTAssertEqual(error, .unknownSubcommand)
        case .success: XCTFail("unknown")
        }
        switch P.parsePort("9222") {
        case .success(let port): XCTAssertEqual(port, 9222)
        case .failure: XCTFail("port")
        }
        switch P.parsePort("70000") {
        case .failure(let error): XCTAssertEqual(error, .invalidPort)
        case .success: XCTFail("bad port")
        }
        XCTAssertTrue(P.isLoopbackHost("127.0.0.1"))
        XCTAssertTrue(P.isLoopbackHost("localhost"))
        XCTAssertFalse(P.isLoopbackHost("8.8.8.8"))
        XCTAssertEqual(P.discoverPorts(explicit: 9333), [9333])
        XCTAssertEqual(P.discoverPorts(explicit: nil), P.defaultCDPPorts)
    }

    func testGuideNamedScopeAndSafariGates() {
        switch P.admit(subcommand: .click, guideMode: true, namedSession: false,
                       safariEnabled: true, allowEval: false, browser: .chrome,
                       bundleId: "com.google.Chrome", allowedBundleIds: []) {
        case .failure(let error): XCTAssertEqual(error, .guideRefused)
        case .success: XCTFail("guide click")
        }
        switch P.admit(subcommand: .query, guideMode: true, namedSession: false,
                       safariEnabled: true, allowEval: false, browser: .chrome,
                       bundleId: "com.google.Chrome", allowedBundleIds: []) {
        case .success: break
        case .failure: XCTFail("guide query")
        }
        switch P.admit(subcommand: .type, guideMode: false, namedSession: true,
                       safariEnabled: true, allowEval: false, browser: .chrome,
                       bundleId: "com.google.Chrome", allowedBundleIds: []) {
        case .failure(let error): XCTAssertEqual(error, .namedMutation)
        case .success: XCTFail("named type")
        }
        switch P.admit(subcommand: .status, guideMode: false, namedSession: false,
                       safariEnabled: true, allowEval: false, browser: .chrome,
                       bundleId: "com.google.Chrome", allowedBundleIds: ["com.apple.Safari"]) {
        case .failure(let error): XCTAssertEqual(error, .scopeDenied)
        case .success: XCTFail("scope")
        }
        switch P.admit(subcommand: .status, guideMode: false, namedSession: false,
                       safariEnabled: false, allowEval: false, browser: .safari,
                       bundleId: "com.apple.Safari", allowedBundleIds: []) {
        case .failure(let error): XCTAssertEqual(error, .safariDisabled)
        case .success: XCTFail("safari")
        }
        switch P.admit(subcommand: .eval, guideMode: false, namedSession: false,
                       safariEnabled: true, allowEval: false, browser: .chrome,
                       bundleId: "com.google.Chrome", allowedBundleIds: []) {
        case .failure(let error): XCTAssertEqual(error, .evalDisabled)
        case .success: XCTFail("eval")
        }
        XCTAssertTrue(P.safariEnabled(flag: true, env: nil))
        XCTAssertTrue(P.safariEnabled(flag: false, env: "1"))
        XCTAssertFalse(P.safariEnabled(flag: false, env: nil))
        XCTAssertEqual(P.classify(bundleId: "com.apple.Safari", appName: nil), .safari)
        XCTAssertEqual(P.classify(bundleId: "com.google.Chrome", appName: nil), .chrome)
    }

    func testSelectorRequiredForQuery() {
        switch P.requireSelector(nil, subcommand: .query) {
        case .failure(let error): XCTAssertEqual(error, .missingSelector)
        case .success: XCTFail("selector")
        }
        switch P.requireSelector("#save", subcommand: .click) {
        case .success(let selector): XCTAssertEqual(selector, "#save")
        case .failure: XCTFail("click selector")
        }
        switch P.requireSelector(nil, subcommand: .status) {
        case .success: break
        case .failure: XCTFail("status")
        }
    }
}
