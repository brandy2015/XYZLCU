import Foundation
import Darwin
#if SWIFT_PACKAGE
import IdentityProof
#endif

private let schedulerLeaseFD: Int32 = 198

private final class ScheduledChild {
    let index: Int
    let pid: pid_t
    let started: Int64
    var outFD: Int32
    var errFD: Int32
    var output = Data(), errors = Data()
    var incomplete = false
    var status: Int32?

    init(index: Int, pid: pid_t, started: Int64, outFD: Int32, errFD: Int32) {
        self.index = index; self.pid = pid; self.started = started
        self.outFD = outFD; self.errFD = errFD
    }
    deinit { if outFD >= 0 { close(outFD) }; if errFD >= 0 { close(errFD) } }

    func poll() -> Bool {
        func drain(_ fd: inout Int32, _ data: inout Data, remaining: Int) -> Bool {
            if fd < 0 { return true }
            var buffer = [UInt8](repeating: 0, count: 8192)
            let n = Darwin.read(fd, &buffer, buffer.count)
            if n == 0 { close(fd); fd = -1; return true }
            if n < 0 {
                if errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR { return true }
                close(fd); fd = -1; return false
            }
            // Continue draining even on overflow so a write worker cannot
            // stall on its output pipe. Never publish partial results.
            guard n <= remaining else { return false }
            data.append(buffer, count: n)
            return true
        }
        let outOK = drain(&outFD, &output, remaining: SchedulerPlan.outputLimit - output.count - errors.count)
        let errOK = drain(&errFD, &errors, remaining: SchedulerPlan.outputLimit - output.count - errors.count)
        if !outOK || !errOK { incomplete = true }
        if status == nil {
            var result: Int32 = 0
            let waited = waitpid(pid, &result, WNOHANG)
            if waited == pid { status = result }
            else if waited < 0 && errno != EINTR {
                incomplete = true
                if errno == ECHILD { status = -1 }
            }
        }
        return status != nil && outFD < 0 && errFD < 0
    }
}

private func launchScheduled(_ task: ScheduledCommand, index: Int, lock: LockInfo,
                             lease: Int32, end: Int64) throws -> ScheduledChild {
    guard let session = lock.focusSession, let birth = lock.processStart,
          let now = SocketExchangeBudget.monotonicMilliseconds(), now < end else {
        try fail("Scheduler binding or deadline unavailable.", code: 75)
    }
    let executable = selfExecutablePath()
    guard executable.hasPrefix("/") else { try fail("Cannot resolve scheduler core.", code: 6) }
    var outPipe: [Int32] = [-1, -1], errPipe: [Int32] = [-1, -1]
    defer { for fd in outPipe + errPipe where fd >= 0 { close(fd) } }
    guard pipe(&outPipe) == 0, pipe(&errPipe) == 0,
          (outPipe + errPipe).allSatisfy({ $0 >= 3 && $0 != schedulerLeaseFD }),
          SocketExchangeBudget.nonblocking(outPipe[0]), SocketExchangeBudget.nonblocking(errPipe[0]) else {
        try fail("Cannot prepare scheduler output pipes.", code: 6)
    }
    var actions: posix_spawn_file_actions_t? = nil
    guard posix_spawn_file_actions_init(&actions) == 0 else { try fail("Cannot prepare scheduler child actions.", code: 6) }
    defer { posix_spawn_file_actions_destroy(&actions) }
    var attrs: posix_spawnattr_t? = nil
    guard posix_spawnattr_init(&attrs) == 0 else { try fail("Cannot prepare scheduler child attributes.", code: 6) }
    defer { posix_spawnattr_destroy(&attrs) }
    guard posix_spawnattr_setflags(&attrs, Int16(POSIX_SPAWN_CLOEXEC_DEFAULT)) == 0,
          posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0) == 0,
          posix_spawn_file_actions_adddup2(&actions, outPipe[1], 1) == 0,
          posix_spawn_file_actions_adddup2(&actions, errPipe[1], 2) == 0,
          posix_spawn_file_actions_adddup2(&actions, lease, schedulerLeaseFD) == 0 else {
        try fail("Cannot configure scheduler child descriptors.", code: 6)
    }
    // No caller-specific overrides, session socket, daemon mode or hidden
    // worker environment can leak into a scheduled command.
    var environment = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("XYZLCU_") }
    environment["XYZLCU_SESSION"] = task.session
    environment["XYZLCU_DAEMON"] = "0"
    environment["XYZLCU_AUTO_RESTART"] = "0"
    environment["XYZLCU_SCHEDULED_SESSION"] = session
    environment["XYZLCU_SCHEDULED_PID"] = String(lock.pid)
    environment["XYZLCU_SCHEDULED_WINDOW"] = String(lock.windowId)
    environment["XYZLCU_SCHEDULED_BIRTH"] = birth
    environment["XYZLCU_SCHEDULED_DEADLINE_MS"] = String(end)
    let argv = ([executable] + task.argv).map { strdup($0) }
    let env = environment.map { strdup("\($0.key)=\($0.value)") }
    defer { for p in argv + env { free(p) } }
    guard argv.allSatisfy({ $0 != nil }), env.allSatisfy({ $0 != nil }),
          let beforeSpawn = SocketExchangeBudget.monotonicMilliseconds(), beforeSpawn < end else {
        try fail("Scheduler deadline or allocation failure before spawn.", code: 75)
    }
    var pid: pid_t = 0
    let rc = posix_spawn(&pid, executable, &actions, &attrs, argv + [nil], env + [nil])
    guard rc == 0, pid > 0 else { try fail("Scheduled child launch failed: \(rc).", code: 6) }
    let child = ScheduledChild(index: index, pid: pid, started: beforeSpawn, outFD: outPipe[0], errFD: errPipe[0])
    outPipe[0] = -1; errPipe[0] = -1
    return child
}

