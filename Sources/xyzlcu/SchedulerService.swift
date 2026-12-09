import Foundation
import Darwin
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// A local same-account service. One bounded request per connection. A
/// disconnected client cannot cause automatic retry. Optional metadata-only checkpoint.
private final class SchedulerServiceQueue {
    struct Entry {
        let plan: SchedulerPlan
        let id: String
        let pinned: [SchedulerPinnedBinding]
        let accepted: Int64
    }
    private let lock = NSCondition()
    private var queue: [Entry] = []
    private var ids = Set<String>()
    private var active: String?
    private var stopped = false
    private var preserveWaitingOnStop = false
    private var paused = false
    private var states: [String: String] = [:]
    private var discarded: [String] = []
    private var last: [String: Any]?
    private var failure = false
    private let checkpoint: SchedulerCheckpointStore?
    private let accessibilityAtStart: Bool
    private let serviceID = UUID().uuidString

    init(accessibilityAtStart: Bool, checkpoint: SchedulerCheckpointStore?) {
        self.accessibilityAtStart = accessibilityAtStart
        self.checkpoint = checkpoint
        if let checkpoint {
            for row in checkpoint.record.rows {
                ids.insert(row.id); states[row.id] = row.state
            }
            paused = !checkpoint.record.rows.isEmpty
        }
    }

    // All calls under the condition lock. A failed publication prevents
    // any further dequeue; do not guess whether a previous intent ran.
    private func persist(_ edit: (inout SchedulerQueueCheckpoint) -> Bool) -> Bool {
        guard let checkpoint else { return true }
        var next = checkpoint.record
        do {
            guard edit(&next) else { try fail("Invalid checkpoint edit.", code:6) }
            try checkpoint.commit(next)
            return true
        }
        catch {
            stopped = true; failure = true
            lock.broadcast()
            return false
        }
    }

    private var awaiting: [String] {
        checkpoint?.record.rows.filter { $0.state == "awaiting_payload" }.map(\.id) ?? []
    }

    private func snapshot() -> [String: Any] {
        let current = axTrusted()
        return ["ok":true, "version":version, "accepting":!stopped && !paused && accessibilityAtStart && current,
         "accessibilityAtStart":accessibilityAtStart, "accessibilityNow":current,
         "servicePID":Int(getpid()), "serviceID":serviceID,
         "paused":paused, "stopping":stopped, "preservingWaiting":preserveWaitingOnStop,
         "batches":states.keys.sorted().map { ["batch_id":$0,"state":states[$0] ?? "unknown"] },
         "active":active.map { $0 as Any } ?? NSNull(), "queued":queue.map(\.id),
         "discarded":discarded, "last":last.map { $0 as Any } ?? NSNull(),
         "durableQueue":false, "checkpointedQueue":checkpoint != nil, "awaitingPayload":awaiting, "retrySafe":false]
    }

    /// Called only under the condition lock. IDs remain reserved for this
    /// service lifetime, including cancellation and discard.
    @discardableResult
    private func discardWaiting() -> Bool {
        let ids = queue.map(\.id) + awaiting
        guard ids.isEmpty || persist({ next in
            for id in ids {
                guard next.transition(id, to: "not_started_discarded") else { return false }
            }
            return true
        }) else { return false }
        for id in ids { states[id] = "not_started_discarded"; discarded.append(id) }
        queue.removeAll()
        return true
    }

