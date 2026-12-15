import Foundation
import XCTest
@testable import IdentityProof

final class AgentIPCPendingReceiptTests: XCTestCase {
    private let session = UUID()
    private let gui = UUID()
    private let cid = UUID()

    private func connection(_ changed: Bool = false) -> AgentIPCConnection {
        .init(id: changed ? UUID() : cid,
            client: .init(uid: 501, guiSession: gui, processIdentitySHA256: String(repeating: "a", count: 64)),
            agent: .init(uid: 501, guiSession: gui, processIdentitySHA256: String(repeating: "b", count: 64)))
    }

    private func ledger() throws -> AgentIPCPendingReceipt {
        try .init(sessionID: session, verifiedConnection: connection(),
            locallyApprovedDiagnostics: [.version], nowMilliseconds: 100, expiresAtMilliseconds: 1000)
    }

    private func wire(_ sequence: UInt64 = 1, id: UUID = UUID(), deadline: Int64 = 500) -> Data {
        JSONValue.object([
            "protocol": .string("1"), "session": .string(session.uuidString.lowercased()),
            "request": .string(id.uuidString.lowercased()), "sequence": .string(String(sequence)),
            "deadline_ms": .string(String(deadline)), "operation": .string("probe.version")
        ]).canonicalData()
    }

    private func receipt(_ data: Data) throws -> Data {
        try AgentIPCAdmissionReceipt.encode(admitted: AgentIPCRequest.decode(data), exactWire: data)
    }

    private func refuses(_ code: String, _ body: () throws -> Void,
                         file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try body(), file: file, line: line) {
            XCTAssertEqual(($0 as? IdentityFailure)?.code, code, file: file, line: line)
        }
    }

    func testSequentialConsumptionAndReplay() throws {
        let a = try ledger(), first = wire(), second = wire(2)
        try a.register(first, liveVerifiedConnection: connection(), nowMilliseconds: 101)
        XCTAssertEqual(try a.consume(receipt(first), liveVerifiedConnection: connection(), nowMilliseconds: 102),
                       try AgentIPCRequest.decode(first))
        refuses("IPC_REPLAY_OR_SEQUENCE") {
            try a.register(first, liveVerifiedConnection: connection(), nowMilliseconds: 103)
        }
        try a.register(second, liveVerifiedConnection: connection(), nowMilliseconds: 104)
        XCTAssertEqual(try a.consume(receipt(second), liveVerifiedConnection: connection(), nowMilliseconds: 105).sequence, 2)
        refuses("IPC_UNEXPECTED_RECEIPT") {
            _ = try a.consume(receipt(second), liveVerifiedConnection: connection(), nowMilliseconds: 106)
        }
        XCTAssertEqual(a.terminalCode, "IPC_UNEXPECTED_RECEIPT")
    }

    func testOnePendingAndAliasCannotFork() throws {
        let a = try ledger(), alias = a, first = wire()
        try a.register(first, liveVerifiedConnection: connection(), nowMilliseconds: 101)
        refuses("IPC_REQUEST_PENDING") {
            try alias.register(wire(2), liveVerifiedConnection: connection(), nowMilliseconds: 102)
        }
        _ = try alias.consume(receipt(first), liveVerifiedConnection: connection(), nowMilliseconds: 103)
        refuses("IPC_UNEXPECTED_RECEIPT") {
            _ = try a.consume(receipt(first), liveVerifiedConnection: connection(), nowMilliseconds: 104)
        }
    }

    func testWrongReceiptClosesAndCannotRetry() throws {
        let a = try ledger(), first = wire()
        try a.register(first, liveVerifiedConnection: connection(), nowMilliseconds: 101)
        refuses("IPC_RECEIPT_MISMATCH") {
            _ = try a.consume(receipt(wire()), liveVerifiedConnection: connection(), nowMilliseconds: 102)
        }
        refuses("IPC_RECEIPT_MISMATCH") {
            _ = try a.consume(receipt(first), liveVerifiedConnection: connection(), nowMilliseconds: 103)
        }
    }

    func testChangedPeerOrMissingObservationCloses() throws {
        for live: AgentIPCConnection? in [nil, connection(true)] {
            let a = try ledger(), first = wire()
            try a.register(first, liveVerifiedConnection: connection(), nowMilliseconds: 101)
            refuses("IPC_PEER_UNVERIFIED") {
                _ = try a.consume(receipt(first), liveVerifiedConnection: live, nowMilliseconds: 102)
            }
            XCTAssertEqual(a.terminalCode, "IPC_PEER_UNVERIFIED")
        }
    }

    func testDeadlineExpiryAndClockRegression() throws {
        for (now, code): (Int64, String) in [(100, "IPC_CLOCK_INVALID"), (500, "IPC_DEADLINE_INVALID"), (1000, "IPC_SESSION_EXPIRED")] {
            let a = try ledger(), first = wire()
            try a.register(first, liveVerifiedConnection: connection(), nowMilliseconds: 101)
            refuses(code) {
                _ = try a.consume(receipt(first), liveVerifiedConnection: connection(), nowMilliseconds: now)
            }
            XCTAssertEqual(a.terminalCode, code)
        }
    }

    func testRevokeAndDisconnectDiscardPending() throws {
        for revoke in [true, false] {
            let a = try ledger(), first = wire()
            try a.register(first, liveVerifiedConnection: connection(), nowMilliseconds: 101)
            if revoke { a.revoke(); a.disconnect() } else { a.disconnect(); a.revoke() }
            let code = revoke ? "IPC_REVOKED" : "IPC_DISCONNECTED"
            refuses(code) { _ = try a.consume(receipt(first), liveVerifiedConnection: connection(), nowMilliseconds: 102) }
            refuses(code) { try a.register(wire(2), liveVerifiedConnection: connection(), nowMilliseconds: 103) }
        }
    }

    func testOldReceiptCannotSatisfyNewPending() throws {
        let a = try ledger(), first = wire(), second = wire(2)
        try a.register(first, liveVerifiedConnection: connection(), nowMilliseconds: 101)
        _ = try a.consume(receipt(first), liveVerifiedConnection: connection(), nowMilliseconds: 102)
        try a.register(second, liveVerifiedConnection: connection(), nowMilliseconds: 103)
        refuses("IPC_RECEIPT_MISMATCH") {
            _ = try a.consume(receipt(first), liveVerifiedConnection: connection(), nowMilliseconds: 104)
        }
    }

    func testUnsolicitedReceiptTerminatesConnection() throws {
        let a = try ledger()
        refuses("IPC_UNEXPECTED_RECEIPT") {
            _ = try a.consume(receipt(wire()), liveVerifiedConnection: connection(), nowMilliseconds: 101)
        }
        refuses("IPC_UNEXPECTED_RECEIPT") {
            try a.register(wire(), liveVerifiedConnection: connection(), nowMilliseconds: 102)
        }
    }
}
