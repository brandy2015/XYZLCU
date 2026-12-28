"""Private transport fixture only. The parent starts a disposable daemon."""
import json
import select
import socket
import time
from concurrent.futures import ThreadPoolExecutor
from contextlib import ExitStack


def check_daemon_peers(path, version, daemon, call, now_ms, recv_all, unpack):
    def connect(stack, *, small_buffer=False):
        conn = stack.enter_context(socket.socket(socket.AF_UNIX))
        conn.settimeout(8)
        if small_buffer:
            conn.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 4096)
        conn.connect(path)
        return conn

    def packet(argv, ms=4000):
        return json.dumps({"v": version, "proto": 2, "argv": argv, "deadlineMonotonicMs": now_ms() + ms}).encode()

    def send(conn, data):
        conn.sendall(data)
        conn.shutdown(socket.SHUT_WR)

    def expired(conn):
        code, out, err, _ = unpack(recv_all(conn))
        assert code == 75 and not out and b"REQUEST_DEADLINE_EXPIRED" in err, (code, len(out), len(err))

    with ExitStack() as stack:
        slow = connect(stack)
        data = packet(["sleep", "0"], 150)
        slow.sendall(data[:5])
        time.sleep(0.08)
        start = now_ms()
        assert call(["sleep", "0"], wire=start + 1800)[:2] == (0, b"ok\n")
        elapsed = now_ms() - start
        assert elapsed < 1800 and not select.select([slow], [], [], 0)[0], elapsed
        time.sleep(0.1)
        send(slow, data[5:])
        expired(slow)
    print("PASS partial peer yielded to a complete request, later expiry checked at dispatch", elapsed, "ms", flush=True)

    with ExitStack() as stack:
        partial = [connect(stack) for _ in range(4)]
        for conn in partial:
            conn.sendall(b"{")
        queued = connect(stack)
        send(queued, packet(["sleep", "0"], 100))
        assert not select.select([queued], [], [], 0.25)[0], "fifth peer escaped four-client limit"
        partial[0].shutdown(socket.SHUT_WR)
        assert json.loads(recv_all(partial[0]))["err"] == "bad request"
        expired(queued)
        assert call(["sleep", "0"], wire=now_ms() + 1800)[:2] == (0, b"ok\n")
        for conn in partial[1:]:
            conn.shutdown(socket.SHUT_WR)
            assert json.loads(recv_all(conn))["err"] == "bad request"
    print("PASS four slots, backlog deadline, malformed frames and independent recovery", flush=True)

    with ExitStack() as stack:
        connections = [connect(stack) for _ in range(2)]
        start = now_ms()
        for conn in connections:
            send(conn, packet(["sleep", "300"]))
        for conn in connections:
            assert unpack(recv_all(conn))[:2] == (0, b"ok\n")
        elapsed = now_ms() - start
        assert elapsed >= 575, elapsed
    print("PASS two complete 300 ms commands still execute serially", elapsed, "ms", flush=True)

    def exchange(index):
        if index % 2 == 0:
            return call(["sleep", "0"], wire=now_ms() + 4000)[:2] == (0, b"ok\n")
        code, out, err, _ = call(["sleep", "0"], wire=1)
        return code == 75 and not out and b"REQUEST_DEADLINE_EXPIRED" in err

    with ThreadPoolExecutor(max_workers=8) as pool:
        assert all(pool.map(exchange, range(64)))
    print("PASS 64 complete and already-expired requests on eight independent clients", flush=True)

    with ExitStack() as stack:
        idle = connect(stack)
        started = now_ms()
        idle.sendall(packet(["sleep", "0"], 7000))  # Complete JSON, deliberately no EOF.
        oversized = connect(stack)
        data = packet(["sleep", "0"])
        oversized.sendall(data.ljust(16 * 1024 * 1024 + 1, b" "))
        assert recv_all(oversized) == b""
        assert call(["sleep", "0"], wire=now_ms() + 1800)[:2] == (0, b"ok\n")
        assert recv_all(idle) == b"" and 4750 <= now_ms() - started < 7500
    print("PASS oversized and unterminated requests closed without a response", flush=True)

    # Use only built-in help text to fill a slow receiver's buffer. Comparing
    # with a single help response also verifies framing and all returned bytes.
    code, help_text, err, _ = call(["help"])
    assert code == 0 and help_text and not err
    repeats = 64
    batch = ["run", "--delay", "0", ";".join(["help"] * repeats)]
    with ExitStack() as stack:
        blocked = connect(stack, small_buffer=True)
        send(blocked, packet(batch))
        assert blocked.recv(4, socket.MSG_PEEK | socket.MSG_WAITALL) == b"XYZ2"
        start = now_ms()
        assert call(["sleep", "0"], wire=start + 1800)[:2] == (0, b"ok\n")
        elapsed = now_ms() - start
        assert elapsed < 1800, elapsed
        print("PASS one slow response did not block a short reply", elapsed, "ms", flush=True)
        second = connect(stack, small_buffer=True)
        send(second, packet(batch))
        assert second.recv(4, socket.MSG_PEEK | socket.MSG_WAITALL) == b"XYZ2"
        queued = connect(stack)
        send(queued, packet(["sleep", "0"], 100))
        assert not select.select([queued], [], [], 0.25)[0], "third reply escaped two-response limit"
        second.close()
        expired(queued)
        print("PASS two slow replies delayed admission, disconnect released a slot before expiry check", flush=True)
        stop = connect(stack)
        send(stop, packet(["__stop"], 5000))
        assert not select.select([stop], [], [], 0.15)[0], "stop skipped a pending reply"
        code, out, err, _ = unpack(recv_all(blocked))
        assert code == 0 and out == help_text * repeats and not err, (code, len(out), len(err))
        assert unpack(recv_all(stop))[:2] == (0, b"ok\n")
        assert daemon.wait(timeout=5) == 0
    print("PASS explicit stop drained the outstanding response on the disposable daemon", flush=True)
