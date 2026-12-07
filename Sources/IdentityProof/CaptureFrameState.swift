import Foundation

/// Single-use frame holder. All callback-visible state is protected by
/// one lock. No external API is called while the lock is held.
public final class CaptureFrameState<Frame> {
    public enum Phase: Equatable {
        case active, failed, stopped
    }

    public struct Snapshot {
        public let phase: Phase
        public let frame: Frame?
        public let receivedAt: Date
    }

    private let lock = NSLock()
    private var phase: Phase = .active
    private var frame: Frame?
    private var receivedAt = Date.distantPast

    public init() {}

    @discardableResult
    public func publish(_ value: Frame, at time: Date = Date()) -> Bool {
        lock.lock()
        guard phase == .active else {
            lock.unlock()
            return false
        }
        // Keep the replaced object alive until after unlocking.
        let previous = frame
        frame = value
        receivedAt = time
        lock.unlock()
        withExtendedLifetime(previous) {}
        return true
    }

    public func snapshot() -> Snapshot {
        lock.lock()
        defer { lock.unlock() }
        return Snapshot(phase: phase, frame: frame, receivedAt: receivedAt)
    }

    public func fail() {
        close(as: .failed)
    }

    public func stop() {
        close(as: .stopped)
    }

    private func close(as terminal: Phase) {
        lock.lock()
        if phase == .active { phase = terminal }
        let previous = frame
        frame = nil
        receivedAt = .distantPast
        lock.unlock()
        withExtendedLifetime(previous) {}
    }
}
