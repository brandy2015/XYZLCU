import XCTest
@testable import IdentityProof

final class LanePolicyTests: XCTestCase {
    func testDefaultLaneKeepsLegacyLockPath() {
        switch LanePolicy.normalize(nil) {
        case .success(let lane):
            XCTAssertEqual(lane, "default")
            XCTAssertTrue(LanePolicy.isDefault(lane))
            XCTAssertEqual(LanePolicy.lockRelativePath(lane: lane), "lock.json")
        case .failure:
            XCTFail("default lane")
        }
        switch LanePolicy.normalize("Agent_1") {
        case .success(let lane):
            XCTAssertEqual(lane, "agent_1")
            XCTAssertEqual(LanePolicy.lockRelativePath(lane: lane), "lanes/agent_1/lock.json")
        case .failure:
            XCTFail("named lane")
        }
        switch LanePolicy.normalize("Bad Name") {
        case .failure(let error): XCTAssertEqual(error, .invalidName)
        case .success: XCTFail("spaces refused")
        }
    }

    func testTwoLanesCannotShareTheSameWindow() {
        let held = [LanePolicy.Binding(lane: "alpha", pid: 42, windowId: 9)]
        switch LanePolicy.admit(lane: "beta", pid: 42, windowId: 9, existing: held) {
        case .failure(let error): XCTAssertEqual(error, .windowBusy)
        case .success: XCTFail("same window")
        }
        switch LanePolicy.admit(lane: "alpha", pid: 42, windowId: 9, existing: held) {
        case .success: break
        case .failure: XCTFail("owner may continue")
        }
        switch LanePolicy.admit(lane: "beta", pid: 42, windowId: 10, existing: held) {
        case .success: break
        case .failure: XCTFail("different window")
        }
    }

    func testCloneLabelIncludesLaneName() {
        XCTAssertEqual(LanePolicy.cloneKey(base: "app:textedit", lane: "default"), "app:textedit")
        XCTAssertEqual(LanePolicy.cloneKey(base: "app:textedit", lane: "alpha"), "app:textedit#lane:alpha")
        XCTAssertEqual(LanePolicy.cloneLabel(appLabel: "TextEdit", lane: "alpha"), "TextEdit · alpha")
        XCTAssertEqual(LanePolicy.cloneLabel(appLabel: "TextEdit", lane: "default"), "TextEdit")
    }
}
