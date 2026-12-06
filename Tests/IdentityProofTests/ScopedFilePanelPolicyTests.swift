import XCTest
@testable import IdentityProof

final class ScopedFilePanelPolicyTests: XCTestCase {
    func testOnlyOneExplicitOwnedVisibleSheet() {
        func allowed(_ count: Int = 1, _ id: Bool = true, _ pid: Bool = true,
                     _ parent: Bool = true, _ distinct: Bool = true, _ visible: Bool = true) -> Bool {
            ScopedFilePanelPolicy.permitsSheet(count: count, correctIdentifier: id,
                sameProcess: pid, directParent: parent, distinctWindow: distinct,
                visibleOwnedWindow: visible)
        }
        XCTAssertTrue(allowed())
        XCTAssertFalse(allowed(0))
        XCTAssertFalse(allowed(2))
        XCTAssertFalse(allowed(1, false))
        XCTAssertFalse(allowed(1, true, false))
        XCTAssertFalse(allowed(1, true, true, false))
        XCTAssertFalse(allowed(1, true, true, true, false))
        XCTAssertFalse(allowed(1, true, true, true, true, false))
    }

    func testSelectionReadbackDoesNotImplyConfirmation() {
        XCTAssertEqual(ScopedFilePanelPolicy.selectionState(selectedCount: 0, pathCount: 0, confirmEnabled: false), "empty")
        XCTAssertEqual(ScopedFilePanelPolicy.selectionState(selectedCount: 1, pathCount: 1, confirmEnabled: false), "singlePathButConfirmationDisabled")
        XCTAssertEqual(ScopedFilePanelPolicy.selectionState(selectedCount: 1, pathCount: 1, confirmEnabled: true), "singlePathAndEnabled")
        XCTAssertEqual(ScopedFilePanelPolicy.selectionState(selectedCount: 1, pathCount: 0, confirmEnabled: true), "unprovenPath")
        XCTAssertEqual(ScopedFilePanelPolicy.selectionState(selectedCount: 2, pathCount: 2, confirmEnabled: true), "multiple")
    }

    func testExactAbsoluteFilePathRequired() {
        let expected = "/tmp/approved/review.png"
        func allowed(_ paths: [String?], name: String? = "review.png",
                     regular: Bool = true, link: Bool = false) -> Bool {
            ScopedFilePanelPolicy.permitsConfirmation(expectedPath: expected, name: name,
                selectedPaths: paths, regularFile: regular, symbolicLink: link)
        }
        XCTAssertTrue(allowed([expected]))
        XCTAssertFalse(allowed([nil]))
        XCTAssertFalse(allowed([]))
        XCTAssertFalse(allowed([expected, expected]))
        XCTAssertFalse(allowed(["/tmp/other/review.png"]))
        XCTAssertFalse(allowed(["review.png"]))
        XCTAssertFalse(allowed([expected], name: "other.png"))
        XCTAssertFalse(allowed([expected], regular: false))
        XCTAssertFalse(allowed([expected], link: true))
    }
}
