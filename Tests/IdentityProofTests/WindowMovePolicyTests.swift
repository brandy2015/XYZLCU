import XCTest
@testable import IdentityProof

final class WindowMovePolicyTests: XCTestCase {
    typealias Policy = WindowMovePolicy
    private let original = CGRect(x: 10, y: 30, width: 512, height: 340)
    private let screens = [CGRect(x: 0, y: 0, width: 1440, height: 900),
                           CGRect(x: -1600, y: -300, width: 1440, height: 900)]

    func testNegativeCoordinatesAndOneAxisResize() throws {
        let plan = try Policy.plan(from: original, x: -1200, y: -245, width: 600, height: nil, displays: screens)
        XCTAssertTrue(plan.moves && plan.resizes)
        XCTAssertEqual(plan.positioned, CGRect(x: -1200, y: -245, width: 512, height: 340))
        XCTAssertEqual(plan.target, CGRect(x: -1200, y: -245, width: 600, height: 340))
        let resize = try Policy.plan(from: original, x: 10, y: 30, width: nil, height: 350, displays: screens)
        XCTAssertFalse(resize.moves)
        XCTAssertEqual(resize.target.width, original.width)
    }

    func testNoOpAndRescuingAnAlreadyLostWindow() throws {
        let noChange = try Policy.plan(from: original, x: 10, y: 30, width: 512, height: nil, displays: screens)
        XCTAssertFalse(noChange.moves || noChange.resizes)
        let lost = original.offsetBy(dx: -20_000, dy: 0)
        XCTAssertTrue(try Policy.plan(from: lost, x: 35, y: 46, width: nil, height: nil, displays: screens).moves)
    }

    func testHeadroomAndInvalidSizes() {
        for invalid: CGFloat in [0, -1, 0.5, .nan, .infinity, CGFloat(Int32.max)] {
            XCTAssertThrowsError(try Policy.plan(from: original, x: 24, y: 36, width: invalid, height: nil, displays: screens)) {
                XCTAssertEqual($0 as? Policy.Failure, .invalid)
            }
            XCTAssertThrowsError(try Policy.plan(from: original, x: 24, y: 36, width: nil, height: invalid, displays: screens))
        }
        XCTAssertThrowsError(try Policy.plan(from: .zero, x: 0, y: 0, width: 30, height: 40, displays: screens))
        XCTAssertThrowsError(try Policy.plan(from: original, x: .nan, y: 0, width: nil, height: nil, displays: screens))
        XCTAssertThrowsError(try Policy.plan(from: original, x: 0, y: .infinity, width: nil, height: nil, displays: screens))
    }

    func testPartialEdgeButNotDisplayGapOrMissingScreen() {
        XCTAssertTrue(Policy.reachable(CGRect(x: 1408, y: 884, width: 412, height: 900), on: screens))
        XCTAssertFalse(Policy.reachable(CGRect(x: 1409, y: 884, width: 412, height: 900), on: screens))
        XCTAssertFalse(Policy.reachable(CGRect(x: 60, y: 885, width: 412, height: 900), on: screens))
        XCTAssertFalse(Policy.reachable(CGRect(x: -135, y: 0, width: 110, height: 150), on: screens))
        XCTAssertFalse(Policy.reachable(CGRect(x: 3, y: -100, width: 200, height: 500), on: screens))
        XCTAssertFalse(Policy.reachable(original, on: []))
    }

    func testNoLostIntermediateOrFinalWindow() {
        let screen = [screens[0]]
        // Moving first could strand the old window even if a later resize would rescue it.
        for (x, width): (CGFloat, CGFloat) in [(-600, 800), (-380, 290)] {
            XCTAssertThrowsError(try Policy.plan(from: original, x: x, y: 50, width: width, height: nil, displays: screen)) {
                XCTAssertEqual($0 as? Policy.Failure, .unreachable)
            }
        }
    }

    func testBoundedReadbackTolerance() {
        XCTAssertTrue(Policy.matches(original, original.offsetBy(dx: 0.6, dy: -0.9)))
        XCTAssertFalse(Policy.matches(original, original.offsetBy(dx: 1, dy: 0)))
        XCTAssertFalse(Policy.matches(original, original.insetBy(dx: 0.5, dy: 0)))
        XCTAssertFalse(Policy.matches(original, .null))
        XCTAssertFalse(Policy.matches(.zero, .zero))
    }

    func testOnlyTheOldFrameMayDelayVerification() {
        let next = original.offsetBy(dx: 20, dy: -10)
        let other = original.offsetBy(dx: 11, dy: 8)
        for ax in [original, next] {
            for server in [original, next] {
                XCTAssertEqual(Policy.readback(ax: ax, server: server, expected: next, previous: original),
                               ax == next && server == next ? .verified : .pending)
            }
            XCTAssertEqual(Policy.readback(ax: ax, server: other, expected: next, previous: original), .changed)
            XCTAssertEqual(Policy.readback(ax: other, server: ax, expected: next, previous: original), .changed)
        }
        XCTAssertEqual(Policy.readback(ax: original, server: next, expected: next, previous: nil), .changed)
    }
}
