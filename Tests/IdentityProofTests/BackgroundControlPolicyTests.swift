import XCTest
@testable import IdentityProof

final class BackgroundControlPolicyTests: XCTestCase {
    typealias P = BackgroundControlPolicy

    func testMinimizedWindowsRefuseUnlessRestoreRequested() {
        switch P.planRestore(minimized: true, restoreRequested: false) {
        case .failure(let error):
            XCTAssertEqual(error, .minimized)
        case .success:
            XCTFail("minimized windows must refuse by default")
        }
        switch P.planRestore(minimized: true, restoreRequested: true) {
        case .success(let plan):
            XCTAssertTrue(plan.needsRestore)
            XCTAssertTrue(plan.reMinimizeAfter)
        case .failure:
            XCTFail("explicit restore must be admitted")
        }
        switch P.planRestore(minimized: false, restoreRequested: false) {
        case .success(let plan):
            XCTAssertFalse(plan.needsRestore)
        case .failure:
            XCTFail("visible windows need no restore")
        }
    }

    func testTargetAndClickActions() {
        switch P.admitTarget(hasApp: false, hasPID: false, hasWindowID: false, hasLock: false) {
        case .failure(let error): XCTAssertEqual(error, .missingTarget)
        case .success: XCTFail("missing target")
        }
        switch P.admitTarget(hasApp: true, hasPID: false, hasWindowID: false, hasLock: false) {
        case .success: break
        case .failure: XCTFail("app target")
        }
        XCTAssertEqual(P.clickAction(right: false, confirm: false, actions: ["AXPress"]), .press)
        XCTAssertEqual(P.clickAction(right: true, confirm: false, actions: ["AXShowMenu"]), .showMenu)
        XCTAssertEqual(P.clickAction(right: false, confirm: true, actions: ["AXConfirm"]), .confirm)
        XCTAssertEqual(P.clickAction(right: false, confirm: false, actions: ["AXRaise"]), .unavailable)
    }

    func testNamedSessionsStayAXOnlyAndHIDIsRefusedInBackground() {
        switch P.admitRoute(via: "auto", namedSession: true, background: true) {
        case .success(let routes): XCTAssertEqual(routes, ["ax"])
        case .failure: XCTFail("named auto")
        }
        switch P.admitRoute(via: "pid", namedSession: true, background: true) {
        case .failure(let error): XCTAssertEqual(error, .namedPIDRefused)
        case .success: XCTFail("named pid")
        }
        switch P.admitRoute(via: "hid", namedSession: false, background: true) {
        case .failure(let error): XCTAssertEqual(error, .hidRefused)
        case .success: XCTFail("background hid")
        }
        switch P.admitRoute(via: "auto", namedSession: false, background: true) {
        case .success(let routes): XCTAssertEqual(routes, ["ax", "pid"])
        case .failure: XCTFail("background auto")
        }
    }

    func testScrollRoutePrefersAXThenPID() {
        XCTAssertEqual(P.scrollRoute(axWritable: true, namedSession: false, via: "auto"), .axScrollbar)
        XCTAssertEqual(P.scrollRoute(axWritable: false, namedSession: false, via: "auto"), .pidWheel)
        XCTAssertEqual(P.scrollRoute(axWritable: false, namedSession: true, via: "auto"), .refused)
        XCTAssertEqual(P.scrollRoute(axWritable: false, namedSession: false, via: "ax"), .refused)
        XCTAssertEqual(P.scrollRoute(axWritable: true, namedSession: false, via: "pid"), .pidWheel)
    }

    func testUniqueSelector() {
        switch P.uniqueMatchCount(1) {
        case .success: break
        case .failure: XCTFail("unique")
        }
        switch P.uniqueMatchCount(0) {
        case .failure(let error): XCTAssertEqual(error, .actionUnavailable)
        case .success: XCTFail("zero")
        }
        switch P.uniqueMatchCount(2) {
        case .failure(let error): XCTAssertEqual(error, .selectorAmbiguous)
        case .success: XCTFail("ambiguous")
        }
    }
}
