import ApplicationServices

/// Read-only capability evidence. A role match is not an action grant.
/// Provider errors and malformed samples are not explicit non-support.
public struct AXPressCapability: Equatable {
    public enum ActionState: String {
        case advertised, notAdvertised, unavailable, malformed
    }
    public enum EnabledState: String {
        case enabled, disabled, unavailable, malformed
    }

    public let actionState: ActionState
    public let enabledState: EnabledState
    public let actionStatus: Int32
    public let enabledStatus: Int32
    public let actions: [String]?

    public var canAttemptPress: Bool {
        actionState == .advertised && enabledState == .enabled
    }

    public init(actionStatus: AXError, actions: [String]?,
                enabledStatus: AXError, enabled: Bool?) {
        self.actionStatus = actionStatus.rawValue
        self.enabledStatus = enabledStatus.rawValue
        if actionStatus != .success {
            self.actions = nil
            actionState = .unavailable
        } else if let actions, actions.count <= 128,
                  actions.allSatisfy({ !$0.isEmpty && $0.utf16.count <= 128 }) {
            self.actions = actions
            actionState = actions.contains(kAXPressAction) ? .advertised : .notAdvertised
        } else {
            self.actions = nil
            actionState = .malformed
        }
        if enabledStatus != .success {
            enabledState = .unavailable
        } else if let enabled {
            enabledState = enabled ? .enabled : .disabled
        } else {
            enabledState = .malformed
        }
    }
}
