#if os(macOS)
import Foundation
import os

/// One admission per runner, retained until the provider actually returns.
public final class OCRRecognitionBudget: Sendable {
    public enum Failure: Error { case expired, busy }
    private let slot = DispatchSemaphore(value: 1)
    public init() {}

    public func run<Value: Sendable>(
        deadline: CommandDeadline, now: @escaping @Sendable () -> Int64?,
        checkCancellation: (() throws -> Void)? = nil,
        perform: @escaping @Sendable (Cancellation) throws -> Value
    ) throws -> Value {
        let end = deadline.milliseconds
        try checkCancellation?()
        let anchor = DispatchTime.now()
        guard let start = now(), start >= 0, start < end else { throw Failure.expired }
        guard slot.wait(timeout: .now()) == .success else { throw Failure.busy }
        let done = DispatchSemaphore(value: 0)
        let result = OSAllocatedUnfairLock<Result<Value, Error>?>(initialState: nil)
        let cancellation = Cancellation(end: end, now: now)
        let limit = anchor + .milliseconds(Int(end - start))
        DispatchQueue.global(qos: .userInitiated).async { [slot] in
            defer { slot.signal(); done.signal() }
            let outcome = Result {
                try cancellation.check()
                return try perform(cancellation)
            }
            cancellation.finish()
            result.withLock { $0 = outcome }
        }
        // The waiter owns the optional cancellation source. Non-interactive
        // callers keep a single wait. Polls never reset the original deadline.
        do {
            if let checkCancellation {
                while done.wait(timeout: min(limit, .now() + .milliseconds(75))) == .timedOut {
                    guard DispatchTime.now() < limit else { throw Failure.expired }
                    try checkCancellation()
                }
                try checkCancellation()
            } else if done.wait(timeout: limit) == .timedOut {
                throw Failure.expired
            }
        } catch {
            cancellation.expire()
            throw error
        }
        guard let time = now(), time >= 0, time < end, let outcome = result.withLock({ $0 }) else {
            throw Failure.expired
        }
        return try outcome.get()
    }

    public final class Cancellation: Sendable {
        // Vision requests are worker-owned. Only the framework's cancel hook
        // crosses threads, once, outside the lock and never on the waiting thread.
        private enum State: Sendable { case pending, running(@Sendable () -> Void), closed }
        private let state = OSAllocatedUnfairLock<State>(initialState: .pending)
        private let end: Int64
        private let now: @Sendable () -> Int64?

        fileprivate init(end: Int64, now: @escaping @Sendable () -> Int64?) {
            self.end = end
            self.now = now
        }

        fileprivate func check() throws {
            guard let time = now(), time >= 0, time < end else { throw Failure.expired }
        }

        public func register(_ cancel: @escaping @Sendable () -> Void) throws {
            try check()
            try state.withLock {
                guard case .pending = $0 else { throw Failure.expired }
                $0 = .running(cancel)
            }
        }

        /// Retire the cancellation hook before reading Vision's results.
        public func completeRequest() throws {
            try state.withLock {
                guard case .running = $0 else { throw Failure.expired }
                $0 = .closed
            }
            try check()
        }

        fileprivate func finish() { state.withLock { $0 = .closed } }

        fileprivate func expire() {
            let hook: (@Sendable () -> Void)? = state.withLock { current in
                defer { current = .closed }
                guard case .running(let cancel) = current else { return nil }
                return cancel
            }
            if let hook { DispatchQueue.global().async(execute: hook) }
        }
    }
}
#endif
