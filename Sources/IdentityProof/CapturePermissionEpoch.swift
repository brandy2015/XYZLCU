import Foundation

/// Command/run-loop owned state. Every observation must come from a fresh
/// permission preflight, not from a stored positive result. A denial invalidates
/// all requests which began in the preceding epoch. It is not an OS authority
/// token and cannot detect a revoke/regrant that occurs between observations.
public struct CapturePermissionEpoch {
    private var epoch = UUID()

    public init() {}

    public mutating func observe(granted: Bool) -> UUID? {
        guard granted else {
            epoch = UUID()
            return nil
        }
        return epoch
    }
}

/// A denied or invalidated capture cannot resume when permission returns.
/// The caller must create a new request, with all original target checks.
public struct CapturePermissionRequest {
    private var epoch: UUID?
    public private(set) var refused = false

    public init() {}

    public mutating func validate(_ observation: UUID?) -> Bool {
        guard !refused, let observation,
              epoch == nil || epoch == observation else {
            refused = true
            return false
        }
        epoch = observation
        return true
    }
}
