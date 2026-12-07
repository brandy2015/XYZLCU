import Foundation
import Darwin
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// Public macOS memory-pressure notifications are advisory and asynchronous.
/// No notification is not proof of sufficient free memory.
final class SchedulerResourceMonitor {
    private let lock = NSLock()
    private var pressure: SchedulerMemoryPressure?
    private let source: DispatchSourceMemoryPressure
    private var previous: [UInt32]?
    private var controller: SchedulerResourceController
    private var lastSample: Int64?
    private(set) var samples = 0
    private(set) var adjustments = 0
    private(set) var minLimit = 1
    private(set) var maxLimit = 1
    private(set) var latestCPU: Double?

    init(ceiling: Int) {
        controller = .init(ceiling: ceiling)
        source = DispatchSource.makeMemoryPressureSource(eventMask: [.normal, .warning, .critical],
                                                          queue: DispatchQueue(label: "xyzlcu.scheduler.pressure"))
        source.setEventHandler { [weak self] in
            guard let self else { return }
            let event = self.source.data
            self.lock.lock()
            self.pressure = event.contains(.critical) ? .critical : event.contains(.warning) ? .warning : .normal
            self.lock.unlock()
        }
        source.activate()
    }
    deinit { source.cancel() }

    private func cpuTicks() -> [UInt32]? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard status == KERN_SUCCESS, count >= 4 else { return nil }
        return [info.cpu_ticks.0, info.cpu_ticks.1, info.cpu_ticks.2, info.cpu_ticks.3]
    }

    func admission(at now: Int64) -> Int {
        lock.lock()
        let currentPressure = pressure ?? .normal
        lock.unlock()
        let old = controller.limit
        // Pressure events reduce admission on the next loop, not only on
        // the periodic CPU sample. Recovery uses distinct sampled intervals.
        if currentPressure != .normal {
            _ = controller.update(cpuBusy: nil, pressure: currentPressure)
            previous = nil; lastSample = nil; latestCPU = nil
        } else if lastSample == nil || now - (lastSample ?? now) >= 250 {
            lastSample = now; samples += 1
            let ticks = cpuTicks()
            var busy: Double?
            if let ticks, let previous {
                let deltas = zip(ticks, previous).map { UInt64($0.0 &- $0.1) }
                let total = deltas.reduce(0, +)
                if total > 0 {
                    // Darwin CPU_STATE_IDLE is index 2 (user, system, idle, nice).
                    busy = Double(total - deltas[Int(CPU_STATE_IDLE)]) / Double(total)
                }
            }
            previous = ticks; latestCPU = busy
            _ = controller.update(cpuBusy: busy, pressure: currentPressure)
        }
        let limit = controller.limit
        if old != limit { adjustments += 1 }
        minLimit = min(minLimit, limit); maxLimit = max(maxLimit, limit)
        return limit
    }

    func report() -> [String: Any] {
        lock.lock(); let currentPressure = pressure; lock.unlock()
        var result: [String: Any] = ["mode":"adaptive", "samples":samples, "adjustments":adjustments,
                                     "minSlots":minLimit, "maxSlots":maxLimit,
                                     "finalSlots":controller.limit, "lastPressureNotification":currentPressure?.rawValue ?? "none"]
        if let latestCPU { result["lastCPUBusy"] = latestCPU }
        return result
    }
}
