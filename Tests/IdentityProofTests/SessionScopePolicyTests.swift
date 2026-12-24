import XCTest
@testable import IdentityProof

/// `Result<Void, Failure>` is not Equatable on macOS Swift, so compare a
/// normalized description instead.
private func describe(_ result: Result<Void, SessionScopePolicy.Failure>) -> String {
    switch result {
    case .success: return "success"
    case .failure(let error): return "failure(\(error.rawValue))"
    }
}

final class SessionScopePolicyTests: XCTestCase {
    func testEmptyAllowlistIsUnrestrictedAndUnknownBundleFailsClosed() {
        let open = SessionScopePolicy.Scope()
        XCTAssertTrue(SessionScopePolicy.permitsApp(bundleId: "com.apple.TextEdit", scope: open))
        let scoped = SessionScopePolicy.Scope(allowedBundleIds: ["com.apple.TextEdit"])
        XCTAssertTrue(SessionScopePolicy.permitsApp(bundleId: "com.apple.TextEdit", scope: scoped))
        XCTAssertFalse(SessionScopePolicy.permitsApp(bundleId: "com.apple.Safari", scope: scoped))
        XCTAssertFalse(SessionScopePolicy.permitsApp(bundleId: nil, scope: scoped))
        XCTAssertEqual(describe(SessionScopePolicy.admitTarget(bundleId: "com.apple.Safari", scope: scoped)),
                       "failure(\(SessionScopePolicy.Failure.appNotAllowed.rawValue))")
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
        let denied = "failure(\(SessionScopePolicy.Failure.clipboardDenied.rawValue))"
        XCTAssertEqual(
            describe(SessionScopePolicy.admitClipboard(write: true, namedSession: true, strictLock: false,
                                              allowGlobal: false, scope: SessionScopePolicy.Scope())),
            "failure(\(SessionScopePolicy.Failure.namedClipboard.rawValue))")
        XCTAssertEqual(
            describe(SessionScopePolicy.admitClipboard(write: true, namedSession: false, strictLock: true,
                                              allowGlobal: false, scope: SessionScopePolicy.Scope())),
            denied)
        XCTAssertEqual(
            describe(SessionScopePolicy.admitClipboard(write: true, namedSession: false, strictLock: false,
                                              allowGlobal: false, scope: scope)),
            denied)
        XCTAssertEqual(
            describe(SessionScopePolicy.admitClipboard(write: true, namedSession: false, strictLock: true,
                                              allowGlobal: true, scope: SessionScopePolicy.Scope())),
            "success")
    }
}
