import Foundation

/// AX success is provider return, never proof of the intended business effect.
public enum AXWorkerPhase: String, Codable {
    case prepared, invoking, axReturned, providerError, refusedBeforeInvocation, launchFailed

    public var terminal: Bool {
        switch self {
        case .prepared, .invoking: return false
        default: return true
        }
    }

    public var invocationMayHaveOccurred: Bool {
        switch self {
        case .invoking, .axReturned, .providerError: return true
        default: return false
        }
    }

    public var requiresAcknowledgment: Bool {
        !terminal || self == .providerError
    }

    public func permitsTransition(to next: Self) -> Bool {
        switch (self, next) {
        case (.prepared, .invoking), (.prepared, .refusedBeforeInvocation),
             (.prepared, .launchFailed), (.invoking, .axReturned),
             (.invoking, .providerError): return true
        default: return false
        }
    }
}
