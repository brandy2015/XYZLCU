#!/usr/bin/env python3
"""Check focus commands through CLI and MCP, using an isolated lock and no GUI target."""
import json
import fcntl
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import uuid

core = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path(__file__).resolve().parents[1] / "build/xyzlcu-core"
missing_pid = 2147483647


def run_test(directory):
    env = {key: value for key, value in os.environ.items() if not key.startswith("XYZLCU_")}
    env.update(XYZLCU_DAEMON="0", XYZLCU_SOCKET=str(directory / "absent.sock"),
               XYZLCU_PREWARM="0", XYZLCU_STREAM="0", XYZLCU_PROBE="0")
    lock = directory / "lock.json"

    def cli(*args, success=True):
        result = subprocess.run([str(core), *args], env=env, text=True, capture_output=True, timeout=10)
        assert (result.returncode == 0) == success, (args, result.stdout, result.stderr)
        return json.loads(result.stdout)

    def focus_mcp(*calls):
        requests = [{"jsonrpc": "2.0", "id": i, "method": "tools/call",
                     "params": {"name": "focus", "arguments": arguments}} for i, arguments in enumerate(calls, 1)]
        reply = subprocess.run([str(core), "mcp"], env=env, text=True, timeout=10,
                               input="".join(json.dumps(r) + "\n" for r in requests), capture_output=True, check=True)
        results = [json.loads(line) for line in reply.stdout.splitlines()]
        assert [r["id"] for r in results] == list(range(1, len(calls) + 1)), results
        for r in results:
            assert not r["result"]["isError"], r
        return [json.loads(r["result"]["content"][0]["text"]) for r in results]

    def refused(code, *args):
        row = cli(*args, success=False)
        assert row["code"] == code, (args, row)
        assert row["globalEventsCreated"] == row["globalEventsPosted"] == 0, (args, row)

    legacy = {"pid": missing_pid, "windowId": 4294967295, "app": "XYZLCU test",
              "bundleId": "invalid.xyzlcu.test", "at": 1, "title": "", "unsafe": False}
    session = str(uuid.uuid4())
    target = dict(legacy, focusSession=session, processStart="0.0", borderRequested=False)

    # Malformed selectors are pure parse errors, even when there is no prior lock.
    cli("focus", "start", "--pid", "oops", success=False)
    cli("focus", "switch", "--window-id", "1", success=False)
    assert not lock.exists()

    # A focus command must not release or replace a pre-existing legacy lock.
    raw = json.dumps(legacy)
    lock.write_text(raw)
    assert cli("focus", "status")["active"] is False
    assert cli("focus", "stop")["stopped"] is False
    cli("focus", "start", "--pid", str(missing_pid), "--no-border", success=False)
    cli("focus", "switch", "--window-id", "1", success=False)
    assert lock.read_text() == raw

    # No live PID or window is used. Test escape flags only with passive
    # cursor metadata, so a regression cannot send mouse or keyboard input.
    raw = json.dumps(target)
    lock.write_text(raw)
    status = cli("focus", "status")
    assert status["active"] and not status["available"] and status["session"] == session, status
    assert not status["borderRunning"] and status["borderStatus"] == "disabled", status
    lock.write_text(json.dumps(dict(target, borderRequested=True, borderPID=missing_pid, borderStart="0.0")))
    status = cli("focus", "status")
    assert not status["borderRunning"] and status["borderStatus"] == "stopped", status
    lock.write_text(raw)
    for flag in ("--allow-global", "--allow-foreground", "--no-lock", "--unsafe"):
        refused("FOCUS_SCOPE_REFUSED", "cursor", flag)
    refused("FOCUS_SCOPE_REFUSED", "unlock")
    refused("FOCUS_SCOPE_REFUSED", "menu", "Edit>Select All")
    refused("FOCUS_SCOPE_REFUSED", "key", "--via", "menu", "cmd+a")
    refused("FOCUS_SCOPE_REFUSED", "lock", "--pid", str(missing_pid))
    refused("FOCUS_TARGET_UNAVAILABLE", "observe", "--pid", str(missing_pid))
    # A writer and a focus replacement use the same cross-process lock.
    # A passive focus query remains available while the writer holds it.
    with open(directory / "lock.json.mutation", "a+") as gate:
        fcntl.flock(gate, fcntl.LOCK_EX | fcntl.LOCK_NB)
        for args in [
            ("file-panel", "--location", "Desktop"),
            ("file-panel", "--cancel"),
            ("table-rows", "--table-id", "fixture", "--select-index", "0", "--expected-cell", "fixture"),
            ("table-rows", "--table-id", "fixture", "--scroll-fraction", "1"),
            ("web-choice", "--web-group", "Options", "--item", "Annual", "--before-title", "Monthly", "--after-title", "Annual"),
            ("range-control", "--range-id", "slider", "--expected-value", "25", "--set-value", "75"),
            ("file-panel", "--row-select-path", "/tmp/review.png"),
            ("file-panel", "--confirm-path", "/tmp/review.png"),
            ("select", "--popup", "Duration", "--item", "1 year"),
            ("set-text", "--role", "AXTextField", "new value"),
            ("focus", "stop"),
        ]:
            result = cli(*args, success=False)
            assert "updating the window lock" in result["error"], result
            assert result.get("globalEventsCreated", 0) == result.get("globalEventsPosted", 0) == 0
        assert cli("focus", "status")["session"] == session
        fcntl.flock(gate, fcntl.LOCK_UN)
    refused("FOCUS_SCOPE_REFUSED", "file-panel", "--no-lock")

    cli("focus", "stop", "unexpected", success=False)
    cli("focus", "start", "--window-id", "", success=False)
    for options in [[], ["--window-id", "0"], ["--pid", str(missing_pid)],
                    ["--window-id", "1", "--no-border"], ["--window-id", str(target["windowId"])]]:
        cli("focus", "switch", *options, success=False)
        assert lock.read_text() == raw
    assert lock.read_text() == raw

    status, stopped, after = focus_mcp({"action": "status"}, {"action": "stop"}, {"action": "status"})
    assert status["session"] == session and not status["available"]
    assert stopped["stopped"] and not after["active"] and not lock.exists()

    # Failed target resolution keeps an explicit failure state until focus stop.
    cli("focus", "start", "--pid", str(missing_pid), "--no-border", success=False)
    assert cli("focus", "status")["state"] == "focus-failed"
    cli("focus", "switch", "--window-id", "1", success=False)
    assert cli("focus", "status")["state"] == "focus-failed"
    assert cli("focus", "stop")["stopped"] and not lock.exists()


if __name__ == "__main__":
    with tempfile.TemporaryDirectory(prefix="xyzlcu-focus-policy-") as tmp:
        run_test(Path(tmp))
    print("Focus policy passed: CLI, MCP, stale target, scope flags, lock ownership, failure cleanup")
