#!/usr/bin/env python3
"""Exercise the actual CLI/MCP queues in a disposable home. No synthetic system input."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import fcntl
import json
import os
from pathlib import Path
import runpy
import subprocess
import tempfile
import time


def require(condition, detail):
    if not condition:
        raise RuntimeError(str(detail))


def scope_writers(core, state, envs, changes):
    """Race short-lived processes, never talk to the user's normal socket."""
    def apply(item):
        index, args = item
        result = subprocess.run([core, "session-scope", *args], env=envs[index % len(envs)],
                                cwd=state.parent, stdin=subprocess.DEVNULL, capture_output=True, timeout=5)
        return result.returncode

    with ThreadPoolExecutor(max_workers=len(changes)) as workers:
        return list(workers.map(apply, enumerate(changes)))


def run_scope_stress(core, state, env):
    # Five allow additions and a clipboard restriction must all survive,
    # regardless of the order in which the six processes acquire the lock.
    scope = state / "session-scope.json"
    envs = [env]
    for name in ("secondary", "third"):
        location = state.parent / name
        location.mkdir(mode=0o700)
        envs.append(dict(env, XYZLCU_SOCKET=str(location / "sock")))
    initial = "com.example.fixed"
    additions = [f"com.example.test{i}" for i in range(5)]
    changes = [["allow", app] for app in additions] + [["clipboard", "off"]]
    lost = errors = 0
    for iteration in range(12):
        scope.write_text(json.dumps({"apps": [initial], "clipboardRead": True, "clipboardWrite": True}))
        offset = iteration % len(changes)
        codes = scope_writers(core, state, envs, changes[offset:] + changes[:offset])
        if any(codes):
            errors += 1
            continue
        saved = json.loads(scope.read_bytes())
        if not (set(saved.get("allowedBundleIds", [])) == set(additions + [initial])
                and saved.get("clipboardRead") is False and saved.get("clipboardWrite") is False
                and saved.get("unrestricted") is False and scope.stat().st_mode & 0o777 == 0o600):
            lost += 1
    print(f"RESULT 12 rounds, 6 writers, 3 sockets, complete={12 - lost - errors} lost={lost} errors={errors}")
    require(lost == 0 and errors == 0, "Concurrent scope updates did not all persist")


