import XCTest
@testable import IdentityProof

final class ScopedFilePanelPolicyTests: XCTestCase {
    func testRequiredArrayDistinguishesEmptyFromUnknown() {
        func snapshot(_ count: Int?, _ elements: [String]?, _ finalCount: Int?) -> [String]? {
            ScopedFilePanelPolicy.completeSnapshot(declaredCount: count, elements: elements,
                                                    finalCount: finalCount, maximum: 2)
        }
        XCTAssertEqual(snapshot(0, [], 0), [])
        XCTAssertEqual(snapshot(2, ["a", "b"], 2), ["a", "b"])
        XCTAssertNil(snapshot(nil, [], 0))
        XCTAssertNil(snapshot(0, nil, 0))
        XCTAssertNil(snapshot(0, [], nil))
        XCTAssertNil(snapshot(1, [], 1))
        XCTAssertNil(snapshot(1, ["a"], 0))
        XCTAssertNil(snapshot(0, [], 1))
        XCTAssertNil(snapshot(3, ["a", "b", "c"], 3))
        XCTAssertNil(snapshot(-1, [], -1))
    }

    func testSelectionMatchesEntireSingleObservation() {
        func matches(_ actual: [String], _ expected: [String]) -> Bool {
            ScopedFilePanelPolicy.matchesSelection(actual, expected: expected, equal: ==)
        }
        XCTAssertTrue(matches([], []))
        XCTAssertTrue(matches(["a"], ["a"]))
        XCTAssertFalse(matches(["a"], []))
        XCTAssertFalse(matches([], ["a"]))
        XCTAssertFalse(matches(["a", "b"], ["a"]))
        XCTAssertFalse(matches(["b"], ["a"]))
        XCTAssertFalse(matches(["a", "a"], ["a"]))
        XCTAssertFalse(matches(["b", "a"], ["a", "b"]))
    }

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

    func testContentsModeRejectsAmbiguousOrUnfamiliarProviders() {
        func mode(_ outlines: Int, _ browsers: Int, _ columns: Int) -> ScopedFilePanelPolicy.ContentMode {
            ScopedFilePanelPolicy.contentMode(listViewCount: outlines, columnViewCount: browsers, columnListCount: columns)
        }
        XCTAssertEqual(mode(1, 0, 0), .outline)
        XCTAssertEqual(mode(0, 1, 1), .singleColumn)
        XCTAssertEqual(mode(0, 1, 9), .multipleColumns)
        XCTAssertEqual(mode(0, 1, 65), .unsupported)
        for counts in [(0,0,0), (2,0,0), (1,1,1), (0,2,1), (0,1,0), (0,0,1)] {
            XCTAssertEqual(mode(counts.0, counts.1, counts.2), .unsupported)
        }
    }

    func testAncestorChainRejectsAmbiguityAndUnrelatedDirectories() {
        let paths: [String?] = ["/private", "/private/var", "/private/var/folders", nil]
        XCTAssertEqual(ScopedFilePanelPolicy.ancestorDirectory(selected: paths, excluding: 3), "/private/var/folders")
        XCTAssertEqual(ScopedFilePanelPolicy.ancestorDirectory(selected: [nil, "/private/var/folders", "/private", "/private/var"], excluding: 0), "/private/var/folders")
        XCTAssertNil(ScopedFilePanelPolicy.ancestorDirectory(selected: paths, excluding: 0))
        XCTAssertNil(ScopedFilePanelPolicy.ancestorDirectory(selected: ["/private", "/private", nil], excluding: 2))
        XCTAssertNil(ScopedFilePanelPolicy.ancestorDirectory(selected: ["/tmp/test", "/tmp/test-other", nil], excluding: 2))
        XCTAssertNil(ScopedFilePanelPolicy.ancestorDirectory(selected: ["/private", nil, nil], excluding: 2))
        XCTAssertEqual(ScopedFilePanelPolicy.canonicalDirectory("/var"), ScopedFilePanelPolicy.canonicalDirectory("/private/var"))
        XCTAssertNil(ScopedFilePanelPolicy.canonicalDirectory("/nonexistent-xyzlcu-policy-fixture"))
    }

    func testProviderFileReferenceAndLocalPath() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("fixture.png")
        try Data([1, 2, 3]).write(to: file)
        let reference = try XCTUnwrap((file as NSURL).fileReferenceURL())
        let expected = (file as NSURL).filePathURL?.standardizedFileURL.path
        XCTAssertEqual(ScopedFilePanelPolicy.providerFilePath(file), expected)
        XCTAssertEqual(ScopedFilePanelPolicy.providerFilePath(reference), expected)
        XCTAssertNil(ScopedFilePanelPolicy.providerFilePath(try XCTUnwrap(URL(string: "https://example.com/fixture.png"))))
        XCTAssertNil(ScopedFilePanelPolicy.providerFilePath(try XCTUnwrap(URL(string: "file:///.file/id=0.0/"))))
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
    func testColumnSelectionRequiresUniqueExactFileAndOnlyRealAncestors() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let dir = root.appendingPathComponent("fixtures")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        let file = dir.appendingPathComponent("review.png")
        try Data([1]).write(to: file)
        let other = root.appendingPathComponent("other.png")
        try Data([2]).write(to: other)
        let link = root.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: dir)
        XCTAssertTrue(ScopedFilePanelPolicy.permitsColumnSelection(expectedPath: file.path, selectedPaths: [dir.path, file.path]))
        XCTAssertTrue(ScopedFilePanelPolicy.permitsColumnSelection(expectedPath: file.path, selectedPaths: [file.path]))
        XCTAssertFalse(ScopedFilePanelPolicy.permitsColumnSelection(expectedPath: file.path, selectedPaths: []))
        XCTAssertFalse(ScopedFilePanelPolicy.permitsColumnSelection(expectedPath: file.path, selectedPaths: [file.path, file.path]))
        XCTAssertFalse(ScopedFilePanelPolicy.permitsColumnSelection(expectedPath: file.path, selectedPaths: [file.path, other.path]))
        XCTAssertFalse(ScopedFilePanelPolicy.permitsColumnSelection(expectedPath: file.path, selectedPaths: [file.path, dir.path, dir.path]))
        XCTAssertFalse(ScopedFilePanelPolicy.permitsColumnSelection(expectedPath: file.path, selectedPaths: [file.path, link.path]))
    }
}