func runScheduler(_ argv: [String]) throws -> Int32 {
    guard argv == ["schedule"], namedAgentSession == nil,
          ProcessInfo.processInfo.environment["XYZLCU_SCHEDULED_SESSION"] == nil else {
        try fail("schedule accepts one JSON plan on stdin outside a named session.", code: 4)
    }
    var data = Data()
    // Bounded complete input; stdin collection is outside the execution budget.
    while true {
        let chunk = try FileHandle.standardInput.read(upToCount: min(8192, SchedulerPlan.inputLimit + 1 - data.count)) ?? Data()
        if chunk.isEmpty { break }
        data.append(chunk)
        guard data.count <= SchedulerPlan.inputLimit else { try fail("Scheduler input too large.", code: 4) }
    }
    guard let plan = SchedulerPlan.parse(data) else { try fail("Invalid scheduler plan or unsupported command.", code: 4) }
    let (code, response) = try executeSchedulerPlan(plan)
    out(response)
    return code
}

func executeSchedulerPlan(_ plan: SchedulerPlan, pinned: [SchedulerPinnedBinding]? = nil) throws -> (Int32, [String: Any]) {
    guard pinned == nil || pinned?.count == plan.tasks.count else {
        try fail("Invalid queued binding snapshot.", code: 4)
    }
    let lease = try acquireSchedulerLease()
    defer { close(lease) } // child duplicates hold the same flock until exit
    guard lease != schedulerLeaseFD, let now = SocketExchangeBudget.monotonicMilliseconds(),
          let deadline = CommandDeadline.make(now: now, timeout: plan.timeoutMs) else { try fail("Scheduler deadline unavailable.", code: 75) }
    let end = deadline.milliseconds
    // Validate the entire batch and snapshot binding before any child starts.
    var bindings: [LockInfo] = []
    for (index, task) in plan.tasks.enumerated() {
        guard let binding = try schedulerBinding(task.session), focusWindowInfo(binding) != nil,
              pinned.map({ SchedulerPinnedBinding(binding) == $0[index] }) ?? true else {
            try fail("Scheduler task \(task.id) has no valid existing focus binding; no task launched.", code: 4)
        }
        bindings.append(binding)
    }
    let pids = bindings.map(\.pid)
    guard let graph = plan.graph(pids: pids) else {
        try fail("Scheduler dependency cycle conflicts with same-PID FIFO; no task launched.", code: 4)
    }
    let journal = try plan.batchID.map { try SchedulerJournal(id: $0, plan: plan, pids: pids, windows: bindings.map(\.windowId)) }
    var pending = Array(plan.tasks.indices), running: [ScheduledChild] = []
    var completed = Set<Int>(), failed = Set<Int>()
    var nextInteraction: [Int32: Int64] = [:]
    var results = [[String: Any]?](repeating: nil, count: plan.tasks.count)
    let monitor = plan.adaptive ? SchedulerResourceMonitor(ceiling: plan.slots) : nil
    var peak = 0
    var backpressureMs: Int64 = 0
    var lastPressureTick: Int64?
    func base(_ i: Int, _ state: String) -> [String: Any] {
        ["id": plan.tasks[i].id, "session": plan.tasks[i].session,
         "targetPID": Int(pids[i]), "windowId": Int(bindings[i].windowId), "state": state,
         "priority": plan.tasks[i].priority, "depends_on": plan.tasks[i].dependsOn]
    }
    func cancelPending() throws {
        for i in pending {
            try journal?.transition(i, state: "not_started_cancelled")
            results[i] = base(i, "not_started_cancelled")
            failed.insert(i)
        }
        pending.removeAll()
    }
    while !pending.isEmpty || !running.isEmpty {
        if !pending.isEmpty, try journal?.cancellationRequested() == true { try cancelPending() }
        let tick = SocketExchangeBudget.monotonicMilliseconds() ?? end
        if tick >= end {
            if let last = lastPressureTick { backpressureMs += max(0, end - last) }
            for i in pending {
                try journal?.transition(i, state: "not_started_deadline")
                results[i] = base(i, "not_started_deadline")
            }
            for child in running {
                var row = base(child.index, "outcome_uncertain_deadline")
                row["workerPID"] = Int(child.pid); row["startedMs"] = child.started - now
                try journal?.transition(child.index, state: "outcome_uncertain_deadline", workerPID: child.pid)
                results[child.index] = row
            }
            // Do not kill a read/write worker or release its application lock.
            // The inherited scheduler flock also survives supervisor exit.
            break
        }
        var remaining: [ScheduledChild] = []
        for child in running {
            guard child.poll() else { remaining.append(child); continue }
            let i = child.index, status = child.status ?? -1
            let okExit = status == 0
            let payload = (!child.incomplete ? try? JSONSerialization.jsonObject(with: child.output) as? [String: Any] : nil) ?? nil
            let complete = !child.incomplete && payload != nil && status >= 0 && status & 0x7f == 0
            let writeVerified = plan.tasks[i].argv.first != "set-text" || payload?["verified"] as? Bool == true
            let succeeded = complete && okExit && writeVerified && (payload?["ok"] as? Bool != false)
            var row = base(i, succeeded ? "completed" : "failed_or_uncertain")
            row["workerPID"] = Int(child.pid); row["startedMs"] = child.started - now
            row["finishedMs"] = (SocketExchangeBudget.monotonicMilliseconds() ?? end) - now
            if complete { row["exitCode"] = (status >> 8) & 0xff; row["result"] = payload }
            try journal?.transition(i, state: succeeded ? "completed" : "failed_or_uncertain", workerPID: child.pid)
            if succeeded {
                completed.insert(i)
                if plan.tasks[i].argv.first == "set-text" {
                    nextInteraction[pids[i]] = (SocketExchangeBudget.monotonicMilliseconds() ?? end) + Int64(plan.interactionIntervalMs)
                }
            } else { failed.insert(i) }
            results[i] = row
        }
        running = remaining
        // Propagate explicit and implicit failures to a fixed point before
        // considering new launches. Unrelated PID queues continue.
        func propagateFailures() throws {
            var changed = true
            while changed {
                changed = false
                for i in pending {
                    let parents = graph.failedParents(i, failed: failed)
                    guard !parents.isEmpty else { continue }
                    let explicit = parents.contains { graph.explicit[i].contains($0) }
                    var row = base(i, explicit ? "not_started_dependency_failed" : "not_started_predecessor_failed")
                    row["blockedBy"] = parents.map { plan.tasks[$0].id }
                    try journal?.transition(i, state: explicit ? "not_started_dependency_failed" : "not_started_predecessor_failed")
                    results[i] = row
                    failed.insert(i)
                    pending.removeAll { $0 == i }
                    changed = true
                }
            }
        }
        try propagateFailures()
        let admission = monitor?.admission(at: tick) ?? plan.slots
        let waiting = graph.nextReady(pending: pending, completed: completed) != nil
        if let last = lastPressureTick { backpressureMs += max(0, tick - last) }
        lastPressureTick = waiting && running.count >= admission && admission < plan.slots ? tick : nil
        while running.count < admission,
              let eligibleAt = SocketExchangeBudget.monotonicMilliseconds(),
              let i = graph.nextReady(pending: pending.filter {
                  (nextInteraction[pids[$0]] ?? 0) <= eligibleAt
              }, completed: completed) {
            guard let current = SocketExchangeBudget.monotonicMilliseconds(), current < end,
                  running.count < (monitor?.admission(at: current) ?? plan.slots) else { break }
            // Persist intent BEFORE spawn; if persistence fails, stop
            // admission and leave prior intents recoverable as uncertain.
            if let journal, try !journal.beginDispatch(i) {
                try cancelPending()
                break
            }
            pending.removeAll { $0 == i }
            let child: ScheduledChild
            do {
                child = try launchScheduled(plan.tasks[i], index: i, lock: bindings[i], lease: lease, end: end)
            } catch {
                try journal?.transition(i, state: "not_started_launch_failed")
                results[i] = base(i, "not_started_launch_failed")
                failed.insert(i)
                try propagateFailures()
                continue
            }
            running.append(child); peak = max(peak, running.count)
            try journal?.transition(i, state: "running", workerPID: child.pid)
        }
        if !pending.isEmpty || !running.isEmpty { usleep(5_000) }
    }
    let rows = results.enumerated().map { $0.element ?? base($0.offset, "not_started") }
    let succeeded = rows.allSatisfy { $0["state"] as? String == "completed" }
    var resource = monitor?.report() ?? ["mode":"fixed", "minSlots":plan.slots, "maxSlots":plan.slots, "finalSlots":plan.slots]
    resource["backpressureMs"] = backpressureMs
    resource["perPIDLimit"] = 1
    resource["interactionIntervalMs"] = plan.interactionIntervalMs
    try journal?.finish()
    var response: [String: Any] = ["ok": succeeded, "peakWorkers": peak, "slots": plan.slots, "resource":resource, "results": rows]
    if let id = plan.batchID { response["batch_id"] = id }
    let code: Int32 = succeeded ? 0 : (rows.contains { ["outcome_uncertain_deadline", "not_started_deadline"].contains($0["state"] as? String ?? "") } ? 75 : 1)
    return (code, response)
}
