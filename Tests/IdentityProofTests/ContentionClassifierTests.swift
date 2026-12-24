import XCTest
@testable import IdentityProof

final class ContentionClassifierTests: XCTestCase {
    func testBackgroundUserPointerDriftDoesNotFailAssert() {
        let sample = ContentionClassifier.Sample(
            beforePid: 10, afterPid: 10, beforeX: 100, beforeY: 200,
            afterX: 106, afterY: 203, globalEventsPosted: 0,
            xyzlcuMovedCursor: false, background: true)
        XCTAssertEqual(ContentionClassifier.classify(sample), .userPointer)
        XCTAssertFalse(ContentionClassifier.assertFails(sample))
        XCTAssertTrue(ContentionClassifier.observedContention(sample))
    }

    func testXYZLCUCursorMoveStillFailsAssert() {
        let sample = ContentionClassifier.Sample(
            beforePid: 10, afterPid: 10, beforeX: 100, beforeY: 200,
            afterX: 140, afterY: 200, globalEventsPosted: 0,
            xyzlcuMovedCursor: true, background: true)
        XCTAssertEqual(ContentionClassifier.classify(sample), .xyzlcuPointer)
        XCTAssertTrue(ContentionClassifier.assertFails(sample))
    }

    func testGlobalEventsAndForegroundStealFailAssert() {
        let events = ContentionClassifier.Sample(
            beforePid: 10, afterPid: 10, beforeX: 1, beforeY: 1,
            afterX: 1, afterY: 1, globalEventsPosted: 2,
            xyzlcuMovedCursor: false, background: true)
        XCTAssertEqual(ContentionClassifier.classify(events), .globalEvents)
        XCTAssertTrue(ContentionClassifier.assertFails(events))
        let focus = ContentionClassifier.Sample(
            beforePid: 10, afterPid: 99, beforeX: 1, beforeY: 1,
            afterX: 1, afterY: 1, globalEventsPosted: 0,
            xyzlcuMovedCursor: false, background: true)
        XCTAssertEqual(ContentionClassifier.classify(focus), .foreground)
        XCTAssertTrue(ContentionClassifier.assertFails(focus))
    }

    func testUnchangedBackgroundSamplePasses() {
        let sample = ContentionClassifier.Sample(
            beforePid: 7, afterPid: 7, beforeX: -10.5, beforeY: 4,
            afterX: -10.5, afterY: 4, globalEventsPosted: 0,
            xyzlcuMovedCursor: false, background: true)
        XCTAssertEqual(ContentionClassifier.classify(sample), .none)
        XCTAssertFalse(ContentionClassifier.assertFails(sample))
    }
}
