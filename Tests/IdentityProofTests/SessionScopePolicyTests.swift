import XCTest
@testable import IdentityProof

final class SessionScopePolicyTests: XCTestCase {
    func testEmptyAllowlistIsUnrestrictedAndUnknownBundleFailsClosed() {
        let open = SessionScopePolicy.Scope()
        XCTAssertTrue(SessionScopePolicy.permitsApp(bundleId: "com.apple.TextEdit", scope: open))
        let scoped = SessionScopePolicy.Scope(allowedBundleIds: ["com.apple.TextEdit"])
        XCTAssertTrue(SessionScopePolicy.permitsApp(bundleId: "com.apple.TextEdit", scope: scoped))
        XCTAssertFalse(SessionScopePolicy.permitsApp(bundleId: "com.apple.Safari", scope: scoped))
        XCTAssertFalse(SessionScopePolicy.permitsApp(bundleId: nil, scope: scoped))
        XCTAssertEqual(SessionScopePolicy.admitTarget(bundleId: "com.apple.Safari", scope: scoped),
                       .failure(.appNotAllowed))
    }

    func testNormalizeRejectsInvalidAndOversizedLists() {
        XCTAssertEqual(SessionScopePolicy.normalize(["not a bundle"]), .failure(.invalidBundle))
        XCTAssertEqual(try SessionScopePolicy.normalize(["com.apple.TextEdit", "com.apple.TextEdit"]).get(),
                       ["com.apple.TextEdit"])
        let many = (0..<33).map { "com.example.app\($0)" }
        XCTAssertEqual(SessionScopePolicy.normalize(many), .failure(.tooManyApps))
    }

    func testClipboardGuardComposesWithNamedSessionAndLock() {
        let scope = SessionScopePolicy.Scope(clipboardWrite: false)
        XCTAssertEqual(
            SessionScopePolicy.admitClipboard(write: true, namedSession: true, strictLock: false,
                                              allowGlobal: false, scope: SessionScopePolicy.Scope()),
            .failure(.namedClipboard))
        XCTAssertEqual(
            SessionScopePolicy.admitClipboard(write: true, namedSession: false, strictLock: true,
                                              allowGlobal: false, scope: SessionScopePolicy.Scope()),
            .failure(.clipboardDenied))
        XCTAssertEqual(
            SessionScopePolicy.admitClipboard(write: true, namedSession: false, strictLock: false,
                                              allowGlobal: false, scope: scope),
            .failure(.clipboardDenied))
        XCTAssertEqual(
            SessionScopePolicy.admitClipboard(write: true, namedSession: false, strictLock: true,
                                              allowGlobal: true, scope: SessionScopePolicy.Scope()),
            .success(()))
    }
}
