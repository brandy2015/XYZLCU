import XCTest
@testable import IdentityProof

final class BackgroundClickSelectorPolicyTests: XCTestCase {
    typealias P = BackgroundClickSelectorPolicy

    func testCompactRoleNormalizesToAXRole() {
        XCTAssertEqual(P.normalizeRole("Button"), "AXButton")
        XCTAssertEqual(P.normalizeRole("AXButton"), "AXButton")
        XCTAssertEqual(P.normalizeRole("textarea"), "AXTextArea")
    }

    func testIdentifierIsNotTreatedAsTitle() {
        switch P.parse(role: nil, title: nil, identifier: "save-btn", ref: nil, contains: false, index: 1) {
        case .success(let selector):
            XCTAssertEqual(selector.identifier, "save-btn")
            XCTAssertNil(selector.title)
        case .failure:
            XCTFail("identifier selector")
        }
        let button = P.Candidate(role: "AXButton", title: "Save", identifier: "save-btn", actions: ["AXPress"])
        let decoy = P.Candidate(role: "AXButton", title: "save-btn", identifier: "other", actions: ["AXPress"])
        XCTAssertTrue(P.matches(button, selector: .init(identifier: "save-btn")))
        XCTAssertFalse(P.matches(decoy, selector: .init(identifier: "save-btn")))
    }

    func testClickableButtonWinsOverStaticLabel() {
        let label = P.Candidate(role: "AXStaticText", title: "Save", actions: [])
        let button = P.Candidate(role: "AXButton", title: "Save", actions: ["AXPress"])
        switch P.select([label, button], selector: .init(title: "Save", contains: false)) {
        case .success(let index):
            XCTAssertEqual(index, 1)
        case .failure:
            XCTFail("should pick the pressable Save button")
        }
    }

    func testMissingClickTargetIsNotAnInputError() {
        switch P.select([], selector: .init(role: "AXButton", title: "Save")) {
        case .failure(let error):
            XCTAssertEqual(error, .notFound)
            XCTAssertTrue(P.notFoundMessage(selector: .init(role: "AXButton"), visited: 12).contains("可点击"))
        case .success:
            XCTFail("empty search")
        }
    }

    func testRoleOnlyAmbiguousWhenTwoPressableButtons() {
        let a = P.Candidate(role: "AXButton", title: "A", actions: ["AXPress"])
        let b = P.Candidate(role: "AXButton", title: "B", actions: ["AXPress"])
        switch P.select([a, b], selector: .init(role: "Button")) {
        case .failure(let error): XCTAssertEqual(error, .ambiguous)
        case .success: XCTFail("two buttons need a title or index")
        }
        switch P.select([a, b], selector: .init(role: "AXButton", index: 2)) {
        case .success(let index): XCTAssertEqual(index, 1)
        case .failure: XCTFail("index 2")
        }
    }
}