    func request(_ data: Data, reply: ([String: Any]) -> Bool) {
        guard let object = (try? JSONSerialization.jsonObject(with:data)) as? [String: Any],
              let op = object["op"] as? String else {
            _ = reply(["ok":false,"code":"INVALID_REQUEST"]); return
        }
        if ["status","stop","pause","resume","suspend"].contains(op), Set(object.keys) == ["op"] {
            lock.lock(); defer { lock.unlock() }
            if op == "suspend" {
                guard !stopped, checkpoint != nil else {
                    _ = reply(["ok":false,"code":stopped ? "SERVICE_STOPPING" : "CHECKPOINT_REQUIRED"]); return
                }
                // Already committed queued metadata remains intact. Stop
                // dequeue under the same lock and let active work finish.
                preserveWaitingOnStop = true
                stopped = true
                lock.broadcast()
            } else if op == "stop" {
                guard !stopped else {
                    _ = reply(["ok":false,"code":"SERVICE_STOPPING"]); return
                }
                stopped = true
                let discarded = discardWaiting()
                lock.broadcast()
                guard discarded else {
                    _ = reply(["ok":false,"code":"CHECKPOINT_FAILED","retrySafe":false,"stopping":true]); return
                }
            } else if op == "pause" || op == "resume" {
                guard !stopped else { _ = reply(["ok":false,"code":"SERVICE_STOPPING"]); return }
                guard op != "resume" || (accessibilityAtStart && axTrusted()) else {
                    paused = true
                    _ = reply(["ok":false,"code":"ACCESSIBILITY_NOT_GRANTED","paused":true,"retrySafe":false]); return
                }
                guard op != "resume" || awaiting.isEmpty else {
                    _ = reply(["ok":false,"code":"PAYLOADS_REQUIRED","awaitingPayload":awaiting]); return
                }
                paused = op == "pause"
                lock.broadcast()
            }
            _ = reply(snapshot()); return
        }
        if op == "cancel-queued", Set(object.keys) == ["op","batch_id"],
           let id = object["batch_id"] as? String, AgentSessionPolicy.validName(id) {
            lock.lock(); defer { lock.unlock() }
            guard !stopped else { _ = reply(["ok":false,"code":"SERVICE_STOPPING"]); return }
            if states[id] == "not_started_cancelled" {
                _ = reply(["ok":true,"batch_id":id,"state":"not_started_cancelled","retrySafe":false])
                return
            }
            guard queue.contains(where: { $0.id == id }) || awaiting.contains(id) else {
                _ = reply(["ok":false,"code":"NOT_QUEUED","batch_id":id,
                           "state":states[id] ?? "unknown","retrySafe":false]); return
            }
            guard persist({ $0.transition(id,to:"not_started_cancelled") }) else {
                _ = reply(["ok":false,"code":"CHECKPOINT_FAILED"]); return
            }
            queue.removeAll { $0.id == id }
            states[id] = "not_started_cancelled"
            _ = reply(["ok":true,"batch_id":id,"state":"not_started_cancelled","retrySafe":false])
            return
        }
        guard ["submit","reattach"].contains(op), Set(object.keys) == ["op","plan"],
              let raw = object["plan"], JSONSerialization.isValidJSONObject(raw),
              let planData = try? JSONSerialization.data(withJSONObject:raw),
              let plan = SchedulerPlan.parse(planData), let id = plan.batchID else {
            _ = reply(["ok":false,"code":"INVALID_PLAN"]); return
        }
        guard accessibilityAtStart && axTrusted() else {
            _ = reply(["ok":false,"code":"ACCESSIBILITY_NOT_GRANTED","batch_id":id]); return
        }
        var pins: [SchedulerPinnedBinding] = []
        do {
            for task in plan.tasks {
                guard let binding = try schedulerBinding(task.session),
                      let pin = SchedulerPinnedBinding(binding) else {
                    _ = reply(["ok":false,"code":"BINDING_UNAVAILABLE"]); return
                }
                pins.append(pin)
            }
        } catch { _ = reply(["ok":false,"code":"BINDING_UNAVAILABLE"]); return }
        guard plan.graph(pids:pins.map(\.pid)) != nil,
              let now = SocketExchangeBudget.monotonicMilliseconds() else {
            _ = reply(["ok":false,"code":"INVALID_GRAPH_OR_CLOCK"]); return
        }
        lock.lock(); defer { lock.unlock() }
        guard accessibilityAtStart && axTrusted() else {
            paused = true
            _ = reply(["ok":false,"code":"ACCESSIBILITY_NOT_GRANTED","batch_id":id]); return
        }
        if op == "reattach" {
            guard !stopped, paused, let checkpoint,
                  let row = checkpoint.record.rows.first(where: { $0.id == id && $0.state == "awaiting_payload" }),
                  let digest = try? SchedulerCheckpointStore.digest(plan,pins:pins), digest == row.digest else {
                _ = reply(["ok":false,"code":"RECOVERY_PLAN_MISMATCH","batch_id":id]); return
            }
            guard persist({ $0.transition(id,to:"queued") }) else {
                _ = reply(["ok":false,"code":"CHECKPOINT_FAILED"]); return
            }
            states[id] = "queued"
            queue.append(.init(plan:plan,id:id,pinned:pins,accepted:now))
            let order = checkpoint.record.rows.map(\.id)
            queue.sort { (order.firstIndex(of:$0.id) ?? Int.max) < (order.firstIndex(of:$1.id) ?? Int.max) }
            _ = reply(["ok":true,"reattached":true,"batch_id":id,"retrySafe":false])
            return
        }
        guard !stopped, !paused, !ids.contains(id), ids.count < SchedulerStreamPolicy.submissionLimit,
              queue.count < SchedulerStreamPolicy.queueLimit else {
            let code = stopped ? "SERVICE_STOPPING" : paused ? "SERVICE_PAUSED" : ids.contains(id) ? "DUPLICATE_ID" :
                ids.count >= SchedulerStreamPolicy.submissionLimit ? "SUBMISSION_LIMIT" : "QUEUE_FULL"
            _ = reply(["ok":false,"code":code,"batch_id":id]); return
        }
        if checkpoint != nil {
            guard let digest = try? SchedulerCheckpointStore.digest(plan,pins:pins),
                  persist({ $0.add(id:id,digest:digest) }) else {
                _ = reply(["ok":false,"code":"CHECKPOINT_FAILED"]); return
            }
        }
        // Checkpoint publication precedes acknowledgement. A lost response
        // never authorizes resubmission; a checkpointed entry stays admitted.
        let acknowledged = reply(["ok":true,"accepted":true,"batch_id":id,"durable":false,
                     "checkpointed":checkpoint != nil,"retrySafe":false,"queued":queue.count+1])
        guard acknowledged || checkpoint != nil else { return }
        ids.insert(id)
        if !acknowledged {
            paused = true
            guard persist({ $0.transition(id,to:"awaiting_payload") }) else { return }
            states[id] = "awaiting_payload"
            return
        }
        states[id] = "queued"
        queue.append(.init(plan:plan,id:id,pinned:pins,accepted:now))
        lock.signal()
    }

