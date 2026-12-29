#!/usr/bin/env python3
"""Exercise exported MCP configs without changing user settings or requesting TCC."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time

root = Path(__file__).resolve().parent.parent
core = root / "build" / "xyzlcu-core"
client = root / "build" / "xyzlcu"

# Keep the private fixture socket within sockaddr_un.sun_path even when a
# build runner supplies a deeply nested TMPDIR. Still test paths with spaces.
with tempfile.TemporaryDirectory(prefix="xyzlcu mcp config ", dir="/tmp") as tmp:
    work = Path(tmp)
    env = dict(os.environ, XYZLCU_SOCKET=str(work / "daemon.sock"),
               XYZLCU_PREWARM="0", XYZLCU_STREAM="0", XYZLCU_AUTO_RESTART="0")
    env.pop("XYZLCU_CORE", None)
    env.pop("XYZLCU_DAEMON", None)
    spaced_core = work / "core with spaces"
    shutil.copy2(core, spaced_core)

    def check(binary, expected, overrides=None):
        actual_env = dict(env, **(overrides or {}))
        run = subprocess.run([str(binary), "mcp-config"], env=actual_env,
                             capture_output=True, text=True, timeout=15, check=True)
        config = json.loads(run.stdout)
        assert config == {"mcpServers": {"xyzlcu": {"command": str(expected.resolve()), "args": ["mcp"]}}}, config
        exported = config["mcpServers"]["xyzlcu"]
        handshake = {"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2025-06-18", "capabilities": {}, "clientInfo": {"name": "test", "version": "1"}}}
        started = subprocess.run([exported["command"], *exported["args"]], env=dict(actual_env, XYZLCU_DAEMON="0"),
                                 input=json.dumps(handshake) + "\n", capture_output=True, text=True, timeout=15, check=True)
        assert json.loads(started.stdout)["result"]["serverInfo"]["name"] == "xyzlcu"

    check(core, core)
    check(client, core, {"XYZLCU_DAEMON": "1"})
    check(client, spaced_core, {"XYZLCU_CORE": str(spaced_core), "XYZLCU_DAEMON": "1"})
    invalid = subprocess.run([str(core), "mcp-config", "extra"], env=env, capture_output=True, text=True, timeout=15)
    assert invalid.returncode != 0

    daemon = subprocess.Popen([str(core), "serve"], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True)
    daemon_tested = False
    try:
        for _ in range(100):
            if Path(env["XYZLCU_SOCKET"]).exists():
                daemon_tested = True
                break
            if daemon.poll() is not None:
                error = daemon.stderr.read()
                if "bind" in error and "Operation not permitted" in error:
                    print("SKIP: isolated daemon socket creation denied by the environment")
                    break
                raise AssertionError(f"isolated daemon exited before readiness: {error}")
            time.sleep(0.05)
        else:
            raise AssertionError("isolated daemon did not start")
        if daemon_tested:
            check(core, core)
            check(client, core)
            check(client, spaced_core, {"XYZLCU_CORE": str(spaced_core)})
    finally:
        daemon.terminate()
        try:
            daemon.wait(timeout=5)
        except subprocess.TimeoutExpired:
            daemon.kill()
            daemon.wait(timeout=5)

print("mcp-config: direct, relay, override, spaces and MCP handshake passed")
if daemon_tested:
    print("mcp-config: isolated daemon routing passed")
