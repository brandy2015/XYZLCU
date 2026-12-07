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
        for argv, key in [
            (["find", "--role", "AXButton", "--title", "Fixture counter"], "title"),
            (["value", "--role", "AXTextField"], "value"),
            (["wait", "--role", "AXButton", "--title", "Fixture counter", "--timeout", "0"], "title")
        ]:
            result, data = call(argv, 3000)
            assert result["code"] == 0 and key in data, (argv, result, data)
            assert data[key] == (initial["text"][0] if key == "value" else "Fixture counter"), data
            assert data["pid"] == fixture["pid"], data
        row("isolated find/value/selector wait return original focused target data")
        result, data = call(["wait", "--role", "AXButton", "--title", "Absent isolated selector", "--gone", "--timeout", "0"], 3000)
        assert result["code"] == 0 and data["gone"], (result, data)
        result, data = call(["find", "--role", "AXButton", "--all", "--limit", "1"], 3000)
        assert result["code"] == 0 and len(data["matches"]) == 1 and data["resultLimitMayTruncate"], data
        row("isolated wait absence and limited find preserve result semantics")
        cli_env = dict(env, XYZLCU_DAEMON="1", XYZLCU_READ_ISOLATION_MS="3000")
        for binary in (core, core.with_name("xyzlcu")):
            result = subprocess.run([str(binary), "find", "--role", "AXButton", "--title", "Fixture counter"],
                                    env=cli_env, capture_output=True, text=True, timeout=6)
            assert result.returncode == 0 and json.loads(result.stdout)["title"] == "Fixture counter", result
        request = {"jsonrpc": "2.0", "id": 1, "method": "tools/call",
                   "params": {"name": "find", "arguments": {"role": "AXButton", "title": "Fixture counter"}}}
        mcp = subprocess.run([str(core), "mcp"], env=cli_env, input=json.dumps(request)+"\n",
                             capture_output=True, text=True, timeout=6, check=True)
        reply = json.loads(mcp.stdout)["result"]
        assert not reply.get("isError") and "Fixture counter" in json.dumps(reply), reply
        row("C CLI, Swift CLI and MCP route isolated native search successfully")
        for args, ms in [
            (["wait-text", "foo"], 99), (["wait-text", "--no-lock", "foo"], 1000),
            (["value", "--ref", "1"], 1000), (["find", "--menu", "--role", "AXButton"], 1000),
            (["wait", "1000"], 1000), (["find", "--title", "a\x00b"], 1000)
        ]:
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
        for argv in [
            ["find", "--role", "AXGroup", "--title", "Absent isolated group", "--all"],
            ["value", "--role", "AXGroup", "--title", "Absent isolated group"],
            ["wait", "--role", "AXGroup", "--title", "Absent isolated group", "--gone", "--timeout", "10"]
        ]:
            armed = command("pause-first-read")
            expected = armed["cardReadCount"] + 1
            begin = time.monotonic()
            try:
                result, data = call(argv, 600)
                elapsed = time.monotonic() - begin
                assert state()["cardReadCount"] == expected, ("provider read not reached", argv, state(), expected)
                assert result["code"] == 75 and data["code"] == "READ_WORKER_DEADLINE_EXPIRED", (argv, result, data)
                assert not set(data).intersection({"matches","gone","value","found"}), data
                ping_start = time.monotonic()
                ping, version_out = call(["version"])
                ping_elapsed = time.monotonic() - ping_start
                assert ping["code"] == 0 and version in version_out and elapsed < 1.4 and ping_elapsed < .5
                row("stalled isolated "+argv[0]+" discards partial result and daemon recovers",
                    reason=f"readMs={elapsed*1000:.2f}, nextVersionMs={ping_elapsed*1000:.2f}")
            finally:
                (work / f"release-read-{expected}").touch()
            command("refresh")
        # Fail before AX access on a conflicting PID; the parent and child
        # both remain tied to the original window.
        result, data = call(["value", "--pid", str(os.getpid()), "--role", "AXTextField"], 3000)
        assert result["code"] != 0 and "value" not in data, (result, data)
        actual = command("refresh")
        assert actual["counter"] == initial["counter"] and actual["text"] == initial["text"] and not actual["everFrontmost"], actual
        row("isolated conflicting target refuses and fixture values remain unchanged")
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
