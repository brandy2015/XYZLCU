import Foundation
import Darwin
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// A local same-account service. One bounded request per connection. A
/// disconnected client cannot cause automatic retry. No payload persistence.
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
    private var paused = false
    private var states: [String: String] = [:]
    private var discarded: [String] = []
    private var last: [String: Any]?
    private var failure = false
    private let accessibilityAtStart: Bool
    private let serviceID = UUID().uuidString

    init(accessibilityAtStart: Bool) {
        self.accessibilityAtStart = accessibilityAtStart
    }

    private func snapshot() -> [String: Any] {
        ["ok":true, "version":version, "accepting":!stopped && !paused && accessibilityAtStart,
         "accessibilityAtStart":accessibilityAtStart, "servicePID":Int(getpid()), "serviceID":serviceID,
         "paused":paused, "stopping":stopped,
         "batches":states.keys.sorted().map { ["batch_id":$0,"state":states[$0] ?? "unknown"] },
         "active":active.map { $0 as Any } ?? NSNull(), "queued":queue.map(\.id),
         "discarded":discarded, "last":last.map { $0 as Any } ?? NSNull(),
         "durableQueue":false, "retrySafe":false]
    }

    /// Called only under the condition lock. IDs remain reserved for this
    /// service lifetime, including cancellation and discard.
    private func discardWaiting() {
        for item in queue {
            states[item.id] = "not_started_discarded"
            discarded.append(item.id)
        }
        queue.removeAll()
    }

    func request(_ data: Data, reply: ([String: Any]) -> Bool) {
        guard let object = (try? JSONSerialization.jsonObject(with:data)) as? [String: Any],
              let op = object["op"] as? String else {
            _ = reply(["ok":false,"code":"INVALID_REQUEST"]); return
        }
        if ["status","stop","pause","resume"].contains(op), Set(object.keys) == ["op"] {
            lock.lock(); defer { lock.unlock() }
            if op == "stop" {
                stopped = true
                discardWaiting()
                lock.broadcast()
            } else if op == "pause" || op == "resume" {
                guard !stopped else { _ = reply(["ok":false,"code":"SERVICE_STOPPING"]); return }
                paused = op == "pause"
                lock.broadcast()
            }
            _ = reply(snapshot()); return
        }
        if op == "cancel-queued", Set(object.keys) == ["op","batch_id"],
           let id = object["batch_id"] as? String, AgentSessionPolicy.validName(id) {
            lock.lock(); defer { lock.unlock() }
            if states[id] == "not_started_cancelled" {
                _ = reply(["ok":true,"batch_id":id,"state":"not_started_cancelled","retrySafe":false])
                return
            }
            guard let index = queue.firstIndex(where: { $0.id == id }) else {
                _ = reply(["ok":false,"code":"NOT_QUEUED","batch_id":id,
                           "state":states[id] ?? "unknown","retrySafe":false]); return
            }
            queue.remove(at:index)
            states[id] = "not_started_cancelled"
            _ = reply(["ok":true,"batch_id":id,"state":"not_started_cancelled","retrySafe":false])
            return
        }
        guard op == "submit", Set(object.keys) == ["op","plan"],
              let raw = object["plan"], JSONSerialization.isValidJSONObject(raw),
              let planData = try? JSONSerialization.data(withJSONObject:raw),
              let plan = SchedulerPlan.parse(planData), let id = plan.batchID else {
            _ = reply(["ok":false,"code":"INVALID_PLAN"]); return
        }
        guard accessibilityAtStart else {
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
        guard !stopped, !paused, !ids.contains(id), ids.count < SchedulerStreamPolicy.submissionLimit,
              queue.count < SchedulerStreamPolicy.queueLimit else {
            let code = stopped ? "SERVICE_STOPPING" : paused ? "SERVICE_PAUSED" : ids.contains(id) ? "DUPLICATE_ID" :
                ids.count >= SchedulerStreamPolicy.submissionLimit ? "SUBMISSION_LIMIT" : "QUEUE_FULL"
            _ = reply(["ok":false,"code":code,"batch_id":id]); return
        }
        // A failed acknowledgment does not enqueue. A successful write is
        // not proof the client received it; the client must not auto-retry.
        guard reply(["ok":true,"accepted":true,"batch_id":id,"durable":false,
                     "retrySafe":false,"queued":queue.count+1]) else { return }
        ids.insert(id)
        states[id] = "queued"
        queue.append(.init(plan:plan,id:id,pinned:pins,accepted:now))
        lock.signal()
    }

    func next() -> Entry? {
        lock.lock(); defer { lock.unlock() }
        while (queue.isEmpty || paused) && !stopped { lock.wait() }
        guard !stopped, !queue.isEmpty else { return nil }
        let item = queue.removeFirst()
        active = item.id
        states[item.id] = "dequeued"
        return item
    }

    func complete(_ id: String, code: Int32, reason: String) {
        lock.lock(); defer { lock.unlock() }
        active = nil
        states[id] = reason
        last = ["batch_id":id,"exitCode":Int(code),"state":reason,"retrySafe":false]
        if code != 0 {
            failure = true; stopped = true
            discardWaiting()
        }
        lock.broadcast()
    }

    func stop(failed: Bool) {
        lock.lock(); defer { lock.unlock() }
        stopped = true; failure = failure || failed
        discardWaiting()
        lock.broadcast()
    }

    var isStopped: Bool { lock.lock(); defer { lock.unlock() }; return stopped }
    var exitCode: Int32 { lock.lock(); defer { lock.unlock() }; return failure ? 6 : 0 }
}

