import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// Four-byte network-order length followed by a bounded nonempty message.
/// Private connected stream sockets only. The trusted owner retains ownership
/// of the descriptor, serializes exchanges, and closes it after ANY failure.
/// This layer does not authenticate peers or establish a production listener.
public struct AgentIPCFrameTransport {
    public static let maximumBytes = AgentIPCRequest.maximumBytes
    private let deadline: UInt64

    public init(timeoutMilliseconds: Int) throws {
        guard (1...5_000).contains(timeoutMilliseconds) else {
            throw IdentityFailure(code: "IPC_DEADLINE_INVALID")
        }
        let (end, overflow) = DispatchTime.now().uptimeNanoseconds.addingReportingOverflow(
            UInt64(timeoutMilliseconds) * 1_000_000)
        guard !overflow else { throw IdentityFailure(code: "IPC_DEADLINE_INVALID") }
        deadline = end
    }

    /// Configure an exclusively owned connected socket before any exchange.
    /// Failure requires closing the socket, not restoring it to another owner.
    public static func prepare(_ fd: Int32) throws {
        let flags = fcntl(fd, F_GETFL)
        var enabled: Int32 = 1
        guard flags >= 0, fcntl(fd, F_SETFL, flags | O_NONBLOCK) == 0,
              setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &enabled,
                         socklen_t(MemoryLayout<Int32>.size)) == 0 else {
            throw IdentityFailure(code: "IPC_TRANSPORT_UNAVAILABLE")
        }
    }

    private func checkTime() throws {
        guard DispatchTime.now().uptimeNanoseconds < deadline else {
            throw IdentityFailure(code: "IPC_TRANSPORT_TIMEOUT")
        }
    }

    private func ready(_ fd: Int32, _ events: Int16) throws {
        while true {
            try checkTime()
            let now = DispatchTime.now().uptimeNanoseconds
            guard now < deadline else { throw IdentityFailure(code: "IPC_TRANSPORT_TIMEOUT") }
            let remaining = Int32((deadline - now + 999_999) / 1_000_000)
            var entry = pollfd(fd: fd, events: events, revents: 0)
            let result = poll(&entry, 1, remaining)
            if result < 0 && errno == EINTR { continue }
            try checkTime()
            if result == 0 { continue }
            guard result > 0, entry.revents & Int16(POLLNVAL | POLLERR) == 0 else {
                throw IdentityFailure(code: "IPC_TRANSPORT_UNAVAILABLE")
            }
            if entry.revents & (events | Int16(POLLHUP)) != 0 { return }
            throw IdentityFailure(code: "IPC_TRANSPORT_UNAVAILABLE")
        }
    }

    private func readExactly(_ count: Int, from fd: Int32) throws -> Data {
        var data = Data(count: count)
        try data.withUnsafeMutableBytes { (bytes: UnsafeMutableRawBufferPointer) in
            guard let base = bytes.baseAddress else { throw IdentityFailure(code: "IPC_INVALID_FRAME") }
            var offset = 0
            while offset < count {
                try ready(fd, Int16(POLLIN))
                let n = Darwin.recv(fd, base.advanced(by: offset), count - offset, 0)
                if n < 0 && (errno == EINTR || errno == EAGAIN || errno == EWOULDBLOCK) { continue }
                guard n >= 0 else { throw IdentityFailure(code: "IPC_TRANSPORT_UNAVAILABLE") }
                guard n > 0 else { throw IdentityFailure(code: "IPC_TRUNCATED_FRAME") }
                offset += n
            }
        }
        try checkTime()
        return data
    }

    public func receive(from fd: Int32) throws -> Data {
        let header = try readExactly(4, from: fd)
        let count = header.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        guard count > 0, count <= UInt32(Self.maximumBytes) else {
            throw IdentityFailure(code: "IPC_INVALID_FRAME")
        }
        return try readExactly(Int(count), from: fd)
    }

    public func send(_ payload: Data, to fd: Int32) throws {
        guard (1...Self.maximumBytes).contains(payload.count) else {
            throw IdentityFailure(code: "IPC_INVALID_FRAME")
        }
        var length = UInt32(payload.count).bigEndian
        var frame = withUnsafeBytes(of: &length) { Data($0) }
        frame.append(payload)
        try frame.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            guard let base = bytes.baseAddress else { throw IdentityFailure(code: "IPC_INVALID_FRAME") }
            var offset = 0
            while offset < bytes.count {
                try ready(fd, Int16(POLLOUT))
                let n = Darwin.send(fd, base.advanced(by: offset), bytes.count - offset, 0)
                if n < 0 && (errno == EINTR || errno == EAGAIN || errno == EWOULDBLOCK) { continue }
                guard n > 0 else { throw IdentityFailure(code: "IPC_TRANSPORT_UNAVAILABLE") }
                offset += n
            }
        }
        try checkTime()
    }
}

/// An admission receipt binds the exact request bytes, not a reconstructed JSON
/// equivalent. It is deliberately NOT a signature, authentication, execution
/// result, publication permit, or proof of a TCC grant.
public enum AgentIPCAdmissionReceipt {
    public static func encode(admitted request: AgentIPCRequest, exactWire: Data) throws -> Data {
        guard try AgentIPCRequest.decode(exactWire) == request else {
            throw IdentityFailure(code: "IPC_RECEIPT_MISMATCH")
        }
        return fields(request, exactWire).canonicalData()
    }

    public static func verify(_ receipt: Data, expectedWire: Data) throws {
        let request = try AgentIPCRequest.decode(expectedWire)
        let parsed = try JSONValue.parse(receipt, maximumBytes: AgentIPCRequest.maximumBytes, maximumDepth: 2)
        guard parsed == fields(request, expectedWire) else {
            throw IdentityFailure(code: "IPC_RECEIPT_MISMATCH")
        }
    }

    private static func fields(_ request: AgentIPCRequest, _ wire: Data) -> JSONValue {
        .object([
            "protocol": .string(AgentIPCRequest.protocolVersion),
            "session": .string(request.sessionID.uuidString.lowercased()),
            "request": .string(request.requestID.uuidString.lowercased()),
            "sequence": .string(String(request.sequence)),
            "operation": .string(request.operation.rawValue),
            "request_sha256": .string(JSONValue.sha256(wire)),
            "disposition": .string("admitted_not_executed")
        ])
    }
}