    func next() -> Entry? {
        lock.lock(); defer { lock.unlock() }
        while !stopped {
            if !queue.isEmpty && !paused {
                if accessibilityAtStart && axTrusted() { break }
                // Never dequeue while authorization is missing. Manual resume
                // is required; existing pinned identities still apply.
                paused = true
            }
            lock.wait()
        }
        guard !stopped, !queue.isEmpty else { return nil }
        let item = queue[0]
        guard persist({ $0.transition(item.id,to:"dequeued") }) else { return nil }
        queue.removeFirst()
        active = item.id
        states[item.id] = "dequeued"
        return item
    }

    func complete(_ id: String, code: Int32, reason: String) {
        lock.lock(); defer { lock.unlock() }
        guard persist({ $0.transition(id,to:reason) }) else { return }
        active = nil
        states[id] = reason
        last = ["batch_id":id,"exitCode":Int(code),"state":reason,"retrySafe":false]
        if code != 0 {
            failure = true; stopped = true
            // Keep checkpointed successors for explicit recovery after failure.
            // The default volatile service preserves its original discard policy.
            if checkpoint == nil { discardWaiting() }
        }
        lock.broadcast()
    }

    /// Normal lifecycle signals preserve committed waiting metadata.
    /// An explicit stop request that has already linearized is not changed.
    func stopForSignal() {
        lock.lock(); defer { lock.unlock() }
        guard !stopped else { return }
        preserveWaitingOnStop = checkpoint != nil
        stopped = true
        if !preserveWaitingOnStop { discardWaiting() }
        lock.broadcast()
    }

    func stop(failed: Bool) {
        lock.lock(); defer { lock.unlock() }
        stopped = true; failure = failure || failed
        if !failure && !preserveWaitingOnStop { discardWaiting() }
        lock.broadcast()
    }

