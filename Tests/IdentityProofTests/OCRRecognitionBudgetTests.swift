#if os(macOS)
import XCTest
import os
@testable import IdentityProof

final class OCRRecognitionBudgetTests: XCTestCase {
    private typealias Budget = OCRRecognitionBudget
    private enum Sample: Error { case provider }

    func testNoStartWithExpiredOrMissingClock() {
        for instant: Int64? in [nil, -1, 100, 101] {
            XCTAssertThrowsError(try Budget().run(deadline: .init(milliseconds: 100), now: { instant }) { _ in
                XCTFail("expired work started")
            }) { XCTAssertEqual($0 as? Budget.Failure, .expired) }
        }
    }

    func testPreservesProviderErrorAndNormalResult() throws {
        let budget = Budget()
        let end = CommandDeadline(milliseconds: 5_000)
        XCTAssertThrowsError(try budget.run(deadline: end, now: { 0 }) { _ in
            throw Sample.provider
        }) { XCTAssertEqual($0 as? Sample, .provider) }
        XCTAssertEqual(try budget.run(deadline: end, now: { 0 }) { token in
            try token.register { XCTFail("completed provider cancelled") }
            try token.completeRequest()
            return "fresh"
        }, "fresh")
    }

    func testLateSuccessAndFailureCannotWinEvenWhenSignalled() {
        for fails in [false, true] {
            let clock = OSAllocatedUnfairLock<Int64>(initialState: 0)
            XCTAssertThrowsError(try Budget().run(deadline: .init(milliseconds: 5000),
                                                   now: { clock.withLock { $0 } }) { _ in
                clock.withLock { $0 = 5000 }
                if fails { throw Sample.provider }
                return "late"
            }) { XCTAssertEqual($0 as? Budget.Failure, .expired) }
        }
    }

    func testExpiredSetupCannotRegisterOrDispatch() {
        let clock = OSAllocatedUnfairLock<Int64>(initialState: 0)
        XCTAssertThrowsError(try Budget().run(deadline: .init(milliseconds: 5000),
                                               now: { clock.withLock { $0 } }) { token in
            clock.withLock { $0 = 5000 }
            try token.register { XCTFail("no provider started") }
            XCTFail("late dispatch")
        }) { XCTAssertEqual($0 as? Budget.Failure, .expired) }
    }

    func testTimeoutRequestsCancellationAndRetainsSlotUntilReturn() throws {
        let budget = Budget()
        let cancelled = DispatchSemaphore(value: 0)
        let release = DispatchSemaphore(value: 0)
        let finished = DispatchSemaphore(value: 0)
        XCTAssertThrowsError(try budget.run(deadline: .init(milliseconds: 250), now: { 0 }) { token in
            try token.register { cancelled.signal() }
            defer { finished.signal() }
            _ = release.wait(timeout: .now() + 5)
            do {
                try token.completeRequest()
                XCTFail("expired results exposed")
            } catch Budget.Failure.expired {}
            return "stale"
        }) { XCTAssertEqual($0 as? Budget.Failure, .expired) }
        XCTAssertEqual(cancelled.wait(timeout: .now() + 2), .success)
        func next() throws -> String {
            try budget.run(deadline: .init(milliseconds: 5000), now: { 0 }) { _ in "fresh" }
        }
        XCTAssertThrowsError(try next()) { XCTAssertEqual($0 as? Budget.Failure, .busy) }
        release.signal()
        XCTAssertEqual(finished.wait(timeout: .now() + 2), .success)
        // The provider's defer precedes the runner's slot release.
        for _ in 0..<100 {
            do {
                let value = try next()
                XCTAssertEqual(value, "fresh")
                XCTAssertEqual(cancelled.wait(timeout: .now()), .timedOut)
                return
            } catch Budget.Failure.busy { Thread.sleep(forTimeInterval: 0.005) }
        }
        XCTFail("slot not released")
    }

    func testPanelStopWhileWaitingCancelsProviderAndRejectsLateSuccess() {
        let budget = Budget()
        let started = DispatchSemaphore(value: 0)
        let cancelled = DispatchSemaphore(value: 0)
        let release = DispatchSemaphore(value: 0)
        let finished = DispatchSemaphore(value: 0)
        let end = CommandDeadline(milliseconds: 5_000)
        XCTAssertThrowsError(try budget.run(deadline: end, now: { 0 }, checkCancellation: {
            if started.wait(timeout: .now()) == .success { throw CancellationError() }
        }) { token in
            try token.register { cancelled.signal() }
            started.signal()
            _ = release.wait(timeout: .now() + 3)
            defer { finished.signal() }
            try token.completeRequest()
            XCTFail("stopped recognition was published")
            return "stale"
        }) { XCTAssertTrue($0 is CancellationError) }
        XCTAssertEqual(cancelled.wait(timeout: .now() + 1), .success)
        XCTAssertThrowsError(try budget.run(deadline: end, now: { 0 }) { _ in "other" }) {
            XCTAssertEqual($0 as? Budget.Failure, .busy)
        }
        release.signal()
        XCTAssertEqual(finished.wait(timeout: .now() + 1), .success)
        XCTAssertEqual(cancelled.wait(timeout: .now()), .timedOut)
    }

    func testStopBeforeSchedulingAndDuringCompletionDiscardResults() {
        let budget = Budget()
        let end = CommandDeadline(milliseconds: 5_000)
        XCTAssertThrowsError(try budget.run(deadline: end, now: { 0 }, checkCancellation: {
            throw CancellationError()
        }) { _ in XCTFail("stopped provider started") }) { XCTAssertTrue($0 is CancellationError) }
        let stopped = OSAllocatedUnfairLock(initialState: false)
        XCTAssertThrowsError(try budget.run(deadline: end, now: { 0 }, checkCancellation: {
            if stopped.withLock({ $0 }) { throw CancellationError() }
        }) { _ in
            stopped.withLock { $0 = true }
            return "too late"
        }) { XCTAssertTrue($0 is CancellationError) }
    }

    func testInitialCancellationCheckDoesNotConsumeTheSameIntervalTwice() throws {
        let start = DispatchTime.now().uptimeNanoseconds
        let result = try Budget().run(deadline: .init(milliseconds: 600), now: {
            Int64((DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
        }, checkCancellation: {
            if DispatchTime.now().uptimeNanoseconds - start < 300_000_000 {
                Thread.sleep(forTimeInterval: 0.35)
            }
        }) { _ in
            Thread.sleep(forTimeInterval: 0.01)
            return "on time"
        }
        XCTAssertEqual(result, "on time")
    }
}
#endif
