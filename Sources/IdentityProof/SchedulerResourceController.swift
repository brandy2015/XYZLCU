import Foundation

public enum SchedulerMemoryPressure: String {
    case normal, warning, critical
}

/// Admission control only. Existing children retain all leases and are
/// never preempted when the admission limit decreases.
public struct SchedulerResourceController {
    public let ceiling: Int
    public private(set) var limit: Int = 1
    private var healthySamples = 0

    public init(ceiling: Int) {
        self.ceiling = min(4, max(1, ceiling))
    }

    public mutating func update(cpuBusy: Double?, pressure: SchedulerMemoryPressure) -> Int {
        if pressure == .critical {
            limit = 0; healthySamples = 0; return limit
        }
        if pressure == .warning {
            limit = 1; healthySamples = 0; return limit
        }
        guard let cpuBusy, cpuBusy.isFinite, (0...1).contains(cpuBusy) else {
            limit = min(limit, 1); healthySamples = 0; return limit
        }
        if cpuBusy >= 0.85 {
            limit = min(limit, 1); healthySamples = 0
        } else if cpuBusy <= 0.60 {
            healthySamples += 1
            if healthySamples >= 3 {
                limit = min(ceiling, limit + 1)
                healthySamples = 0
            }
        } else {
            healthySamples = 0
            // Recover from a critical pause without jumping to full capacity.
            limit = max(1, limit)
        }
        return limit
    }
}
