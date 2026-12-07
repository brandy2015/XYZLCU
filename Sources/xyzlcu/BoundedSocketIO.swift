import Foundation
import Darwin

/// A bounded transport exchange is not a cancellation of an AX command.
/// Only complete EOF-terminated input can authorize request parsing.
struct SocketExchangeBudget {
    static let requestBytes = 16 * 1024 * 1024
    static let replyBytes = 128 * 1024 * 1024
    static let defaultTimeoutMs = 120_000

    static func timeoutMs(_ raw: String?) -> Int {
        guard let raw, let value = Int(raw), (100...120_000).contains(value) else {
            return defaultTimeoutMs
        }
        return value
    }

    // Shared monotonic clock is also used by the C client for its wire deadline.
    static func monotonicMilliseconds() -> Int64? {
        var value = timespec()
        guard clock_gettime(CLOCK_MONOTONIC, &value) == 0 else { return nil }
        return Int64(value.tv_sec) * 1_000 + Int64(value.tv_nsec) / 1_000_000
    }

    private let deadline: UInt64
    init(milliseconds: Int) {
        deadline = DispatchTime.now().uptimeNanoseconds + UInt64(milliseconds) * 1_000_000
    }

    private func ready(_ fd: Int32, _ events: Int16) -> Bool {
        while true {
            let now = DispatchTime.now().uptimeNanoseconds
            guard now < deadline else { return false }
            let remaining = Int32(min(UInt64(Int32.max), (deadline - now + 999_999) / 1_000_000))
            var descriptor = pollfd(fd: fd, events: events, revents: 0)
            let result = poll(&descriptor, 1, remaining)
            if result < 0 && errno == EINTR { continue }
            guard result > 0, DispatchTime.now().uptimeNanoseconds < deadline,
                  descriptor.revents & Int16(POLLNVAL | POLLERR) == 0 else { return false }
            return descriptor.revents & (events | Int16(POLLHUP)) != 0
        }
    }

    static func nonblocking(_ fd: Int32) -> Bool {
        let flags = fcntl(fd, F_GETFL)
        return flags >= 0 && fcntl(fd, F_SETFL, flags | O_NONBLOCK) == 0
    }

    func write(_ fd: Int32, _ data: Data) -> Bool {
        data.withUnsafeBytes { bytes in
            guard let base = bytes.baseAddress else { return data.isEmpty }
            var offset = 0
            while offset < data.count {
                guard ready(fd, Int16(POLLOUT)) else { return false }
                let n = Darwin.write(fd, base + offset, data.count - offset)
                if n < 0 && (errno == EINTR || errno == EAGAIN || errno == EWOULDBLOCK) { continue }
                guard n > 0 else { return false }
                offset += n
            }
            return true
        }
    }

    func read(_ fd: Int32, maximum: Int) -> Data? {
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 65_536)
        while true {
            guard ready(fd, Int16(POLLIN)) else { return nil }
            let n = Darwin.read(fd, &buffer, buffer.count)
            if n < 0 && (errno == EINTR || errno == EAGAIN || errno == EWOULDBLOCK) { continue }
            if n == 0 { return data }
            guard n > 0, n <= maximum - data.count else { return nil }
            data.append(buffer, count: n)
        }
    }
}
