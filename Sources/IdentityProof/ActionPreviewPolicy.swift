import Foundation

/// Dry-run plans and highlights. Guide only points. Live may dispatch after
/// the same identity re-check. None of these modes add a planner or voice path.
public enum AgentActionMode: String, Equatable {
    case live
    case dryRun = "dry-run"
    case guide
}

public enum AgentPreviewAction: String, Equatable, CaseIterable {
    case press
    case setText = "set_text"
    case point
    case circle
}

public struct AgentPreviewPlan: Equatable {
    public var mode: AgentActionMode
    public var action: AgentPreviewAction
    public var ref: CompactElementRef
    public var label: String?
    public var mutatesTarget: Bool
    public var highlight: Bool
    public var circle: Bool

    public init(mode: AgentActionMode, action: AgentPreviewAction, ref: CompactElementRef,
                label: String?, mutatesTarget: Bool, highlight: Bool, circle: Bool) {
        self.mode = mode
        self.action = action
        self.ref = ref
        self.label = label
        self.mutatesTarget = mutatesTarget
        self.highlight = highlight
        self.circle = circle
    }

    public var object: [String: Any] {
        var result: [String: Any] = [
            "mode": mode.rawValue,
            "action": action.rawValue,
            "ref": ref.token,
            "mutatesTarget": mutatesTarget,
            "highlight": highlight,
            "circle": circle,
            "dispatched": false,
        ]
        if let label, !label.isEmpty { result["label"] = label }
        return result
    }
}

public enum ActionPreviewFailure: String, Equatable, Error {
    case unknownMode = "UNKNOWN_MODE"
    case unknownAction = "UNKNOWN_ACTION"
    case guideRefusesMutation = "GUIDE_REFUSES_MUTATION"
    case dryRunRefusesDispatch = "DRY_RUN_REFUSES_DISPATCH"
    case labelTooLong = "LABEL_TOO_LONG"
    case invalidRef = "INVALID_REF"
}

public enum ActionPreviewPolicy {
    public static let maximumLabelBytes = 80

    public static func sanitizeLabel(_ raw: String?) -> Result<String?, ActionPreviewFailure> {
        guard let raw else { return .success(nil) }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return .success(nil) }
        if trimmed.utf8.count > maximumLabelBytes || trimmed.contains(where: { $0.isNewline || $0 == "\0" }) {
            return .failure(.labelTooLong)
        }
        return .success(trimmed)
    }

    public static func plan(mode: AgentActionMode, actionRaw: String, refRaw: String,
                            label: String?, circle: Bool) -> Result<AgentPreviewPlan, ActionPreviewFailure> {
        guard let ref = CompactElementRef.parse(refRaw) else { return .failure(.invalidRef) }
        guard let action = AgentPreviewAction(rawValue: actionRaw) else { return .failure(.unknownAction) }
        switch sanitizeLabel(label) {
        case .failure(let error): return .failure(error)
        case .success(let clean):
            switch mode {
            case .guide:
                if action == .press || action == .setText { return .failure(.guideRefusesMutation) }
                return .success(AgentPreviewPlan(mode: .guide, action: action == .circle || circle ? .circle : .point,
                                                 ref: ref, label: clean, mutatesTarget: false, highlight: true,
                                                 circle: action == .circle || circle))
            case .dryRun:
                if action == .point || action == .circle {
                    return .success(AgentPreviewPlan(mode: .dryRun, action: action, ref: ref, label: clean,
                                                     mutatesTarget: false, highlight: true, circle: action == .circle || circle))
                }
                return .success(AgentPreviewPlan(mode: .dryRun, action: action, ref: ref, label: clean,
                                                 mutatesTarget: false, highlight: true, circle: circle))
            case .live:
                if action == .point || action == .circle { return .failure(.unknownAction) }
                return .success(AgentPreviewPlan(mode: .live, action: action, ref: ref, label: clean,
                                                 mutatesTarget: true, highlight: false, circle: false))
            }
        }
    }

    /// Dry-run and guide never authorize a later live dispatch of the same plan.
    public static func permitsDispatch(_ plan: AgentPreviewPlan) -> Bool {
        plan.mode == .live && plan.mutatesTarget
    }
}
