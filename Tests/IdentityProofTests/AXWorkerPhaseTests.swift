import XCTest
@testable import IdentityProof

final class AXWorkerPhaseTests: XCTestCase {
    func testInvocationIsNotCompletion() {
        XCTAssertFalse(AXWorkerPhase.prepared.terminal)
        XCTAssertFalse(AXWorkerPhase.invoking.terminal)
        XCTAssertTrue(AXWorkerPhase.invoking.invocationMayHaveOccurred)
        XCTAssertTrue(AXWorkerPhase.providerError.invocationMayHaveOccurred)
        XCTAssertTrue(AXWorkerPhase.axReturned.terminal)
        XCTAssertFalse(AXWorkerPhase.launchFailed.invocationMayHaveOccurred)
    }

    func testUncertainPhasesRequireExplicitAcknowledgment() {
        XCTAssertTrue(AXWorkerPhase.prepared.requiresAcknowledgment)
        XCTAssertTrue(AXWorkerPhase.invoking.requiresAcknowledgment)
        XCTAssertTrue(AXWorkerPhase.providerError.requiresAcknowledgment)
        XCTAssertFalse(AXWorkerPhase.axReturned.requiresAcknowledgment)
        XCTAssertFalse(AXWorkerPhase.launchFailed.requiresAcknowledgment)
        XCTAssertFalse(AXWorkerPhase.refusedBeforeInvocation.requiresAcknowledgment)
    }

    func testOnlyLegalTransitions() {
        XCTAssertTrue(AXWorkerPhase.prepared.permitsTransition(to: .invoking))
        XCTAssertTrue(AXWorkerPhase.prepared.permitsTransition(to: .launchFailed))
        XCTAssertTrue(AXWorkerPhase.prepared.permitsTransition(to: .refusedBeforeInvocation))
        XCTAssertTrue(AXWorkerPhase.invoking.permitsTransition(to: .axReturned))
        XCTAssertTrue(AXWorkerPhase.invoking.permitsTransition(to: .providerError))
        XCTAssertFalse(AXWorkerPhase.prepared.permitsTransition(to: .axReturned))
        XCTAssertFalse(AXWorkerPhase.invoking.permitsTransition(to: .launchFailed))
        XCTAssertFalse(AXWorkerPhase.axReturned.permitsTransition(to: .invoking))
        XCTAssertFalse(AXWorkerPhase.providerError.permitsTransition(to: .prepared))
    }
}
