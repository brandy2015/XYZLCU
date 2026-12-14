import Foundation

/// Development-only admission model. No socket, IPC listener, OS action, or
/// authorization acquisition is implemented here. A future trusted transport
/// adapter must independently authenticate BOTH endpoints on the live connection
/// and supply these facts. Never construct them from a request or peer assertion.
public struct AgentIPCPeer: Equatable {
    public let uid: UInt32
    public let guiSession: UUID
    public let processIdentitySHA256: String

    public init(uid: UInt32, guiSession: UUID, processIdentitySHA256: String) {
        self.uid = uid
        self.guiSession = guiSession
        self.processIdentitySHA256 = processIdentitySHA256
    }

    fileprivate var valid: Bool {
        uid != 0 && processIdentitySHA256.utf8.count == 64 &&
            processIdentitySHA256.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
}

public struct AgentIPCConnection: Equatable {
    public let id: UUID
    public let client: AgentIPCPeer
    public let agent: AgentIPCPeer

    public init(id: UUID, client: AgentIPCPeer, agent: AgentIPCPeer) {
        self.id = id
        self.client = client
        self.agent = agent
    }

    fileprivate var valid: Bool {
        client.valid && agent.valid && client.uid == agent.uid &&
            client.guiSession == agent.guiSession &&
            client.processIdentitySHA256 != agent.processIdentitySHA256
    }
}

/// Deliberately no arbitrary commands, target IDs, paths, payloads or GUI actions.
public enum AgentIPCDiagnostic: String, CaseIterable, Hashable {
    case version = "probe.version"
    case status = "probe.status"
}

public struct AgentIPCRequest: Equatable {
    public static let maximumBytes = 4096
    public static let protocolVersion = "1"

    public let sessionID: UUID
    public let requestID: UUID
    public let sequence: UInt64
    public let deadlineMilliseconds: Int64
    public let operation: AgentIPCDiagnostic

    public static func decode(_ data: Data) throws -> Self {
        let root = try JSONValue.parse(data, maximumBytes: maximumBytes, maximumDepth: 2)
        guard let fields = root.object,
              Set(fields.keys) == ["protocol", "session", "request", "sequence", "deadline_ms", "operation"],
              let version = fields["protocol"]?.string else {
            throw IdentityFailure(code: "INVALID_REQUEST")
        }
        guard version == protocolVersion else { throw IdentityFailure(code: "IPC_PROTOCOL_UNSUPPORTED") }
        guard let session = fields["session"]?.string, let sessionID = UUID(uuidString: session),
              sessionID.uuidString.lowercased() == session,
              let request = fields["request"]?.string, let requestID = UUID(uuidString: request),
              requestID.uuidString.lowercased() == request,
              let sequence = fields["sequence"]?.string, let seq = UInt64(sequence),
              seq > 0, String(seq) == sequence,
              let deadline = fields["deadline_ms"]?.string, let end = Int64(deadline),
              end > 0, String(end) == deadline,
              let op = fields["operation"]?.string else {
            throw IdentityFailure(code: "INVALID_REQUEST")
        }
        guard let operation = AgentIPCDiagnostic(rawValue: op) else {
            throw IdentityFailure(code: "IPC_OPERATION_REFUSED")
        }
        return Self(sessionID: sessionID, requestID: requestID, sequence: seq,
                    deadlineMilliseconds: end, operation: operation)
    }
}

/// Reference identity prevents accidental value-copy forks of replay history.
/// A mutex orders admission, revocation and disconnect; the future adapter
/// must still serialize live identity/clock acquisition and dispatch. No OS
/// primitive runs under this lock. The caller supplies a fresh observation at
/// every transition. Approval is local configuration, not a wire operation.
/// Admitted metadata is NOT a dispatch capability or proof of execution.
public final class AgentIPCAdmission {
    public static let maximumLifetimeMilliseconds: Int64 = 60_000
    public static let maximumRequestMilliseconds: Int64 = 5_000
    public static let maximumRequests = 64

