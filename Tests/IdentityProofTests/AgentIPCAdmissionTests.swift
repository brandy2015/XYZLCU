import Foundation
import XCTest
@testable import IdentityProof

final class AgentIPCAdmissionTests: XCTestCase {
    private let session = UUID()
    private let gui = UUID()
    private let connectionID = UUID()
    private let requestID = UUID()

    private func connection(uid: UInt32 = 501, agentUID: UInt32 = 501,
                            otherGUI: Bool = false, changedClient: Bool = false,
                            changedAgent: Bool = false, changedConnection: Bool = false) -> AgentIPCConnection {
        let client = AgentIPCPeer(uid: uid, guiSession: gui,
                                 processIdentitySHA256: String(repeating: changedClient ? "c" : "a", count: 64))
        let agent = AgentIPCPeer(uid: agentUID, guiSession: otherGUI ? UUID() : gui,
                                processIdentitySHA256: String(repeating: changedAgent ? "d" : "b", count: 64))
        return AgentIPCConnection(id: changedConnection ? UUID() : connectionID, client: client, agent: agent)
    }

    private func admission(_ allowed: Set<AgentIPCDiagnostic> = [.version, .status],
                           expires: Int64 = 10_000) throws -> AgentIPCAdmission {
        try AgentIPCAdmission(sessionID: session, verifiedConnection: connection(),
                              locallyApprovedDiagnostics: allowed, nowMilliseconds: 100, expiresAtMilliseconds: expires)
    }

    private func wire(id: UUID? = nil, sequence: String = "1", deadline: String = "500",
                      operation: String = "probe.version", protocolVersion: String = "1",
                      sessionID: UUID? = nil, extra: [String: JSONValue] = [:]) -> Data {
        var fields: [String: JSONValue] = [
            "protocol": .string(protocolVersion), "session": .string((sessionID ?? session).uuidString.lowercased()),
            "request": .string((id ?? requestID).uuidString.lowercased()), "sequence": .string(sequence),
            "deadline_ms": .string(deadline), "operation": .string(operation)
        ]
        fields.merge(extra) { _, new in new }
        return JSONValue.object(fields).canonicalData()
    }

