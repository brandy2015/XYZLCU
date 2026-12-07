import Foundation
import Darwin
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// Local single-stream supervisor, not an installed daemon. All AppKit/AX
/// preflight and batch execution remains on the main thread. The input
/// reader only parses and snapshots private named-session records.
private struct QueuedSchedulerBatch {
    let id: String
    let plan: SchedulerPlan
    let bindings: [SchedulerPinnedBinding]
    let acceptedAt: Int64
}

private final class SchedulerStreamQueue {
    private let condition = NSCondition()
    private let outputLock = NSLock()
    private var pending: [QueuedSchedulerBatch] = []
    private var seen = Set<String>()
    private var inputEnded = false
    private var halted = false
    private var inputFailed = false

    func emit(_ frame: [String: Any]) -> Bool {
        outputLock.lock()
        defer { outputLock.unlock() }
        do {
            var data = try JSONSerialization.data(withJSONObject: frame, options: [.sortedKeys, .withoutEscapingSlashes])
            data.append(10)
            try FileHandle.standardOutput.write(contentsOf: data)
            return true
        } catch { return false }
    }

    func stopInput(failed: Bool) {
        condition.lock()
        inputEnded = true
        if failed { inputFailed = true; halted = true }
        condition.broadcast()
        condition.unlock()
    }

    private func reject(_ frame: [String: Any]) -> Bool {
        condition.lock(); defer { condition.unlock() }
        return !halted && emit(frame)
    }

    func submit(_ data: Data) -> Bool {
        // No arbitrary commands or envelopes: exactly one existing plan per line.
        guard let plan = SchedulerPlan.parse(data), let id = plan.batchID else {
            return reject(["event":"rejected","reason":"invalid_plan_or_missing_batch_id"])
        }
        var bindings: [SchedulerPinnedBinding] = []
        do {
            for task in plan.tasks {
                guard let lock = try schedulerBinding(task.session), let binding = SchedulerPinnedBinding(lock) else {
                    return reject(["event":"rejected","batch_id":id,"reason":"binding_unavailable"])
                }
                bindings.append(binding)
            }
        } catch { return reject(["event":"rejected","batch_id":id,"reason":"binding_unavailable"]) }
        guard plan.graph(pids: bindings.map(\.pid)) != nil,
              let now = SocketExchangeBudget.monotonicMilliseconds() else {
            return reject(["event":"rejected","batch_id":id,"reason":"invalid_graph_or_clock"])
        }
        condition.lock()
        defer { condition.unlock() }
        if halted { return false }
        if seen.contains(id) {
            return emit(["event":"rejected","batch_id":id,"reason":"duplicate_stream_id"])
        }
        if seen.count >= SchedulerStreamPolicy.submissionLimit {
            return emit(["event":"rejected","batch_id":id,"reason":"stream_submission_limit"])
        }
        if pending.count >= SchedulerStreamPolicy.queueLimit {
            return emit(["event":"rejected","batch_id":id,"reason":"queue_full"])
        }
        // Acknowledgement precedes eligibility. It means memory admission,
        // not durable storage, a successful preflight, or dispatch.
        guard emit(["event":"accepted","batch_id":id,"durable":false,"queued":pending.count+1]) else {
            halted = true; inputFailed = true; condition.broadcast(); return false
        }
        seen.insert(id)
        pending.append(.init(id:id, plan:plan, bindings:bindings, acceptedAt:now))
        condition.signal()
        return true
    }

    func readInput() {
        var decoder = SchedulerStreamDecoder()
        var buffer = [UInt8](repeating: 0, count: 8192)
        while true {
            let n = Darwin.read(STDIN_FILENO, &buffer, buffer.count)
            if n < 0, errno == EINTR { continue }
            if n < 0 { stopInput(failed:true); return }
            if n == 0 {
                // Incomplete frames are never accepted. A malformed trailing
                // frame aborts the remaining queue rather than silently draining.
                stopInput(failed: !decoder.isAtBoundary)
                return
            }
            for byte in buffer.prefix(n) {
                switch decoder.feed(byte) {
                case .pending: break
                case .frame(let line):
                    if !submit(line) { stopInput(failed:true); return }
                case .oversized:
                    _ = reject(["event":"rejected","reason":"frame_too_large"])
                    stopInput(failed:true); return
                }
            }
        }
    }

