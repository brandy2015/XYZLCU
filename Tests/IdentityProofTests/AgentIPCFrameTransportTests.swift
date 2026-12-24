import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif
import XCTest
@testable import IdentityProof

final class AgentIPCFrameTransportTests: XCTestCase {
    private func pair(_ body: (Int32, Int32) throws -> Void) throws {
        var fds: [Int32] = [-1, -1]
        guard socketpair(AF_UNIX, SOCK_STREAM, 0, &fds) == 0 else {
            XCTFail("socketpair failed")
            return
        }
        defer { close(fds[0]); close(fds[1]) }
        try AgentIPCFrameTransport.prepare(fds[0])
        try AgentIPCFrameTransport.prepare(fds[1])
        try body(fds[0], fds[1])
    }

    private func refuses(_ code: String, _ body: () throws -> Void,
                         file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try body(), file: file, line: line) {
            XCTAssertEqual(($0 as? IdentityFailure)?.code, code, file: file, line: line)
        }
    }

    private func raw(_ data: Data, to fd: Int32) throws {
        let sent = data.withUnsafeBytes { bytes -> Int in
            guard let base = bytes.baseAddress else { return 0 }
            return Darwin.send(fd, base, bytes.count, 0)
        }
        guard sent == data.count else { throw IdentityFailure(code: "TEST_WRITE_FAILED") }
    }

    private func wire(session: UUID = UUID(), request: UUID = UUID(), sequence: String = "1") -> Data {
        JSONValue.object([
            "protocol": .string("1"), "session": .string(session.uuidString.lowercased()),
            "request": .string(request.uuidString.lowercased()), "sequence": .string(sequence),
            "deadline_ms": .string("500"), "operation": .string("probe.version")
        ]).canonicalData()
    }

    func testActualSocketpairAdmissionAndReceipt() throws {
        let session = UUID(), gui = UUID()
        let connection = AgentIPCConnection(id: UUID(),
            client: .init(uid: 501, guiSession: gui, processIdentitySHA256: String(repeating: "a", count: 64)),
            agent: .init(uid: 501, guiSession: gui, processIdentitySHA256: String(repeating: "b", count: 64)))
        let admission = try AgentIPCAdmission(sessionID: session, verifiedConnection: connection,
            locallyApprovedDiagnostics: [.version], nowMilliseconds: 100, expiresAtMilliseconds: 1000)
        let requestWire = wire(session: session)
        try pair { client, agent in
            let budget = try AgentIPCFrameTransport(timeoutMilliseconds: 1000)
            try budget.send(requestWire, to: client)
            let received = try budget.receive(from: agent)
            XCTAssertEqual(received, requestWire)
            let admitted = try admission.admit(received, liveVerifiedConnection: connection, nowMilliseconds: 101)
            try budget.send(AgentIPCAdmissionReceipt.encode(admitted: admitted, exactWire: received), to: agent)
            try AgentIPCAdmissionReceipt.verify(budget.receive(from: client), expectedWire: requestWire)
            // This is a synthetic peer identity, not actual OS authentication.
        }
    }

    func testConsecutiveFramesAndMaximumSize() throws {
        try pair { a, b in
            let budget = try AgentIPCFrameTransport(timeoutMilliseconds: 1000)
            let maximum = Data(repeating: 0x41, count: 4096)
            try budget.send(maximum, to: a)
            try budget.send(Data([42]), to: a)
            XCTAssertEqual(try budget.receive(from: b), maximum)
            XCTAssertEqual(try budget.receive(from: b), Data([42]))
        }
    }

    func testSplitHeaderAndBody() throws {
        try pair { a, b in
            try raw(Data([0, 0]), to: a)
            try raw(Data([0, 3, 1]), to: a)
            try raw(Data([2, 3]), to: a)
            XCTAssertEqual(try AgentIPCFrameTransport(timeoutMilliseconds: 1000).receive(from: b), Data([1, 2, 3]))
        }
    }

    func testRejectsEmptyAndOversizedFrames() throws {
        for header: [UInt8] in [[0, 0, 0, 0], [0, 0, 16, 1], [255, 255, 255, 255]] {
            try pair { a, b in
                try raw(Data(header), to: a)
                refuses("IPC_INVALID_FRAME") {
                    _ = try AgentIPCFrameTransport(timeoutMilliseconds: 1000).receive(from: b)
                }
            }
        }
        try pair { a, _ in
            let budget = try AgentIPCFrameTransport(timeoutMilliseconds: 1000)
            refuses("IPC_INVALID_FRAME") { try budget.send(Data(), to: a) }
            refuses("IPC_INVALID_FRAME") { try budget.send(Data(count: 4097), to: a) }
        }
    }

    func testTruncatedHeaderAndBody() throws {
        for data in [Data([0, 0]), Data([0, 0, 0, 3, 1])] {
            try pair { a, b in
                try raw(data, to: a)
                XCTAssertEqual(shutdown(a, SHUT_WR), 0)
                refuses("IPC_TRUNCATED_FRAME") {
                    _ = try AgentIPCFrameTransport(timeoutMilliseconds: 1000).receive(from: b)
                }
            }
        }
    }

    func testPartialBodyTimesOutWithoutEOF() throws {
        try pair { a, b in
            try raw(Data([0, 0, 0, 3, 1]), to: a)
            refuses("IPC_TRANSPORT_TIMEOUT") {
                _ = try AgentIPCFrameTransport(timeoutMilliseconds: 25).receive(from: b)
            }
        }
    }

    func testSingleBudgetDoesNotRenewForNextFrame() throws {
        try pair { a, b in
            let budget = try AgentIPCFrameTransport(timeoutMilliseconds: 20)
            try budget.send(Data([1]), to: a)
            XCTAssertEqual(try budget.receive(from: b), Data([1]))
            Thread.sleep(forTimeInterval: 0.03)
            refuses("IPC_TRANSPORT_TIMEOUT") { try budget.send(Data([2]), to: a) }
        }
    }

    func testRejectsInvalidTimeout() {
        for timeout in [-1, 0, 5001, Int.max] {
            refuses("IPC_DEADLINE_INVALID") { _ = try AgentIPCFrameTransport(timeoutMilliseconds: timeout) }
        }
    }

    func testReceiptRejectsOtherRequestAndEquivalentButDifferentBytes() throws {
        let original = wire()
        let request = try AgentIPCRequest.decode(original)
        let receipt = try AgentIPCAdmissionReceipt.encode(admitted: request, exactWire: original)
        try AgentIPCAdmissionReceipt.verify(receipt, expectedWire: original)
        refuses("IPC_RECEIPT_MISMATCH") {
            try AgentIPCAdmissionReceipt.verify(receipt, expectedWire: wire())
        }
        var reformatted = original
        reformatted.append(10)
        XCTAssertEqual(try AgentIPCRequest.decode(reformatted), request)
        refuses("IPC_RECEIPT_MISMATCH") {
            try AgentIPCAdmissionReceipt.verify(receipt, expectedWire: reformatted)
        }
        refuses("IPC_RECEIPT_MISMATCH") {
            _ = try AgentIPCAdmissionReceipt.encode(admitted: request, exactWire: wire())
        }
    }

    func testReceiptCannotClaimExecutionOrAddFields() throws {
        let original = wire()
        let receipt = try AgentIPCAdmissionReceipt.encode(admitted: AgentIPCRequest.decode(original), exactWire: original)
        guard var fields = try JSONValue.parse(receipt).object else { return XCTFail("not an object") }
        fields["disposition"] = .string("executed")
        refuses("IPC_RECEIPT_MISMATCH") {
            try AgentIPCAdmissionReceipt.verify(JSONValue.object(fields).canonicalData(), expectedWire: original)
        }
        fields["disposition"] = .string("admitted_not_executed")
        fields["permission"] = .bool(true)
        refuses("IPC_RECEIPT_MISMATCH") {
            try AgentIPCAdmissionReceipt.verify(JSONValue.object(fields).canonicalData(), expectedWire: original)
        }
    }
}
