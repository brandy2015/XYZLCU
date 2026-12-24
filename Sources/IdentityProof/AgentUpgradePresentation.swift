import Foundation

/// Compact Agent menu-bar presentation for 0.15.2 / 0.15.3 controls: Guide
/// mode, session-scope, takeover / loop-breaker, and live latency p50/p95.
/// Kept free of AppKit so the strings can be unit-tested. Status pills stay
/// short so the redesigned header never truncates them.
public enum AgentUpgradePresentation {
    public static func guideBadge(enabled: Bool) -> (text: String, tone: AgentControlMenuPresentation.Tone) {
        enabled ? ("Guide", .orange) : ("Live", .green)
    }

    public static func scopeSummary(allowedCount: Int, clipboardRead: Bool, clipboardWrite: Bool) -> String {
        let apps = allowedCount <= 0 ? "不限制应用" : "允许 \(allowedCount) 个应用"
        let clip: String
        switch (clipboardRead, clipboardWrite) {
        case (true, true): clip = "剪贴板读写开"
        case (true, false): clip = "剪贴板只读"
        case (false, true): clip = "剪贴板只写"
        case (false, false): clip = "剪贴板关闭"
        }
        return "\(apps) · \(clip)"
    }

    public static func takeoverSummary(takeoverPending: Bool, loopHistory: Int, agentMode: AgentControlMode) -> (text: String, tone: AgentControlMenuPresentation.Tone) {
        if agentMode == .stopped { return ("已紧急停止", .red) }
        if agentMode == .takeover || takeoverPending { return ("用户接管中", .orange) }
        if loopHistory >= ActionLoopBreaker.identicalClickLimit { return ("循环熔断", .orange) }
        return ("可派发", .green)
    }

    public static func latencySummary(p50: Double?, p95: Double?, samples: Int) -> String {
        guard samples > 0 else { return "延迟 · 尚无样本" }
        return "延迟 p50 \(LatencyTelemetry.formatMs(p50)) ms · p95 \(LatencyTelemetry.formatMs(p95)) ms"
    }

    public static func compactLatency(from samples: [LatencyTelemetry.Sample]) -> String {
        let agg = LatencyTelemetry.aggregate(samples)
        return latencySummary(p50: agg.p50["total"], p95: agg.p95["total"], samples: agg.count)
    }
}
