import XCTest
@testable import IdentityProof

final class FocusRestoreGuardTests: XCTestCase {
    func testVisibleWindowIsAvailableWithoutRestore() {
        let sample = FocusRestoreGuard.WindowSample(
            exists: true, ownerMatches: true, processBirthMatches: true, layerZero: true,
            onscreen: true, minimized: false, emptyBounds: false)
        XCTAssertEqual(FocusRestoreGuard.decide(sample: sample, restoreRequested: false), .available)
        XCTAssertTrue(FocusRestoreGuard.admitsAction(sample: sample, restoreRequested: false))
    }

    func testMinimizedWindowRefusesWithoutRestoreFlag() {
        let sample = FocusRestoreGuard.WindowSample(
            exists: true, ownerMatches: true, processBirthMatches: true, layerZero: true,
            onscreen: false, minimized: true, emptyBounds: false)
        XCTAssertEqual(FocusRestoreGuard.decide(sample: sample, restoreRequested: false), .unavailable)
        XCTAssertFalse(FocusRestoreGuard.admitsAction(sample: sample, restoreRequested: false))
    }

    func testMinimizedWindowAdmitsExplicitUnminimizeRestore() {
        let sample = FocusRestoreGuard.WindowSample(
            exists: true, ownerMatches: true, processBirthMatches: true, layerZero: true,
            onscreen: false, minimized: true, emptyBounds: false)
        XCTAssertEqual(FocusRestoreGuard.decide(sample: sample, restoreRequested: true), .restoreThenAct)
        XCTAssertTrue(FocusRestoreGuard.admitsAction(sample: sample, restoreRequested: true))
    }

    func testClosedOrForeignWindowStaysUnavailableEvenWithRestore() {
        let closed = FocusRestoreGuard.WindowSample(
            exists: false, ownerMatches: true, processBirthMatches: true, layerZero: true,
            onscreen: false, minimized: true, emptyBounds: false)
        XCTAssertEqual(FocusRestoreGuard.decide(sample: closed, restoreRequested: true), .unavailable)
        let foreign = FocusRestoreGuard.WindowSample(
            exists: true, ownerMatches: false, processBirthMatches: true, layerZero: true,
            onscreen: false, minimized: true, emptyBounds: false)
        XCTAssertEqual(FocusRestoreGuard.decide(sample: foreign, restoreRequested: true), .unavailable)
    }
}
