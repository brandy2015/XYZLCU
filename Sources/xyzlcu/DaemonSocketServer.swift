import Darwin
import Foundation

/// One EOF-delimited request per local connection. Only socket I/O overlaps.
/// The four permits cover *all* accepted clients, including queued commands
/// and replies. Excess connections stay in the bounded listener backlog.
struct DaemonSocketServer: Sendable {
    private let clients = DispatchSemaphore(value: 4)
    private let replySlots = DispatchSemaphore(value: 2)
    private let pendingWrites = DispatchGroup()
    private let io = DispatchQueue(label: "xyzlcu.daemon.io", attributes: .concurrent, autoreleaseFrequency: .workItem)
    private let commands = DispatchQueue(label: "xyzlcu.daemon.commands", autoreleaseFrequency: .workItem)

    func run(listener: Int32, path: String, owner: uid_t) -> Never {
        while true {
            clients.wait()
            let peer = accept(listener, nil, nil)
            guard peer >= 0 else {
                let error = errno
                clients.signal()
                if error != EINTR && error != ECONNABORTED { usleep(50_000) }
                continue
            }
            let budget = SocketExchangeBudget(milliseconds: 5_000)
            var uid: uid_t = 0, gid: gid_t = 0
            var one: Int32 = 1
            guard fcntl(peer, F_SETFD, FD_CLOEXEC) == 0,
                  getpeereid(peer, &uid, &gid) == 0, uid == owner,
                  setsockopt(peer, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size)) == 0,
                  SocketExchangeBudget.nonblocking(peer) else {
                finish(peer)
                continue
            }
            io.async {
                guard let body = budget.read(peer, maximum: SocketExchangeBudget.requestBytes), !body.isEmpty else {
                    finish(peer)
                    return
                }
                // Queue only complete frames. A thread waiting for EOF must
                // never occupy the serial command queue or the main thread.
                commands.async { execute(body, peer: peer, path: path) }
            }
        }
    }

    private func execute(_ body: Data, peer: Int32, path: String) {
        // Reserve space *before* producing a reply. Keep the expiry check
        // inside handle, after admission. Even nested main-runloop activity
        // must not execute a second command while the first is in progress.
        replySlots.wait()
        let (reply, stop) = DispatchQueue.main.sync { autoreleasepool { handle(body) } }
        if stop {
            // No subsequent command can start. Give already produced replies
            // their existing, bounded write budgets before acknowledging stop.
            pendingWrites.wait()
            send(reply, to: peer)
            unlink(path)
            exit(0)
        }
        io.async(group: pendingWrites) { send(reply, to: peer) }
    }

    private func send(_ reply: Data, to peer: Int32) {
        defer {
            finish(peer)
            replySlots.signal()
        }
        guard reply.count <= SocketExchangeBudget.replyBytes else { return }
        _ = SocketExchangeBudget(milliseconds: 10_000).write(peer, reply)
    }

    private func finish(_ peer: Int32) {
        close(peer)
        clients.signal()
    }
}