    func next() -> QueuedSchedulerBatch? {
        condition.lock(); defer { condition.unlock() }
        while pending.isEmpty && !inputEnded && !halted { condition.wait() }
        guard !halted, !pending.isEmpty else { return nil }
        return pending.removeFirst()
    }

    func finish(failed: Bool) -> (ids: [String], inputFailed: Bool) {
        condition.lock(); defer { condition.unlock() }
        halted = true
        if failed { inputFailed = true }
        let ids = pending.map(\.id)
        pending.removeAll()
        condition.broadcast()
        return (ids, inputFailed)
    }
}

struct SchedulerPinnedBinding: Equatable {
    let pid: Int32
    let windowID: UInt32
    let session: String
    let birth: String
    init?(_ lock: LockInfo) {
        guard lock.pid > 0, lock.windowId > 0, !lock.unsafe,
              let session = lock.focusSession, let birth = lock.processStart else { return nil }
        pid = lock.pid; windowID = lock.windowId; self.session = session; self.birth = birth
    }
}

func runSchedulerStream(_ argv: [String]) throws -> Int32 {
    guard argv == ["schedule-serve"], namedAgentSession == nil,
          ProcessInfo.processInfo.environment["XYZLCU_SCHEDULED_SESSION"] == nil else {
        try fail("schedule-serve is a local standalone NDJSON supervisor.", code: 4)
    }
    signal(SIGPIPE, SIG_IGN)
    let queue = SchedulerStreamQueue()
    guard queue.emit(["event":"ready","queueLimit":SchedulerStreamPolicy.queueLimit,
                      "submissionLimit":SchedulerStreamPolicy.submissionLimit,
                      "durableQueue":false]) else { return 6 }
    DispatchQueue.global(qos:.utility).async { queue.readInput() }
    var exitCode: Int32 = 0
    while let batch = queue.next() {
        guard let now = SocketExchangeBudget.monotonicMilliseconds(),
              now >= batch.acceptedAt, now - batch.acceptedAt <= SchedulerStreamPolicy.queueTimeoutMs else {
            if !queue.emit(["event":"not_started","batch_id":batch.id,"reason":"queue_deadline"]) { exitCode = 6; break }
            continue
        }
        guard queue.emit(["event":"starting","batch_id":batch.id]) else { exitCode = 6; break }
        do {
            let (code, response) = try executeSchedulerPlan(batch.plan, pinned: batch.bindings)
            guard queue.emit(["event":"result","batch_id":batch.id,"exitCode":Int(code),"result":response]) else {
                exitCode = 6; break
            }
            if code != 0 { exitCode = code; break }
        } catch let error as XErr {
            _ = queue.emit(["event":"batch_error","batch_id":batch.id,"exitCode":Int(error.code),
                            "error":error.msg,"code":error.policyCode.map { $0 as Any } ?? Int(error.code),
                            "retrySafe":false])
            exitCode = error.code; break
        } catch {
            _ = queue.emit(["event":"batch_error","batch_id":batch.id,"error":"Scheduler execution failed.","retrySafe":false])
            exitCode = 6; break
        }
    }
    let tail = queue.finish(failed:exitCode != 0)
    for id in tail.ids {
        _ = queue.emit(["event":"not_started","batch_id":id,"reason":"stream_halted"])
    }
    if exitCode == 0 && tail.inputFailed { exitCode = 6 }
    _ = queue.emit(["event":"stopped","exitCode":Int(exitCode),"retrySafe":false])
    return exitCode
}