    public let sessionID: UUID
    private let connection: AgentIPCConnection
    private let allowed: Set<AgentIPCDiagnostic>
    private let expiresAt: Int64
    private var lastNow: Int64
    private let mutex = NSLock()
    private var seen = Set<UUID>()
    private var lastSequence: UInt64 = 0
    private var refusalCode: String?
    public var terminalCode: String? {
        mutex.lock(); defer { mutex.unlock() }
        return refusalCode
    }

    public init(sessionID: UUID, verifiedConnection: AgentIPCConnection,
                locallyApprovedDiagnostics: Set<AgentIPCDiagnostic>,
                nowMilliseconds: Int64, expiresAtMilliseconds: Int64) throws {
        guard verifiedConnection.valid, !locallyApprovedDiagnostics.isEmpty,
              nowMilliseconds >= 0, expiresAtMilliseconds > nowMilliseconds,
              expiresAtMilliseconds - nowMilliseconds <= Self.maximumLifetimeMilliseconds else {
            throw IdentityFailure(code: "IPC_SESSION_INVALID")
        }
        self.sessionID = sessionID
        connection = verifiedConnection
        allowed = locallyApprovedDiagnostics
        expiresAt = expiresAtMilliseconds
        lastNow = nowMilliseconds
    }

    public func revoke() {
        mutex.lock(); defer { mutex.unlock() }
        if refusalCode == nil { refusalCode = "IPC_REVOKED" }
    }

    public func disconnect() {
        mutex.lock(); defer { mutex.unlock() }
        if refusalCode == nil { refusalCode = "IPC_DISCONNECTED" }
    }

    /// No untrusted identity fields are accepted by the decoder. Authentication
    /// failure or clock regression permanently closes this instance.
    public func admit(_ wire: Data, liveVerifiedConnection: AgentIPCConnection?,
                      nowMilliseconds: Int64) throws -> AgentIPCRequest {
        mutex.lock(); defer { mutex.unlock() }
        if let refusalCode { throw IdentityFailure(code: refusalCode) }
        guard let liveVerifiedConnection, liveVerifiedConnection.valid,
              liveVerifiedConnection == connection else {
            refusalCode = "IPC_PEER_UNVERIFIED"
            throw IdentityFailure(code: "IPC_PEER_UNVERIFIED")
        }
        guard nowMilliseconds >= lastNow else {
            refusalCode = "IPC_CLOCK_INVALID"
            throw IdentityFailure(code: "IPC_CLOCK_INVALID")
        }
        lastNow = nowMilliseconds
        guard nowMilliseconds < expiresAt else {
            refusalCode = "IPC_SESSION_EXPIRED"
            throw IdentityFailure(code: "IPC_SESSION_EXPIRED")
        }
        guard seen.count < Self.maximumRequests else {
            refusalCode = "IPC_CAPACITY_EXHAUSTED"
            throw IdentityFailure(code: "IPC_CAPACITY_EXHAUSTED")
        }
        let request = try AgentIPCRequest.decode(wire)
        guard request.sessionID == sessionID else { throw IdentityFailure(code: "IPC_SESSION_MISMATCH") }
        guard allowed.contains(request.operation) else { throw IdentityFailure(code: "IPC_OPERATION_REFUSED") }
        guard request.deadlineMilliseconds > nowMilliseconds,
              request.deadlineMilliseconds <= expiresAt,
              request.deadlineMilliseconds - nowMilliseconds <= Self.maximumRequestMilliseconds else {
            throw IdentityFailure(code: "IPC_DEADLINE_INVALID")
        }
        guard !seen.contains(request.requestID), request.sequence == lastSequence + 1 else {
            throw IdentityFailure(code: "IPC_REPLAY_OR_SEQUENCE")
        }
        seen.insert(request.requestID)
        lastSequence = request.sequence
        return request
    }
}