    private func refuses(_ code: String, _ block: () throws -> Void,
                         file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try block(), file: file, line: line) {
            XCTAssertEqual(($0 as? IdentityFailure)?.code, code, file: file, line: line)
        }
    }

    func testApprovedDiagnosticAndStrictSuccessor() throws {
        let a = try admission()
        let first = try a.admit(wire(), liveVerifiedConnection: connection(), nowMilliseconds: 101)
        XCTAssertEqual(first.requestID, requestID)
        XCTAssertEqual(first.operation, .version)
        let second = try a.admit(wire(id: UUID(), sequence: "2", operation: "probe.status"),
                                 liveVerifiedConnection: connection(), nowMilliseconds: 102)
        XCTAssertEqual(second.sequence, 2)
    }

    func testRootDifferentUIDDifferentGUISessionAndEmptyApprovalRefused() {
        for c in [connection(uid: 0, agentUID: 0), connection(agentUID: 502), connection(otherGUI: true)] {
            refuses("IPC_SESSION_INVALID") {
                _ = try AgentIPCAdmission(sessionID: session, verifiedConnection: c,
                                          locallyApprovedDiagnostics: [.version], nowMilliseconds: 100, expiresAtMilliseconds: 200)
            }
        }
        refuses("IPC_SESSION_INVALID") { _ = try admission([]) }
        refuses("IPC_SESSION_INVALID") { _ = try admission(expires: 60_101) }
        refuses("IPC_SESSION_INVALID") { _ = try admission(expires: 100) }
    }

    func testBothEndpointIdentitiesAndConnectionBound() throws {
        for c in [connection(changedClient: true), connection(changedAgent: true), connection(changedConnection: true), nil] {
            let a = try admission()
            refuses("IPC_PEER_UNVERIFIED") { _ = try a.admit(wire(), liveVerifiedConnection: c, nowMilliseconds: 101) }
            refuses("IPC_PEER_UNVERIFIED") { _ = try a.admit(wire(), liveVerifiedConnection: connection(), nowMilliseconds: 102) }
        }
    }

    func testNoSelfReportedIdentityOrPayload() throws {
        let a = try admission()
        for extra in [["uid": JSONValue.number(501)], ["args": .array([.string("version")])], ["agent": .string("trusted")]] {
            refuses("INVALID_REQUEST") { _ = try a.admit(wire(extra: extra), liveVerifiedConnection: connection(), nowMilliseconds: 101) }
        }
        refuses("IPC_OPERATION_REFUSED") { _ = try a.admit(wire(operation: "set-text"), liveVerifiedConnection: connection(), nowMilliseconds: 101) }
        _ = try a.admit(wire(), liveVerifiedConnection: connection(), nowMilliseconds: 101)
    }

    func testProtocolAndScope() throws {
        let a = try admission([.version])
        refuses("IPC_PROTOCOL_UNSUPPORTED") { _ = try a.admit(wire(protocolVersion: "2"), liveVerifiedConnection: connection(), nowMilliseconds: 101) }
        refuses("IPC_OPERATION_REFUSED") { _ = try a.admit(wire(operation: "probe.status"), liveVerifiedConnection: connection(), nowMilliseconds: 101) }
        refuses("IPC_SESSION_MISMATCH") { _ = try a.admit(wire(sessionID: UUID()), liveVerifiedConnection: connection(), nowMilliseconds: 101) }
        _ = try a.admit(wire(), liveVerifiedConnection: connection(), nowMilliseconds: 101)
    }

    func testDuplicateIDGapAndOldSequence() throws {
        let a = try admission()
        _ = try a.admit(wire(), liveVerifiedConnection: connection(), nowMilliseconds: 101)
        for w in [wire(sequence: "2"), wire(id: UUID(), sequence: "1"), wire(id: UUID(), sequence: "3")] {
            refuses("IPC_REPLAY_OR_SEQUENCE") { _ = try a.admit(w, liveVerifiedConnection: connection(), nowMilliseconds: 102) }
        }
        _ = try a.admit(wire(id: UUID(), sequence: "2"), liveVerifiedConnection: connection(), nowMilliseconds: 102)
    }

    func testDeadlineAndSessionExpiry() throws {
        let a = try admission(expires: 1000)
        for end in ["101", "1001", "6000"] {
            refuses("IPC_DEADLINE_INVALID") { _ = try a.admit(wire(deadline: end), liveVerifiedConnection: connection(), nowMilliseconds: 101) }
        }
        _ = try a.admit(wire(), liveVerifiedConnection: connection(), nowMilliseconds: 101)
        refuses("IPC_SESSION_EXPIRED") { _ = try a.admit(wire(), liveVerifiedConnection: connection(), nowMilliseconds: 1000) }
        refuses("IPC_SESSION_EXPIRED") { _ = try a.admit(wire(), liveVerifiedConnection: connection(), nowMilliseconds: 102) }
        let b = try admission()
        refuses("IPC_DEADLINE_INVALID") { _ = try b.admit(wire(deadline: "5102"), liveVerifiedConnection: connection(), nowMilliseconds: 101) }
    }

    func testClockRegressionAndTerminalLifecycle() throws {
        let a = try admission()
        refuses("IPC_CLOCK_INVALID") { _ = try a.admit(wire(), liveVerifiedConnection: connection(), nowMilliseconds: 99) }
        refuses("IPC_CLOCK_INVALID") { _ = try a.admit(wire(), liveVerifiedConnection: connection(), nowMilliseconds: 101) }
        let b = try admission()
        b.revoke(); b.disconnect()
        refuses("IPC_REVOKED") { _ = try b.admit(wire(), liveVerifiedConnection: connection(), nowMilliseconds: 101) }
        let c = try admission()
        c.disconnect()
        refuses("IPC_DISCONNECTED") { _ = try c.admit(wire(), liveVerifiedConnection: connection(), nowMilliseconds: 101) }
    }

    func testAliasedSessionCannotForkReplayOrRevocation() throws {
        let a = try admission()
        let alias = a
        _ = try a.admit(wire(), liveVerifiedConnection: connection(), nowMilliseconds: 101)
        refuses("IPC_REPLAY_OR_SEQUENCE") {
            _ = try alias.admit(wire(), liveVerifiedConnection: connection(), nowMilliseconds: 102)
        }
        alias.revoke()
        XCTAssertEqual(a.terminalCode, "IPC_REVOKED")
        refuses("IPC_REVOKED") {
            _ = try a.admit(wire(id: UUID(), sequence: "2"), liveVerifiedConnection: connection(), nowMilliseconds: 103)
        }
    }

    func testMalformedIdentityDigestAndIdenticalEndpointsRefused() {
        let client = connection().client
        let malformed = AgentIPCPeer(uid: 501, guiSession: gui, processIdentitySHA256: "invalid")
        for peer in [client, malformed] {
            let c = AgentIPCConnection(id: connectionID, client: client, agent: peer)
            refuses("IPC_SESSION_INVALID") {
                _ = try AgentIPCAdmission(sessionID: session, verifiedConnection: c,
                                          locallyApprovedDiagnostics: [.version], nowMilliseconds: 100, expiresAtMilliseconds: 200)
            }
        }
    }

    func testCapacityNeverEvictsReplayHistory() throws {
        let a = try admission()
        for i in 1...AgentIPCAdmission.maximumRequests {
            _ = try a.admit(wire(id: UUID(), sequence: String(i)), liveVerifiedConnection: connection(), nowMilliseconds: 101)
        }
        refuses("IPC_CAPACITY_EXHAUSTED") {
            _ = try a.admit(wire(id: UUID(), sequence: "65"), liveVerifiedConnection: connection(), nowMilliseconds: 102)
        }
    }

    func testStrictBoundedJSONAndCanonicalCounters() {
        refuses("REQUEST_TOO_LARGE") { _ = try AgentIPCRequest.decode(Data(repeating: 32, count: 4097)) }
        refuses("DUPLICATE_JSON_KEY") { _ = try AgentIPCRequest.decode(Data("{\"protocol\":\"1\",\"protocol\":\"1\"}".utf8)) }
        for w in [wire(sequence: "01"), wire(sequence: "0"), wire(sequence: "18446744073709551616"),
                  wire(deadline: "-1"), wire(deadline: "9223372036854775808"), wire(extra: ["sequence": .number(1)]),
                  wire(extra: ["request": .string(requestID.uuidString.uppercased())])] {
            refuses("INVALID_REQUEST") { _ = try AgentIPCRequest.decode(w) }
        }
    }
}
