import ApplicationServices
import Darwin

/// Classify the public AX PID lookup without treating an unknown provider
/// or a foreign process as an owned control.
public enum AXOwnerPID: Equatable {
    case owned
    case unavailable(Int32)
    case invalid
    case differentProcess

    public static func classify(status: AXError, observed: pid_t, expected: pid_t) -> Self {
        guard status == .success else { return .unavailable(status.rawValue) }
        guard observed > 0, expected > 0 else { return .invalid }
        return observed == expected ? .owned : .differentProcess
    }
}