def run_checks(core, sender, env, state, comparison=False):
    failures = []
    total = 0

    def check(label, condition, detail):
        nonlocal total
        total += 1
        print("PASS" if condition else "FAIL", label, detail, flush=True)
        if not condition:
            failures.append(label)

    def control(command):
        # Like the menu bar, publish directly while the command daemon is busy.
        output = subprocess.check_output([core, "agent-control", command],
                                         env=dict(env, XYZLCU_DAEMON="0"), timeout=5)
        return json.loads(output)

    def request(kind, steps, signal=None, **overrides):
        line = None
        if kind.startswith("mcp-"):
            argv = [core, "mcp"]
            tool = "batch" if kind == "mcp-batch" else "run_plan"
            params = {"name": tool, "arguments": {"steps": steps, "continue_on_error": True}}
            line = json.dumps({"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": params}) + "\n"
        elif kind == "plan":
            argv = [sender, "plan", "--json", json.dumps({"stop_on_error": False, "steps": steps})]
        else:
            argv = [sender, kind, "--continue-on-error"]
            if kind == "batch":
                argv.append("-c")
            argv.append("; ".join(steps))
        with subprocess.Popen(argv, env=dict(env, **overrides), stdin=subprocess.PIPE,
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True) as child:
            if line:
                child.stdin.write(line)
                child.stdin.flush()
            if signal:
                time.sleep(0.25)
                require(child.poll() is None, "Wait ended before the test signal")
                if signal in ("double-escape", "mouse-override"):
                    temporary = state / "stop.tmp"
                    temporary.write_text(json.dumps({"schema": "xyzlcu-user-takeover-v1", "reason": signal}))
                    temporary.replace(state / "user-takeover.json")
                else:
                    control(signal)
            started = time.monotonic()
            try:
                output, error = child.communicate(timeout=8)
            except subprocess.TimeoutExpired:
                child.terminate()
                child.communicate(timeout=4)
                raise
            elapsed = round((time.monotonic() - started) * 1000)
            if line:
                require(child.returncode == 0, (child.returncode, error))
                reply = json.loads(output)["result"]
                content = "\n".join(item["text"] for item in reply["content"])
                return reply.get("isError") is True, content, elapsed
            return child.returncode, output + "\n" + error, elapsed

    def receipt(text):
        start = text.find("{")
        require(start >= 0, text)
        value, _ = json.JSONDecoder().raw_decode(text[start:])
        require(value["schema"] == "xyzlcu-local-plan-v1", value)
        return value

    def error_matches(kind, status, code):
        return status is True if kind.startswith("mcp-") else status == code

    # Warm up in the private home before comparing time-to-return.
    require(control("status")["mode"] == "open", "Expected isolated control state")
    for kind in ("run", "batch", "plan", "mcp-batch", "mcp-plan"):
        signal = "mouse-override" if kind == "batch" else "double-escape"
        policy = "USER_MOUSE_OVERRIDE" if signal == "mouse-override" else "USER_DOUBLE_ESCAPE"
        status, text, elapsed = request(kind, ["sleep 1800", "lock --status", "sleep 0"], signal)
        if kind.endswith("plan"):
            record = receipt(text)
            stopped = record["count"] == 1 and not record["ok"] and record["steps"][0].get("code") == policy
        elif kind == "mcp-batch":
            stopped = "batch: 1 steps" in text and "[2]" not in text
        else:
            stopped = "ok" not in text.splitlines()
        check(kind + " interruption", stopped and error_matches(kind, status, 6) and policy in text and elapsed < 900,
              f"status={status} elapsed={elapsed}ms stoppedAtFirst={stopped}")
        require(not (state / "user-takeover.json").exists(), "One-shot signal not observed")

        status, text, _ = request(kind, ["sleep invalid", "sleep 0"])
        continued = "ok" in text.splitlines()
        if kind.endswith("plan"):
            record = receipt(text)
            continued = record["count"] == 2 and not record["ok"] and record["steps"][1]["ok"]
        if kind == "mcp-batch":
            continued = "batch: 2 steps" in text
        check(kind + " ordinary error", continued and error_matches(kind, status, 4),
              f"status={status} continued={continued}")

    for kind in ("run", "batch", "mcp-batch"):
        status, text, _ = request(kind, ["agent-control emergency-stop", "agent-control resume",
                                         "agent-control status"])
        mode = control("status")["mode"]
        check(kind + " queued resume", error_matches(kind, status, 6) and mode == "stopped"
              and "AGENT_EMERGENCY_STOP" in text, f"status={status} mode={mode}")
        require(control("resume")["mode"] == "open", "Standalone resume failed")

    for signal, expected in (("takeover", "AGENT_TAKEOVER"), ("deny", "AGENT_DENIED"),
                             ("emergency-stop", "AGENT_EMERGENCY_STOP")):
        status, text, elapsed = request("plan", ["wait 1800", "sleep 0"], signal)
        check("menu " + signal, status == 6 and expected in text and elapsed < 900 and receipt(text)["count"] == 1,
              f"status={status} elapsed={elapsed}ms")
        require(control("resume")["mode"] == "open", "Standalone resume failed")

    status, text, _ = request("plan", ["sleep 1800", "sleep 0"], XYZLCU_COMMAND_TIMEOUT_MS="150")
    check("plan deadline", status == 75 and "COMMAND_DEADLINE_EXPIRED" in text and receipt(text)["count"] == 1,
          f"status={status}")
    if comparison:
        status, text, _ = request("plan", ["sleep 0"])
        check("next request", status == 0 and receipt(text)["ok"], f"status={status}")
        require(not failures, failures)
        print(f"RESULT {total} comparison checks")
        return
    status, text, elapsed = request("plan", [
        {"op": "wait_for_window", "app": "pid:2147483647", "poll_ms": 5000, "timeout_ms": 6000},
        "sleep 0",
    ], "double-escape")
    check("interrupt 5s polling interval", status == 6 and elapsed < 900 and
          "USER_DOUBLE_ESCAPE" in text and receipt(text)["count"] == 1, f"status={status} elapsed={elapsed}ms")

    for label, invalid in [("overflow", {"timeout_ms": 1e100}), ("noninteger", {"poll_ms": 41.5}),
                           ("invalid regex", {"regex": "(", "gone": True})]:
        status, text, _ = request("plan", ["sleep 0", dict(op="wait_for_text", text="sample", **invalid)])
        check("reject " + label + " before first step", status == 4 and "PLAN_INVALID_WAIT" in text
              and "ok" not in text.splitlines(), f"status={status}")

    direct = dict(env, XYZLCU_DAEMON="0")
    control_file = state / "agent-control.json"
    for requested, protected in [("emergency-stop", "stopped"), ("takeover", "takeover")]:
        require(control(requested)["mode"] == protected, "Could not set restrictive state")
        for command in ["confirm-on", "allow", "deny", "allow"]:
            control(command)
        snapshot = control("status")
        check("preserve " + protected, snapshot["mode"] == protected and snapshot["allowOnce"] is False,
              "mode=" + snapshot["mode"])
        require(control("resume")["mode"] == "open", "Explicit recovery failed")

    require(control("emergency-stop")["mode"] == "stopped", "Stop before lock test failed")
    for command in [["agent-control", "resume"], ["loop-reset"]]:
        with (state / "agent-control.lock").open("a+b") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            child = subprocess.Popen([core, *command], env=dict(direct, XYZLCU_COMMAND_TIMEOUT_MS="100"),
                                     stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
            time.sleep(0.32)
        with child:
            output, error = child.communicate(timeout=3)
            check("expired " + command[-1] + " never resumes", child.returncode == 75 and
                  "COMMAND_DEADLINE_EXPIRED" in output + error and control("status")["mode"] == "stopped",
                  f"status={child.returncode}")
    require(control("resume")["mode"] == "open", "Explicit recovery after deadline failed")
    before = control_file.read_bytes()
    with (state / "agent-control.lock").open("a+b") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        started = time.monotonic()
        result = subprocess.run([core, "agent-control", "deny"], env=direct, text=True,
                                capture_output=True, timeout=3)
        elapsed = round(1000 * (time.monotonic() - started))
        check("busy control writer", result.returncode == 6 and "AGENT_CONTROL_LOCK_UNAVAILABLE" in result.stdout
              and control_file.read_bytes() == before and elapsed < 1700, f"elapsed={elapsed}ms")
        marker = state / "user-takeover.json"
        marker.write_text('{"schema":"xyzlcu-user-takeover-v1","reason":"emergency-stop"}')
        result = subprocess.run([core, "loop-reset"], env=direct, text=True, capture_output=True, timeout=3)
        check("busy reset preserves latch", result.returncode == 6 and "AGENT_CONTROL_LOCK_UNAVAILABLE" in result.stdout
              and marker.exists() and control_file.read_bytes() == before, f"status={result.returncode}")

    for attempt in range(2):
        status, text, _ = request("run", ["sleep 0", "agent-control resume"])
        check(f"persistent stop {attempt + 1}", status == 6 and "AGENT_EMERGENCY_STOP" in text
              and marker.exists(), f"status={status}")
    result = subprocess.run([core, "agent-control", "resume"], env=direct, text=True, capture_output=True, timeout=3)
    snapshot = control("status")
    check("latched stop requires reset", result.returncode == 6 and "AGENT_RESET_REQUIRED" in result.stdout
          and snapshot["mode"] == "stopped" and snapshot.get("resetRequired") is True
          and marker.exists(), f"status={result.returncode}")
    subprocess.run([core, "loop-reset"], env=direct, check=True, capture_output=True, timeout=4)
    require(not marker.exists() and control("status")["mode"] == "open", "Explicit reset failed")

    control_file.write_bytes(b"{")
    status, text, _ = request("batch", ["sleep 0", "agent-control resume"])
    check("corrupt control does not reopen", status == 6 and "AGENT_CONTROL_UNREADABLE" in text
          and control_file.read_bytes() == b"{", f"status={status}")
    for action in ["allow", "confirm-on"]:
        result = subprocess.run([core, "agent-control", action], env=direct, text=True, capture_output=True, timeout=3)
        check("corrupt record rejects " + action, result.returncode == 6 and control_file.read_bytes() == b"{"
              and "AGENT_CONTROL_UNREADABLE" in result.stdout, f"status={result.returncode}")
    require(control("resume")["mode"] == "open", "Explicit repair failed")
    for label, extra in [("numeric grant", '"mode":"confirm","allowOnce":1'),
                         ("duplicate mode", '"mode":"stopped","mode":"open"')]:
        control_file.write_text('{"schema":"xyzlcu-agent-control-v1",' + extra + "}")
        status, text, _ = request("run", ["sleep 0"])
        check(label, status == 6 and "AGENT_CONTROL_UNREADABLE" in text, f"status={status}")
        require(control("resume")["mode"] == "open", "Explicit repair failed")
    original = state / "test-only"
    original.write_bytes(b'{"reason":"double-escape"}')
    for kind in ["empty", "malformed", "oversized", "symlink", "fifo"]:
        if kind == "symlink":
            marker.symlink_to(original)
        elif kind == "fifo":
            os.mkfifo(marker, 0o600)
        else:
            marker.write_bytes({"empty": b"", "malformed": b"{", "oversized": b"x" * 8193}[kind])
        status, text, _ = request("run", ["sleep 0", "agent-control resume"])
        check(kind + " marker refuses", status == 6 and "USER_TAKEOVER_UNREADABLE" in text
              and marker.exists() and "ok" not in text.splitlines(), f"status={status}")
        subprocess.run([core, "loop-reset"], env=direct, check=True, capture_output=True, timeout=4)
        require(not marker.exists() and original.read_bytes() == b'{"reason":"double-escape"}',
                "Reset damaged an unrelated target")

    require(control("confirm-on")["mode"] == "confirm", "Could not establish confirmation mode")
    for kind in ("run", "batch", "mcp-batch"):
        # A nonexistent PID provides a second guard. Even the failed command
        # must not be echoed with its payload, in CLI stderr or an MCP reply.
        token = "TEST_PRIVATE_PAYLOAD_123"
        status, text, _ = request(kind, ["type --pid 2147483647 " + token, "sleep 0"])
        check(kind + " private refusal", error_matches(kind, status, 6) and token not in text and
              "AGENT_CONFIRMATION_REQUIRED" in text, f"status={status}")
    require(control("allow")["allowOnce"], "No test grant")
    status, text, _ = request("plan", ["sleep 100", "sleep 10"])
    check("one grant covers wait checkpoints only", status == 0 and receipt(text)["ok"] and
          control("status")["allowOnce"] is False, f"status={status}")
    status, text, _ = request("plan", ["sleep 0"])
    check("new plan requires a new grant", status == 6 and "AGENT_CONFIRMATION_REQUIRED" in text,
          f"status={status}")
    require(control("resume")["mode"] == "open", "Resume after confirmation failed")
    status, text, _ = request("plan", ["sleep 0"])
    check("next request", status == 0 and receipt(text)["ok"], f"status={status}")

    # The account-wide menu remains authoritative when a client selects an
    # independent socket directory. Never consult the real user's home.
    secondary = state.parent / "secondary"
    secondary.mkdir(mode=0o700)
    local = dict(XYZLCU_DAEMON="0", XYZLCU_SOCKET=str(secondary / "sock"))
    local_state = secondary / "agent-control.json"
    subprocess.run([core, "agent-control", "resume"], env=dict(env, **local),
                   check=True, capture_output=True, timeout=4)
    for signal, reason in [("emergency-stop", "AGENT_EMERGENCY_STOP"),
                           ("deny", "AGENT_DENIED"), ("takeover", "AGENT_TAKEOVER")]:
        status, text, elapsed = request("run", ["sleep 1800", "agent-control resume", "sleep 0"],
                                        signal, **local)
        check("independent socket " + signal, status == 6 and reason in text and elapsed < 900
              and json.loads(local_state.read_text())["mode"] == "open" and control("status")["mode"] != "open",
              f"status={status} elapsed={elapsed}ms")
        require(control("resume")["mode"] == "open", "Account-wide recovery failed")
    control_file.write_bytes(b"[]")
    status, text, _ = request("run", ["sleep 0"], **local)
    check("corrupt global state also blocks independent socket",
          status == 6 and "AGENT_CONTROL_UNREADABLE" in text, f"status={status}")
    require(control("resume")["mode"] == "open", "Account-wide repair failed")

    # Only use this test's own account settings. The menu and a custom
    # socket must agree even when a preference cannot be parsed.
    def setting(*command):
        return subprocess.run([sender, *command], env=env, stdin=subprocess.DEVNULL, text=True,
                              capture_output=True, timeout=4)

    guide = state / "guide-mode.json"
    scope = state / "session-scope.json"
    require(not guide.exists() and not scope.exists(), "Unexpected test settings")
    check("missing preferences keep defaults",
          json.loads(setting("guide-mode", "status").stdout)["enabled"] is False
          and json.loads(setting("session-scope", "status").stdout)["unrestricted"] is True,
          "fresh home")
    for config, command, policy in ((guide, "guide-mode", "GUIDE_MODE_UNREADABLE"),
                                    (scope, "session-scope", "SESSION_SCOPE_UNREADABLE")):
        os.mkfifo(config, 0o600)
        result = setting(command, "status")
        check(command + " refuses pipe", result.returncode == 6 and policy in result.stdout + result.stderr
              and config.is_fifo(), f"status={result.returncode}")
        config.unlink()
        config.write_bytes(b'{"malformed":42}')
        result = setting(command, "status")
        check(command + " refuses invalid state", result.returncode == 6 and policy in result.stdout + result.stderr,
              f"status={result.returncode}")
    status, text, _ = request("plan", ["sleep 0"])
    check("invalid guide prevents plan dispatch", status == 6 and "GUIDE_MODE_UNREADABLE" in text,
          f"status={status}")
    check("stop still reachable despite invalid preferences", control("emergency-stop")["mode"] == "stopped",
          "stopped")
    require(control("resume")["mode"] == "open", "Stop was not recoverable")
    for action in (["clipboard", "on"], ["allow", "com.example.one"]):
        result = setting("session-scope", *action)
        check("invalid scope blocks " + action[0], result.returncode == 6
              and "SESSION_SCOPE_UNREADABLE" in result.stdout + result.stderr
              and scope.read_bytes() == b'{"malformed":42}', f"status={result.returncode}")
    require(setting("guide-mode", "on").returncode == 0, "Explicit guide repair failed")
    old_guide = guide.read_bytes()
    result = setting("guide-mode", "off", "unexpected")
    check("extra arguments cannot disable guide", result.returncode != 0 and guide.read_bytes() == old_guide,
          f"status={result.returncode}")
    status, text, _ = request("plan", ["sleep 0"])
    check("guide repair keeps mutations off", status == 6 and "GUIDE_REFUSES_MUTATION" in text,
          f"status={status}")
    scope.write_bytes(b'{"apps":["com.example.legacy"],"clipboardRead":false,"clipboardWrite":false}')
    for config, command in ((guide, ["guide-mode", "off"]), (scope, ["session-scope", "clipboard", "on"])):
        before = config.read_bytes()
        with (state / "agent-control.lock").open("a+b") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            result = subprocess.run([core, *command], env=dict(direct, **local, XYZLCU_COMMAND_TIMEOUT_MS="100"),
                                    capture_output=True, text=True, timeout=3)
            check(command[0] + " expired write preserved restrictions", result.returncode == 75
                  and "COMMAND_DEADLINE_EXPIRED" in result.stdout + result.stderr
                  and config.read_bytes() == before, f"status={result.returncode}")
    require(setting("guide-mode", "off").returncode == 0, "Guide exit failed")
    # Geometry and file checks also prevent any input on old builds. These
    # requests must now fail earlier, even with explicit global permission.
    original_scope = scope.read_bytes()
    for state_bytes, policy in ((b'{"bad":true}', "SESSION_SCOPE_UNREADABLE"),
                                (original_scope, "SESSION_SCOPE_APP_DENIED")):
        scope.write_bytes(state_bytes)
        for args in (["move", "99999999", "99999999"], ["click", "99999999", "99999999"],
                     ["drag", "99999999", "99999999", "99999999", "99999998"],
                     ["replay", str(state / "nonexistent-recording")]):
            result = setting(*args, "--allow-global")
            reply = json.loads(result.stdout)
            check(args[0] + " respects " + policy,
                  result.returncode == 6 and reply.get("code") == policy
                  and reply.get("globalEventsPosted") == 0 and reply.get("globalEventsCreated") == 0
                  and scope.read_bytes() == state_bytes, f"status={result.returncode}")
    # Deliberately nonexistent app. Neither branch needs a real target or
    # clipboard data, even if a regression accidentally bypasses preflight.
    missing = "com.xyztech.xyzlcu.test.missing-paste-destination"
    for read, write in ((False, True), (True, False)):
        restricted = json.dumps(dict(apps=[], clipboardRead=read, clipboardWrite=write)).encode()
        scope.write_bytes(restricted)
        for args in (["type", "--app", missing, "test"], ["insert", missing, "test"], ["set-text", missing, "test"]):
            result = setting(*args, "--via", "paste")
            check(args[0] + " needs clipboard " + ("read" if not read else "write"),
                  result.returncode == 6 and "SESSION_SCOPE_CLIPBOARD_DENIED" in result.stdout + result.stderr
                  and scope.read_bytes() == restricted, f"status={result.returncode}")
    scope.write_bytes(original_scope)
    # Read-modify-write must be serialized against the same account lock
    # even when one process has chosen a different socket directory.
    ids = ["com.example.one", "com.example.two", "com.example.three", "com.example.four"]
    codes = scope_writers(core, state, [direct, dict(direct, **local)], [["allow", app] for app in ids])
    require(not any(codes), "Concurrent allow failed")
    saved = json.loads(setting("session-scope", "status").stdout)
    check("concurrent changes retained legacy scope and clipboard limits",
          set(saved["allowedBundleIds"]) == set(ids + ["com.example.legacy"])
          and saved["clipboardRead"] is False and saved["clipboardWrite"] is False
          and saved["unrestricted"] is False and scope.stat().st_mode & 0o777 == 0o600,
          "four writers, two sockets")
    old = scope.read_bytes()
    result = setting("session-scope", "clear", "unexpected")
    check("extra arguments cannot clear scope", result.returncode != 0 and scope.read_bytes() == old,
          f"status={result.returncode}")
    history = state / "action-loop.json"
    history.mkdir(mode=0o700)
    retained = history / "must-survive"
    retained.write_text("keep")
    result = setting("session-scope", "clear")
    check("failed reset preserves the directory and old restrictions", result.returncode == 6
          and "SESSION_HISTORY_RESET_FAILED" in result.stdout + result.stderr
          and retained.read_text() == "keep" and scope.read_bytes() == old, f"status={result.returncode}")
    retained.unlink()
    history.rmdir()
    scope.write_bytes(b'{')
    require(setting("session-scope", "clear").returncode == 0, "Explicit scope repair failed")
    check("explicit scope reset restored defaults",
          json.loads(setting("session-scope", "status").stdout)["unrestricted"] is True,
          "test home only")
    require(not failures, failures)
    print(f"RESULT {total} queue and task stop checks")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--core", type=Path, required=True)
    parser.add_argument("--daemon", action="store_true", help="use the paired C client and an isolated daemon")
    parser.add_argument("--comparison", action="store_true", help="only the original 18 baseline checks")
    parser.add_argument("--scope-writers", action="store_true", help="race six isolated settings writers for 12 rounds")
    args = parser.parse_args()
    if args.scope_writers and (args.daemon or args.comparison):
        parser.error("--scope-writers runs alone")
    core = args.core.absolute()
    require(core.is_file() and os.access(core, os.X_OK), "Missing executable core")
    isolated_sender = runpy.run_path(str(Path(__file__).with_name("test-pointer-gestures.py")))["isolated_sender"]
    with tempfile.TemporaryDirectory(prefix="lcu-stop-", dir="/private/tmp") as directory:
        state = Path(directory) / ".xyzlcu"
        state.mkdir(mode=0o700)
        env = {key: value for key, value in os.environ.items() if not key.startswith("XYZLCU_")}
        env.update(HOME=directory, CFFIXED_USER_HOME=directory, XYZLCU_SOCKET=str(state / "sock"),
                   XYZLCU_DAEMON="0", XYZLCU_AUTOSTART="0", XYZLCU_PREWARM="0")
        if args.scope_writers:
            run_scope_stress(core, state, env)
            return
        with isolated_sender(core, env, args.daemon) as (sender, _):
            run_checks(core, sender, env, state, args.comparison)


if __name__ == "__main__":
    main()