private func serviceSocketPath() -> String { NSHomeDirectory() + "/.xyzlcu/scheduler.sock" }

func runSchedulerService(_ argv: [String]) throws -> Int32 {
    guard argv == ["schedule-service"], namedAgentSession == nil,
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
    let queue = SchedulerServiceQueue(accessibilityAtStart: axTrusted())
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
            defer { close(client) }
            var uid:uid_t=0, gid:gid_t=0, one:Int32=1
            guard getpeereid(client,&uid,&gid)==0, uid==getuid(),
                  fcntl(client,F_SETFD,FD_CLOEXEC)==0, SocketExchangeBudget.nonblocking(client) else { continue }
            setsockopt(client,SOL_SOCKET,SO_NOSIGPIPE,&one,socklen_t(MemoryLayout<Int32>.size))
            guard let body = SocketExchangeBudget(milliseconds:1_000).read(client,maximum:SchedulerPlan.inputLimit+1024),
                  !body.isEmpty else { continue }
            queue.request(body) { response in
                guard let data = try? JSONSerialization.data(withJSONObject:response,options:[.sortedKeys]),
                      data.count<=65_536 else { return false }
                return SocketExchangeBudget(milliseconds:1_000).write(client,data)
            }
        }
    }
    // Signals stop admission, never kill active workers or release their leases.
    var sources:[DispatchSourceSignal]=[]
    for sig in [SIGINT,SIGTERM,SIGHUP] {
        signal(sig,SIG_IGN)
        let source=DispatchSource.makeSignalSource(signal:sig,queue:.global(qos:.utility))
        source.setEventHandler { queue.stop(failed:false) }
        source.activate(); sources.append(source)
    }
    defer { for source in sources { source.cancel() } }
    while let item=queue.next() {
        guard let now=SocketExchangeBudget.monotonicMilliseconds(), now>=item.accepted,
              now-item.accepted<=SchedulerStreamPolicy.queueTimeoutMs else {
            queue.complete(item.id,code:75,reason:"queue_deadline"); break
        }
        do {
            let (code,_) = try executeSchedulerPlan(item.plan,pinned:item.pinned)
            queue.complete(item.id,code:code,reason:code==0 ? "completed" : "failed_or_uncertain")
        } catch let error as XErr {
            queue.complete(item.id,code:error.code,reason:"batch_error")
        } catch {
            queue.complete(item.id,code:6,reason:"batch_error")
        }
    }
    queue.stop(failed:false)
    group.wait()
    return queue.exitCode
}
