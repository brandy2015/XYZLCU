import ApplicationServices

/// Provider failure is not evidence of non-dispatch. Only the explicit
/// unsupported response for the requested operation authorizes a fallback.
public enum AXFallbackDisposition: Equatable {
    case accepted
    case unsupported
    case uncertain

    public enum Operation {
        case action
        case attributeWrite
    }

    public static func classify(_ status: AXError, operation: Operation) -> Self {
        switch status {
        case .success:
            return .accepted
        case .notImplemented:
            return .unsupported
        case .actionUnsupported where operation == .action:
            return .unsupported
        case .attributeUnsupported where operation == .attributeWrite:
            return .unsupported
        default:
            return .uncertain
        }
    }
}
