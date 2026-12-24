import XCTest
@testable import IdentityProof

final class HybridRoutePolicyTests: XCTestCase {
    func testNamedSessionIsAXOnly() {
        let request = HybridRoutePolicy.Request(namedSession: true, background: true, strictLock: true,
                                                via: "auto", text: "你好", clipboardAllowed: true)
        XCTAssertEqual(HybridRoutePolicy.plan(request), [.accessibility])
        XCTAssertFalse(HybridRoutePolicy.permits(.pid, request: request))
        XCTAssertFalse(HybridRoutePolicy.permits(.hid, request: request))
        XCTAssertFalse(HybridRoutePolicy.permits(.clipboard, request: request))
        XCTAssertFalse(HybridRoutePolicy.permits(.script, request: request))
    }

    func testBackgroundAutoPrefersAXThenPID() {
        let request = HybridRoutePolicy.Request(namedSession: false, background: true, strictLock: true,
                                                via: "auto", text: "hello", axWritable: true, clipboardAllowed: false)
        XCTAssertEqual(HybridRoutePolicy.plan(request), [.accessibility, .pid])
    }

    func testCJKClipboardOnlyWhenAXFailedAndClipboardAllowed() {
        XCTAssertTrue(HybridRoutePolicy.containsCJK("最好的时光"))
        XCTAssertTrue(HybridRoutePolicy.containsNonASCII("café"))
        let allowed = HybridRoutePolicy.Request(namedSession: false, background: true, strictLock: true,
                                                via: "auto", text: "你好", axWritable: false, clipboardAllowed: true)
        XCTAssertEqual(HybridRoutePolicy.plan(allowed), [.accessibility, .pid, .clipboard])
        let denied = HybridRoutePolicy.Request(namedSession: false, background: true, strictLock: true,
                                               via: "auto", text: "你好", axWritable: false, clipboardAllowed: false)
        XCTAssertEqual(HybridRoutePolicy.plan(denied), [.accessibility, .pid])
    }

    func testExplicitUnsafeRoutesAreRefusedInStrictLock() {
        let hid = HybridRoutePolicy.Request(namedSession: false, background: true, strictLock: true, via: "hid")
        XCTAssertEqual(HybridRoutePolicy.plan(hid), [])
        let script = HybridRoutePolicy.Request(namedSession: false, background: false, strictLock: true, via: "script")
        XCTAssertEqual(HybridRoutePolicy.plan(script), [])
        let paste = HybridRoutePolicy.Request(namedSession: false, background: true, strictLock: true,
                                              via: "paste", clipboardAllowed: false)
        XCTAssertEqual(HybridRoutePolicy.plan(paste), [])
    }
}
