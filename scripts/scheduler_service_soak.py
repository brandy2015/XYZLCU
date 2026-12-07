#!/usr/bin/env python3
"""Bounded status-only service connection soak; never submit AX tasks."""
import argparse
import concurrent.futures
import json
import os
from pathlib import Path
import socket
import subprocess
import time


def request(path, body):
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as conn:
        conn.settimeout(4)
        conn.connect(str(path))
        conn.sendall(body)
        conn.shutdown(socket.SHUT_WR)
        result = bytearray()
        while True:
            data = conn.recv(8192)
            if not data:
                break
            result.extend(data)
            if len(result) > 65536:
                raise ValueError("oversized reply")
    return json.loads(result)


def sample(pid):
    rss = int(subprocess.check_output(["/bin/ps", "-o", "rss=", "-p", str(pid)], text=True).strip())
    proc = subprocess.run(["/usr/sbin/lsof", "-a", "-p", str(pid), "-d", "0-9999", "-Ff"],
                          capture_output=True, text=True, timeout=5)
    if proc.returncode:
        raise ValueError("descriptor sample failed")
    return {"rssKiB": rss, "openFDs": sum(line.startswith("f") for line in proc.stdout.splitlines())}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("core", type=Path)
    parser.add_argument("--seconds", type=int, default=60, choices=range(10, 3601))
    args = parser.parse_args()
    path = Path.home() / ".xyzlcu" / "scheduler.sock"
    if os.path.lexists(path):
        raise ValueError("existing service; soak refused")
    env = {k: v for k, v in os.environ.items() if not k.startswith("XYZLCU_")}
    env.update(XYZLCU_DAEMON="0", XYZLCU_AUTO_RESTART="0")
    proc = subprocess.Popen([str(args.core.resolve()), "schedule-service"], env=env,
                            stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
    try:
        deadline = time.monotonic() + 5
        while True:
            if proc.poll() is not None:
                raise ValueError("disposable service exited before readiness")
            try:
                status = request(path, b'{"op":"status"}')
                assert status["servicePID"] == proc.pid and status["active"] is None and not status["queued"]
                break
            except (FileNotFoundError, ConnectionRefusedError, json.JSONDecodeError):
                if time.monotonic() >= deadline:
                    raise
                time.sleep(.05)
        # Warm up Foundation/JSON allocations before sampling.
        for _ in range(20):
            assert request(path, b'{"op":"status"}')["ok"]
        initial = sample(proc.pid)
        started = time.monotonic()
        end = started + args.seconds

        def worker():
            count = 0
            latencies = []
            while time.monotonic() < end:
                start = time.monotonic()
                status = request(path, b'{"op":"status"}')
                assert status["ok"] and status["servicePID"] == proc.pid
                assert status["active"] is None and not status["queued"]
                latencies.append((time.monotonic()-start)*1000)
                count += 1
                time.sleep(.05)
            return count, latencies

        samples = [initial]
        with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
            futures = [pool.submit(worker) for _ in range(4)]
            while time.monotonic() < end:
                time.sleep(min(10, max(0, end-time.monotonic())))
                samples.append(sample(proc.pid))
                if any(f.done() and f.exception() for f in futures):
                    raise ValueError("status worker failed")
            results = [f.result() for f in futures]
        final = sample(proc.pid)
        latencies = sorted(v for _, ls in results for v in ls)
        elapsed = time.monotonic() - started
        assert latencies
        assert final["openFDs"] <= initial["openFDs"] + 2, (initial, final)
        assert request(path, b'{"op":"stop"}')["ok"]
        assert proc.wait(timeout=6) == 0 and not path.exists()
        print(json.dumps({"ok": True, "durationSeconds": round(elapsed,2),
                          "connections": sum(count for count,_ in results),
                          "concurrentClients": 4, "p95Ms": round(latencies[int(.95*(len(latencies)-1))],2),
                          "maxMs": round(latencies[-1],2), "initial": initial, "final": final,
                          "peakRSSKiB": max(s["rssKiB"] for s in samples+[final]),
                          "peakOpenFDs": max(s["openFDs"] for s in samples+[final]),
                          "axTasksSubmitted": 0}, sort_keys=True))
    finally:
        if proc.poll() is None:
            # Only our owned, status-only fixture. Never stop another service.
            try:
                if request(path, b'{"op":"status"}').get("servicePID") == proc.pid:
                    request(path, b'{"op":"stop"}')
            except (OSError, ValueError):
                proc.terminate()
            proc.wait(timeout=8)
        proc.stderr.close()


if __name__ == "__main__":
    main()
