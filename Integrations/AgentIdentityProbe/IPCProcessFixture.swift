import Foundation
import Darwin

/// Disposable test-only fixture. The inherited socket belongs to the test
/// harness. Endpoint identity is synthetic; never use this as an Agent service.
@main
struct IPCProcessFixture {
    static func now() -> Int64 { Int64(DispatchTime.now().uptimeNanoseconds / 1_000_000) }

    static func main() {
        do {
            let args = CommandLine.arguments
            guard args.count == 5, let fd = Int32(args[2]), fd > 2,
                  let session = UUID(uuidString: args[3]),
                  ["client", "agent"].contains(args[1]),
                  ["normal", "duplicate", "wrong", "disconnect"].contains(args[4]) else {
                throw IdentityFailure(code: "FIXTURE_ARGUMENTS_INVALID")
            }
            try run(role: args[1], fd: fd, session: session, scenario: args[4])
        } catch {
            let code = (error as? IdentityFailure)?.code ?? "FIXTURE_ERROR"
            print("FAIL \(code)")
            exit(1)
        }
    }

    static func run(role: String, fd: Int32, session: UUID, scenario: String) throws {
        defer { close(fd) }
        try AgentIPCFrameTransport.prepare(fd)
        let connection = AgentIPCConnection(id: session,
            client: .init(uid: 501, guiSession: session, processIdentitySHA256: String(repeating: "a", count: 64)),
            agent: .init(uid: 501, guiSession: session, processIdentitySHA256: String(repeating: "b", count: 64)))
        let start = now()
        let budget = try AgentIPCFrameTransport(timeoutMilliseconds: 4000)
        if role == "agent" {
            let admission = try AgentIPCAdmission(sessionID: session, verifiedConnection: connection,
                locallyApprovedDiagnostics: [.version], nowMilliseconds: start, expiresAtMilliseconds: start + 8000)
            let wire = try budget.receive(from: fd)
            let request = try admission.admit(wire, liveVerifiedConnection: connection, nowMilliseconds: now())
            if scenario == "disconnect" {
                print("PASS agent disconnected")
                return
            }
            var receipt = try AgentIPCAdmissionReceipt.encode(admitted: request, exactWire: wire)
            if scenario == "wrong" {
                guard var object = try JSONValue.parse(receipt).object else { throw IdentityFailure(code: "FIXTURE_ERROR") }
                object["request_sha256"] = .string(String(repeating: "0", count: 64))
                receipt = JSONValue.object(object).canonicalData()
            }
            try budget.send(receipt, to: fd)
            if scenario == "duplicate" { try budget.send(receipt, to: fd) }
            print("PASS agent sent \(scenario)")
        } else {
            let ledger = try AgentIPCPendingReceipt(sessionID: session, verifiedConnection: connection,
                locallyApprovedDiagnostics: [.version], nowMilliseconds: start, expiresAtMilliseconds: start + 8000)
            let wire = JSONValue.object([
                "protocol": .string("1"), "session": .string(session.uuidString.lowercased()),
                "request": .string(UUID().uuidString.lowercased()), "sequence": .string("1"),
                "deadline_ms": .string(String(start + 4000)), "operation": .string("probe.version")
            ]).canonicalData()
            try ledger.register(wire, liveVerifiedConnection: connection, nowMilliseconds: now())
            try budget.send(wire, to: fd)
            if scenario == "disconnect" {
                do {
                    _ = try budget.receive(from: fd)
                    throw IdentityFailure(code: "FIXTURE_UNEXPECTED_RESPONSE")
                } catch let failure as IdentityFailure where failure.code == "IPC_TRUNCATED_FRAME" {
                    ledger.disconnect()
                    guard ledger.terminalCode == "IPC_DISCONNECTED" else { throw IdentityFailure(code: "FIXTURE_ERROR") }
                    print("PASS client disconnected")
                    return
                }
            }
            let receipt = try budget.receive(from: fd)
            if scenario == "wrong" {
                do {
                    _ = try ledger.consume(receipt, liveVerifiedConnection: connection, nowMilliseconds: now())
                    throw IdentityFailure(code: "FIXTURE_UNEXPECTED_RESPONSE")
                } catch let failure as IdentityFailure where failure.code == "IPC_RECEIPT_MISMATCH" {
                    guard ledger.terminalCode == failure.code else { throw IdentityFailure(code: "FIXTURE_ERROR") }
                    print("PASS client refused mismatch")
                    return
                }
            }
            let request = try ledger.consume(receipt, liveVerifiedConnection: connection, nowMilliseconds: now())
            guard request == (try AgentIPCRequest.decode(wire)) else { throw IdentityFailure(code: "FIXTURE_ERROR") }
            if scenario == "duplicate" {
                let second = try budget.receive(from: fd)
                do {
                    _ = try ledger.consume(second, liveVerifiedConnection: connection, nowMilliseconds: now())
                    throw IdentityFailure(code: "FIXTURE_UNEXPECTED_RESPONSE")
                } catch let failure as IdentityFailure where failure.code == "IPC_UNEXPECTED_RECEIPT" {
                    guard ledger.terminalCode == failure.code else { throw IdentityFailure(code: "FIXTURE_ERROR") }
                    print("PASS client refused duplicate")
                    return
                }
            }
            print("PASS client consumed once")
        }
    }
}