    var isStopped: Bool { lock.lock(); defer { lock.unlock() }; return stopped }
    var exitCode: Int32 { lock.lock(); defer { lock.unlock() }; return failure ? 6 : 0 }
}

private func serviceSocketPath() -> String { NSHomeDirectory() + "/.xyzlcu/scheduler.sock" }

func runSchedulerService(_ argv: [String]) throws -> Int32 {
    let checkpointName: String?
    if argv == ["schedule-service"] { checkpointName = nil }
    else if argv.count == 3, argv[0] == "schedule-service", argv[1] == "--checkpoint",
            AgentSessionPolicy.validName(argv[2]) { checkpointName = argv[2] }
    else { try fail("Expected schedule-service [--checkpoint NAME].",code:4) }
    guard namedAgentSession == nil,
          ProcessInfo.processInfo.environment["XYZLCU_SCHEDULED_SESSION"] == nil else {
        try fail("schedule-service requires a local unnamed supervisor.", code:4)
    }
    let root = NSHomeDirectory() + "/.xyzlcu"
    if mkdir(root, 0o700) != 0, errno != EEXIST { try fail("Cannot create service directory.",code:6) }
    var info = stat()
    guard lstat(root,&info)==0, (info.st_mode & S_IFMT)==S_IFDIR,
          info.st_uid==getuid(), info.st_mode & 0o077==0 else { try fail("Invalid private service directory.",code:6) }
    let path = serviceSocketPath()
    let lease = open(path+".lock",O_CREAT|O_RDWR|O_NOFOLLOW|O_CLOEXEC,0o600)
    guard lease>=0 else { try fail("Cannot open service lease.",code:6) }
    defer { close(lease) }
    guard fstat(lease,&info)==0, (info.st_mode & S_IFMT)==S_IFREG, info.st_uid==getuid(),
          info.st_nlink==1, info.st_mode & 0o077==0, flock(lease,LOCK_EX|LOCK_NB)==0 else {
        try fail("Scheduler service is already active or lease unavailable.",code:6)
    }
    let checkpoint: SchedulerCheckpointStore?
    if let checkpointName {
        // No recovery while an orphan worker still holds the batch lease.
        let batchLease = try acquireSchedulerLease()
        defer { close(batchLease) }
        checkpoint = try SchedulerCheckpointStore(root:root,name:checkpointName)
    } else { checkpoint = nil }
    // Only remove an owned stale socket while holding the exclusive service lease.
    if lstat(path,&info)==0 {
        guard (info.st_mode & S_IFMT)==S_IFSOCK, info.st_uid==getuid(),
              unlink(path)==0 else { try fail("Refusing to replace non-service socket path.",code:6) }
    } else if errno != ENOENT { try fail("Cannot inspect service socket.",code:6) }
    guard var address = makeAddr(path) else { try fail("Service socket path too long.",code:6) }
    let fd = socket(AF_UNIX,SOCK_STREAM,0)
    guard fd>=0 else { try fail("Cannot create service socket.",code:6) }
    defer { close(fd) }
    guard fcntl(fd,F_SETFD,FD_CLOEXEC)==0, SocketExchangeBudget.nonblocking(fd) else { try fail("Cannot configure service socket.",code:6) }
    let old = umask(0o077)
    let bound = withUnsafePointer(to:&address) {
        $0.withMemoryRebound(to:sockaddr.self,capacity:1) { bind(fd,$0,socklen_t(MemoryLayout<sockaddr_un>.size)) }
    }
    umask(old)
    guard bound==0 else { try fail("Cannot bind scheduler service.",code:6) }
    defer { _ = unlink(path) }
    guard chmod(path,0o600)==0, listen(fd,8)==0 else { try fail("Cannot listen on private scheduler service.",code:6) }
    signal(SIGPIPE,SIG_IGN)
    let queue = SchedulerServiceQueue(accessibilityAtStart: axTrusted(), checkpoint:checkpoint)
    let group = DispatchGroup()
    group.enter()
    DispatchQueue.global(qos:.utility).async {
        defer { group.leave() }
        // A single bounded reader avoids unbounded concurrent client handlers.
        // The scheduler main thread stays free for AX work.
        while !queue.isStopped {
            let client = accept(fd,nil,nil)
            if client<0 {
                if errno==EAGAIN || errno==EWOULDBLOCK || errno==EINTR { usleep(10_000); continue }
                queue.stop(failed:true); return
            }
            autoreleasepool {
                defer { close(client) }
                var uid:uid_t=0, gid:gid_t=0, one:Int32=1
                guard getpeereid(client,&uid,&gid)==0, uid==getuid(),
                      fcntl(client,F_SETFD,FD_CLOEXEC)==0, SocketExchangeBudget.nonblocking(client) else { return }
                setsockopt(client,SOL_SOCKET,SO_NOSIGPIPE,&one,socklen_t(MemoryLayout<Int32>.size))
                guard let body = SocketExchangeBudget(milliseconds:1_000).read(client,maximum:SchedulerPlan.inputLimit+1024),
                      !body.isEmpty else { return }
                queue.request(body) { response in
                    guard let data = try? JSONSerialization.data(withJSONObject:response,options:[.sortedKeys]),
                          data.count<=65_536 else { return false }
                    return SocketExchangeBudget(milliseconds:1_000).write(client,data)
                }
            }
        }
    }
    // Signals stop admission, never kill active workers or release their leases.
    var sources:[DispatchSourceSignal]=[]
    for sig in [SIGINT,SIGTERM,SIGHUP] {
        signal(sig,SIG_IGN)
        let source=DispatchSource.makeSignalSource(signal:sig,queue:.global(qos:.utility))
        source.setEventHandler { queue.stopForSignal() }
        source.activate(); sources.append(source)
    }
    defer { for source in sources { source.cancel() } }
    while let item=queue.next() {
        guard let now=SocketExchangeBudget.monotonicMilliseconds(), now>=item.accepted,
              now-item.accepted<=SchedulerStreamPolicy.queueTimeoutMs else {
            queue.complete(item.id,code:75,reason:"queue_deadline"); break
        }
        guard axTrusted() else {
            queue.complete(item.id,code:4,reason:"batch_error")
            break
        }
        autoreleasepool {
            // Keep bounded diagnostics only; never log argv, AX values,
            // window titles, raw stdout/stderr or arbitrary provider errors.
            func report(_ tasks: [[String: Any]], code: Int32) {
                let metadata = tasks.map { task -> [String: Any] in
                    var row: [String: Any] = [
                        "id": task["id"] as? String ?? "unknown",
                        "state": task["state"] as? String ?? "unknown"
                    ]
                    if let exit = task["exitCode"] as? Int { row["exitCode"] = exit }
                    if let raw = (task["result"] as? [String: Any])?["code"] {
                        if let value = raw as? String, !value.isEmpty, value.utf8.count <= 64,
                           value.utf8.allSatisfy({ (65...90).contains($0) || (48...57).contains($0) || $0 == 95 }) {
                            row["policyCode"] = value
                        } else if let number = raw as? Int { row["policyCode"] = number }
                    }
                    return row
                }
                let object: [String: Any] = ["batch_id":item.id,"exitCode":Int(code),
                                             "tasks":metadata,"retrySafe":false]
                if let bytes = try? JSONSerialization.data(withJSONObject:object,options:[.sortedKeys]),
                   let line = String(data:bytes,encoding:.utf8), bytes.count <= 8192 {
                    fputs("scheduler-service failure: " + line + "\n", stderr)
                }
            }
            do {
                let (code,response) = try executeSchedulerPlan(item.plan,pinned:item.pinned)
                if code != 0 { report(response["results"] as? [[String:Any]] ?? [],code:code) }
                queue.complete(item.id,code:code,reason:code==0 ? "completed" : "failed_or_uncertain")
            } catch let error as XErr {
                report([],code:error.code)
                queue.complete(item.id,code:error.code,reason:"batch_error")
            } catch {
                report([],code:6)
                queue.complete(item.id,code:6,reason:"batch_error")
            }
        }
    }
    queue.stop(failed:false)
    group.wait()
    return queue.exitCode
}
