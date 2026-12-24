import Foundation

/// Client-side, connection-local, single-flight diagnostic receipt ledger.
/// This consumes admission metadata exactly once; it never authorizes GUI
/// dispatch or proves execution. The transport owner must authenticate peers
/// independently, obtain fresh clock/identity observations, serialize I/O,
/// and close the actual connection on failure. No wire identity is trusted.
public final class AgentIPCPendingReceipt {
    private struct Pending {
        let request: AgentIPCRequest
        let wire: Data
    }

    private let mutex = NSLock()
    private let admission: AgentIPCAdmission
    private let connection: AgentIPCConnection
    private let expiresAt: Int64
    private var lastNow: Int64
    private var pending: Pending?
    private var refusal: String?

    public init(sessionID: UUID, verifiedConnection: AgentIPCConnection,
                locallyApprovedDiagnostics: Set<AgentIPCDiagnostic>,
                nowMilliseconds: Int64, expiresAtMilliseconds: Int64) throws {
        admission = try AgentIPCAdmission(sessionID: sessionID,
            verifiedConnection: verifiedConnection,
            locallyApprovedDiagnostics: locallyApprovedDiagnostics,
            nowMilliseconds: nowMilliseconds, expiresAtMilliseconds: expiresAtMilliseconds)
        connection = verifiedConnection
        expiresAt = expiresAtMilliseconds
        lastNow = nowMilliseconds
    }

    public var terminalCode: String? {
        mutex.lock(); defer { mutex.unlock() }
        return refusal
    }

    private func closeLocked(_ code: String) {
        if refusal == nil { refusal = code }
        pending = nil
        admission.revoke()
    }

    public func revoke() {
        mutex.lock(); defer { mutex.unlock() }
        closeLocked("IPC_REVOKED")
    }

    public func disconnect() {
        mutex.lock(); defer { mutex.unlock() }
        closeLocked("IPC_DISCONNECTED")
    }

    /// Must be called under mutex; observes local facts, not OS APIs.
    private func checkLocked(_ live: AgentIPCConnection?, _ now: Int64) throws {
        if let refusal { throw IdentityFailure(code: refusal) }
        guard live == connection else {
            closeLocked("IPC_PEER_UNVERIFIED")
            throw IdentityFailure(code: "IPC_PEER_UNVERIFIED")
        }
        guard now >= lastNow else {
            closeLocked("IPC_CLOCK_INVALID")
            throw IdentityFailure(code: "IPC_CLOCK_INVALID")
        }
        lastNow = now
        guard now < expiresAt else {
            closeLocked("IPC_SESSION_EXPIRED")
            throw IdentityFailure(code: "IPC_SESSION_EXPIRED")
        }
    }

    /// Register before sending. Even a failed send must close/disconnect;
    /// no retry or reconstruction of this pending request is permitted.
    public func register(_ exactWire: Data, liveVerifiedConnection: AgentIPCConnection?,
                         nowMilliseconds: Int64) throws {
        mutex.lock(); defer { mutex.unlock() }
        try checkLocked(liveVerifiedConnection, nowMilliseconds)
        guard pending == nil else { throw IdentityFailure(code: "IPC_REQUEST_PENDING") }
        let request: AgentIPCRequest
        do {
            request = try admission.admit(exactWire,
                liveVerifiedConnection: liveVerifiedConnection, nowMilliseconds: nowMilliseconds)
        } catch {
            if let code = admission.terminalCode { closeLocked(code) }
            throw error
        }
        pending = Pending(request: request, wire: exactWire)
    }

    /// One successful transition returns the exact locally retained metadata.
    /// No external callbacks or sinks execute under the mutex. A later
    /// revocation cannot recall already consumed metadata.
    public func consume(_ receipt: Data, liveVerifiedConnection: AgentIPCConnection?,
                        nowMilliseconds: Int64) throws -> AgentIPCRequest {
        mutex.lock(); defer { mutex.unlock() }
        try checkLocked(liveVerifiedConnection, nowMilliseconds)
        guard let current = pending else {
            closeLocked("IPC_UNEXPECTED_RECEIPT")
            throw IdentityFailure(code: "IPC_UNEXPECTED_RECEIPT")
        }
        guard nowMilliseconds < current.request.deadlineMilliseconds else {
            closeLocked("IPC_DEADLINE_INVALID")
            throw IdentityFailure(code: "IPC_DEADLINE_INVALID")
        }
        do {
            try AgentIPCAdmissionReceipt.verify(receipt, expectedWire: current.wire)
        } catch {
            closeLocked("IPC_RECEIPT_MISMATCH")
            throw IdentityFailure(code: "IPC_RECEIPT_MISMATCH")
        }
        pending = nil
        return current.request
    }
}
