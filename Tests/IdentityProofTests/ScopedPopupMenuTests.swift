import XCTest
@testable import IdentityProof

final class ScopedPopupMenuTests: XCTestCase {
    func testExplicitMenuMustBeUnique() {
        XCTAssertEqual(ScopedPopupMenu.root(explicit: [2, 2], before: [1], after: [1, 2],
                                           equal: ==, anchored: { _ in false }), 2)
        XCTAssertNil(ScopedPopupMenu.root(explicit: [2, 3], before: [], after: [2, 3],
                                         equal: ==, anchored: { _ in true }))
    }

    func testDetachedMenuRequiresUniqueNewAnchoredWindowChild() {
        XCTAssertEqual(ScopedPopupMenu.root(explicit: [], before: [], after: [2],
                                            equal: ==, anchored: { $0 == 2 }), 2)
        XCTAssertNil(ScopedPopupMenu.root(explicit: [], before: [], after: [2, 3],
                                          equal: ==, anchored: { _ in true }))
        XCTAssertNil(ScopedPopupMenu.root(explicit: [], before: [2], after: [2],
                                          equal: ==, anchored: { _ in true }))
        XCTAssertNil(ScopedPopupMenu.root(explicit: [], before: [], after: [2],
                                          equal: ==, anchored: { _ in false }))
    }

    typealias E = ScopedPopupMenu.Entry<Int>
    func menu(_ children: [Int]) -> E {
        E(node: 1, role: "AXMenu", title: "", enabled: true, children: children)
    }
    func entry(_ id: Int, _ title: String, enabled: Bool = true, children: [Int] = []) -> E {
        E(node: id, role: "AXMenuItem", title: title, enabled: enabled, children: children)
    }
    func select(_ nodes: [Int: E], title: String = "1 年") -> Int? {
        ScopedPopupMenu.item(in: 1, title: title, equal: ==, read: { nodes[$0] })
    }

    func testExactTitleAvoidsSubstringMatch() {
        XCTAssertEqual(select([1: menu([2, 3]), 2: entry(2, "11 年"), 3: entry(3, "1 年")]), 3)
        XCTAssertNil(select([1: menu([2]), 2: entry(2, "11 年")]))
    }
    func testDuplicateAndDisabledItemsRefused() {
        XCTAssertNil(select([1: menu([2, 3]), 2: entry(2, "1 年"), 3: entry(3, "1 年")]))
        XCTAssertNil(select([1: menu([2]), 2: entry(2, "1 年", enabled: false)]))
        XCTAssertNil(select([1: menu([2, 3]), 2: entry(2, "1 年"), 3: entry(3, "1 年", enabled: false)]))
    }
    func testUnprovenNodeOrForeignWindowFailsClosed() {
        XCTAssertNil(select([1: menu([2, 3]), 2: entry(2, "1 年")]))
        XCTAssertNil(select([1: menu([2, 3]), 2: entry(2, "1 年"),
                             3: E(node: 3, role: "AXWindow", title: "", enabled: true, children: [])]))
    }
    func testRequiredReadFailureAfterMatchingItemPropagates() {
        enum ReadFailure: Error { case incomplete }
        XCTAssertThrowsError(try ScopedPopupMenu.item(in: 1, title: "1 年", equal: ==) { node -> E? in
            switch node {
            case 1: return menu([2, 3])
            case 2: return entry(2, "1 年")
            default: throw ReadFailure.incomplete
            }
        }) { error in
            XCTAssertTrue(error is ReadFailure)
        }
    }

    func testNestedSubmenuNotAuthorizedAndCyclesBounded() {
        XCTAssertNil(select([1: menu([2]), 2: entry(2, "submenu", children: [3]), 3: entry(3, "1 年")]))
        XCTAssertEqual(select([1: menu([1, 2]), 2: entry(2, "1 年")]), 2)
        XCTAssertNil(select([1: menu(Array(2...4097))]))
    }
}
