"""Owned stalled AX provider, isolated read child and daemon recovery."""
import json
import os
from pathlib import Path
import socket
import subprocess
import time


def check_isolated_wait_text(core, env, work, fixture, command, state, row, parsed, wait_for):
    _, binding = parsed([core, "focus", "start", "--window-id",
                         str(fixture["windowIDs"][0]), "--no-border"])
    assert binding["available"], binding
    socket_path = env["XYZLCU_SOCKET"]
    version = subprocess.check_output([str(core), "version"], env=env, text=True).strip().split()[-1]
    log = (work / "read-isolation-daemon.log").open("w")
    daemon = subprocess.Popen([str(core), "serve"], env=env, stdin=subprocess.DEVNULL,
                              stdout=log, stderr=log)
    def call(argv, isolation=None, wire_ms=5000):
        request = {"v": version, "proto": 1, "argv": argv, "env": {}}
        request["deadlineMonotonicMs"] = time.clock_gettime_ns(time.CLOCK_MONOTONIC)//1_000_000 + wire_ms
        if isolation is not None:
            request["env"]["XYZLCU_READ_ISOLATION_MS"] = str(isolation)
        with socket.socket(socket.AF_UNIX) as conn:
            conn.settimeout(6)
            conn.connect(socket_path)
            conn.sendall(json.dumps(request).encode())
            conn.shutdown(socket.SHUT_WR)
            pieces = []
            while piece := conn.recv(65536):
                pieces.append(piece)
        result = json.loads(b"".join(pieces))
        return result, json.loads(result["out"]) if result["out"].strip().startswith("{") else result["out"]
    try:
        wait_for(lambda: Path(socket_path).exists() or daemon.poll() is not None, "isolated daemon not ready")
        assert daemon.poll() is None
        initial = command("refresh")
        result, data = call(["wait-text", "Fixture counter", "--timeout", "0"], 3000)
        assert result["code"] == 0 and data["found"], (result, data)
        result, data = call(["wait-text", "Absent isolated reader fixture", "--gone", "--timeout", "0"], 3000)
        assert result["code"] == 0 and data["gone"] and not data["found"], (result, data)
        row("isolated read returns complete normal presence and absence")
        for args, ms in [(["wait-text", "foo"], 99), (["wait-text", "--no-lock", "foo"], 1000)]:
            result, data = call(args, ms)
            assert result["code"] == 4 and data["code"] == "READ_ISOLATION_ARGUMENT", (result, data)
        row("invalid isolation budget and scope bypass refuse without read")
        armed = command("pause-first-read")
        expected = armed["cardReadCount"] + 1
        begin = time.monotonic()
        try:
            result, data = call(["wait-text", "Absent isolated reader fixture", "--gone", "--timeout", "10"], 600)
            elapsed = time.monotonic() - begin
            assert state()["cardReadCount"] == expected, ("provider read was not reached", state(), expected)
            assert result["code"] == 75 and data["code"] == "READ_WORKER_DEADLINE_EXPIRED", (result, data)
            assert "found" not in data and data["globalEventsPosted"] == 0 and elapsed < 1.4, (elapsed, data)
            # The fixture is still waiting on its release file. Daemon must
            # respond without waiting for the provider's two-second pause.
            ping_start = time.monotonic()
            ping, version_out = call(["version"])
            ping_elapsed = time.monotonic() - ping_start
            assert ping["code"] == 0 and version in version_out and ping_elapsed < .5, (ping, ping_elapsed)
            row("stalled native AX read times out; daemon responds while provider remains blocked",
                reason=f"readMs={elapsed*1000:.2f}, nextVersionMs={ping_elapsed*1000:.2f}")
        finally:
            (work / f"release-read-{expected}").touch()
        current = command("refresh")
        assert current["counter"] == initial["counter"] and not current["everFrontmost"], current
        result, data = call(["wait-text", "Fixture counter", "--timeout", "0"], 3000)
        assert result["code"] == 0 and data["found"], (result, data)
        _, status = parsed([core, "focus", "status"])
        assert status["session"] == binding["session"] and status["windowId"] == binding["windowId"], status
        row("next isolated read succeeds with original binding and no target mutation")
    finally:
        try:
            call(["__stop"])
        except (OSError, ValueError):
            pass
        try:
            daemon.wait(timeout=5)
        except subprocess.TimeoutExpired:
            daemon.terminate()
            daemon.wait(timeout=5)
        log.close()
        parsed([core, "focus", "stop"], allow_failure=True)
