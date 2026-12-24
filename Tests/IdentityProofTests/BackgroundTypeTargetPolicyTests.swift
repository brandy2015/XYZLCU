import XCTest
@testable import IdentityProof

final class BackgroundTypeTargetPolicyTests: XCTestCase {
    typealias P = BackgroundTypeTargetPolicy
    typealias C = BackgroundTypeTargetPolicy.Candidate

    func testModes() {
        XCTAssertEqual(P.mode(append: false, replace: false), .insert)
        XCTAssertEqual(P.mode(append: true, replace: false), .append)
        XCTAssertEqual(P.mode(append: false, replace: true), .replace)
        XCTAssertEqual(P.mode(append: true, replace: true), .replace)
    }

    func testFocusedEditability() {
        XCTAssertTrue(P.focusedIsEditable(role: "AXTextArea", enabled: true, valueSettable: true, selectedTextSettable: true))
        XCTAssertTrue(P.focusedIsEditable(role: "AXTextField", enabled: true, valueSettable: true, selectedTextSettable: false))
        // Codex background focus can sit on a popup button.
        XCTAssertFalse(P.focusedIsEditable(role: "AXPopUpButton", enabled: true, valueSettable: false, selectedTextSettable: false))
        XCTAssertFalse(P.focusedIsEditable(role: nil, enabled: true, valueSettable: true, selectedTextSettable: true))
        XCTAssertFalse(P.focusedIsEditable(role: "AXTextArea", enabled: false, valueSettable: true, selectedTextSettable: true))
        XCTAssertTrue(P.focusedIsEditable(role: "AXGroup", enabled: true, valueSettable: false, selectedTextSettable: true))
        XCTAssertFalse(P.focusedIsEditable(role: "AXWebArea", enabled: true, valueSettable: false, selectedTextSettable: false))
    }

    func testFallbackPrefersComposerTextArea() {
        let search = C(role: "AXSearchField", enabled: true, focused: false, settable: true, width: 200, height: 24, label: "搜索")
        let composer = C(role: "AXTextArea", enabled: true, focused: false, settable: true, width: 450, height: 18, label: "提示词")
        let button = C(role: "AXPopUpButton", enabled: true, focused: true, settable: false, width: 80, height: 20, label: "输入框操作")
        XCTAssertEqual(P.bestCandidate([search, button, composer]), 2)
    }

    func testFallbackPrefersFocusedField() {
        let a = C(role: "AXTextArea", enabled: true, focused: false, settable: true, width: 700, height: 40, label: "")
        let b = C(role: "AXTextField", enabled: true, focused: true, settable: true, width: 120, height: 20, label: "")
        XCTAssertEqual(P.bestCandidate([a, b]), 1)
    }

    func testFallbackRejectsDisabledHiddenAndNonText() {
        let disabled = C(role: "AXTextArea", enabled: false, focused: false, settable: true, width: 400, height: 30, label: "")
        let hidden = C(role: "AXTextField", enabled: true, focused: false, settable: true, width: 0, height: 0, label: "")
        let popup = C(role: "AXPopUpButton", enabled: true, focused: false, settable: false, width: 100, height: 20, label: "")
        XCTAssertNil(P.bestCandidate([disabled, hidden, popup]))
        XCTAssertNil(P.bestCandidate([]))
    }
}
