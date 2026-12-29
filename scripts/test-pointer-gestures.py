#!/usr/bin/env python3
"""Test isolated PID gestures. Only explicit drag/handoff modes move the pointer on owned panels."""
import argparse
from contextlib import contextmanager
import fcntl
import json
import os
from pathlib import Path
import platform
import plistlib
import select
import subprocess
import tempfile
import time


def require(condition, reason):
    if not condition:
        raise RuntimeError(reason)


def build_fixture(root, held, *, window_move=False, foreground=False):
    app = root / "Pointer.app"
    executable = app / "Contents/MacOS/Pointer"
    executable.parent.mkdir(parents=True)
    (app / "Contents/Info.plist").write_bytes(plistlib.dumps({
        "CFBundleIdentifier": "com.xyztech.xyzlcu.local." + ("scope-front" if foreground else "pointer-fixture"),
        "CFBundleExecutable": "Pointer", "CFBundlePackageType": "APPL",
        "CFBundleName": "XYZLCU Pointer Fixture", "LSUIElement": not foreground,
        "NSPrincipalClass": "NSApplication",
    }))
    source = Path(__file__).resolve().parent / "fixtures" / ("PointerHoldFixture.swift" if held else "PointerFixture.swift")
    if window_move:
        source = source.with_name("WindowMoveFixture.swift")
    if foreground:
        source = source.with_name("ScopeFrontFixture.swift")
    subprocess.run(["swiftc", "-parse-as-library", "-swift-version", "6", "-warnings-as-errors",
                    "-target", platform.machine() + "-apple-macos13", source, "-o", executable],
                   check=True, timeout=120)
    subprocess.run(["codesign", "--force", "--sign", "-", app], check=True, timeout=30)
    return executable


@contextmanager
def isolated_sender(core, env, use_daemon):
    if not use_daemon:
        yield core, None
        return
    client = core.with_name("xyzlcu")
    require(client.is_file() and os.access(client, os.X_OK), "Missing matching CLI")
    socket = Path(env["XYZLCU_SOCKET"])
    require(not socket.exists(), "Test socket already in use")
    daemon = subprocess.Popen([core, "serve"], env=env)
    try:
        deadline = time.monotonic() + 6
        while not socket.exists() and daemon.poll() is None and time.monotonic() < deadline:
            time.sleep(0.03)
        require(socket.is_socket() and daemon.poll() is None, "Isolated daemon did not start")
        status = json.loads(subprocess.check_output([core, "serve", "--status"], env=env, timeout=6))
        require(status.get("pid") == daemon.pid and status.get("socket") == str(socket),
                "Wrong daemon identity")
        env["XYZLCU_DAEMON"] = "1"
        yield client, daemon.pid
    finally:
        if daemon.poll() is None:
            daemon.terminate()
        daemon.wait(timeout=5)


def run_plan_checks(core, pid, env):
    def check_plan(label, steps, code=0, policy=None):
        result = subprocess.run([core, "plan", "--continue-on-error", "--json", json.dumps(steps)],
                                env=env, text=True, capture_output=True, timeout=7)
        require(result.returncode == code, f"{label}: {result.returncode} {result.stderr[:160]}")
        data = json.loads(result.stdout)
        require(data["schema"] == "xyzlcu-local-plan-v1" and data["ok"] == (code == 0)
                and data.get("globalEventsPosted", 0) == 0, label + " receipt")
        if policy:
            require(data["count"] == 1 and data["steps"][0]["code"] == policy, label + " unproven observation")
        else:
            require(data["count"] == len(steps), label + " missing observation")
        print("PASS", label)

    target = {"app": "pid:" + pid}
    check_plan("AX predicates in owned window", [
        dict(target, op="assert_text", text="LCU Sample Alpha"),
        dict(target, op="assert_element", role="AXButton", title="LCU Sample Beta", enabled=True),
        dict(target, op="assert_element", role="AXButton", title="LCU Missing", gone=True),
        dict(target, op="assert_text", text="LCU Missing", gone=True),
        dict(target, op="wait_for_window", timeout_ms=200, poll_ms=30),
    ])
    check_plan("ambiguous selector cannot prove gone",
               [dict(target, op="assert_element", role="AXButton", gone=True), "sleep 0"], 5,
               "BACKGROUND_SELECTOR_AMBIGUOUS")


def wait_for_receiver(fixture, events):
    deadline = time.monotonic() + 8
    while not events.stat().st_size and fixture.poll() is None and time.monotonic() < deadline:
        time.sleep(0.03)
    rows = events.read_text().splitlines()
    require(rows and rows[0].startswith("ready "), "Fixture unavailable. Use a Mac with existing accessibility access.")
    _, pid, window = rows[0].split()
    require(int(pid) == fixture.pid and int(window) > 0, "Unexpected test window")
    return pid, window


def run_handoff(root, sender, sender_pid, executable, receiver, env):
    """Start a private drag first. Simulate taking the mouse on our other panel."""
    events = root / "handoff-events"
    with events.open("xb") as stream:
        fixture = subprocess.Popen([receiver], env=env, stdout=stream)
        try:
            pid, window = wait_for_receiver(fixture, events)
            with subprocess.Popen([executable, "--handoff"], env=env, stdin=subprocess.PIPE,
                                  stdout=subprocess.PIPE) as panel:
                require(select.select([panel.stdout], [], [], 5)[0] and
                        panel.stdout.readline().strip() == b"ready for handoff" and fixture.poll() is None,
                        "Handoff idle/ownership check failed")
                # The first drag sample is due in 1200 ms. The title-bar drag
                # lasts ~320 ms. A check only at the next sample misses it.
                command = [sender, "drag", "40", "85", "96", "85", "--steps", "2", "--duration-ms", "2400",
                           "--background", "--pid", pid]
                with subprocess.Popen(command, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE) as child:
                    limit = time.monotonic() + 1
                    while child.poll() is None and time.monotonic() < limit:
                        rows = events.read_text().splitlines()[1:]
                        if rows and rows[0].startswith("down 40 85 ") and rows[0].endswith(f" {sender_pid}"):
                            break
                        time.sleep(0.005)
                    else:
                        raise RuntimeError("Private press did not reach the test receiver")
                    require(fixture.poll() is None and panel.poll() is None, "Test panel closed before handoff")
                    started = time.monotonic()
                    panel.stdin.write(b"\x01")
                    panel.stdin.flush()
                    output, _ = child.communicate(timeout=7)
                    elapsed = time.monotonic() - started
                title, _ = panel.communicate(timeout=5)
                print(title.decode().strip())
                require(panel.returncode == 0, "Owned title bar or cursor restoration failed")
            time.sleep(0.15)
            rows = [line.split()[0] for line in events.read_text().splitlines()[1:]]
            data = json.loads(output)
            print(f"OBSERVE handoff to reply {elapsed * 1000:.0f} ms, exit {child.returncode}, private events {rows}")
            require(fixture.poll() is None and rows == ["down"] and elapsed < 0.3
                    and child.returncode == 6 and data.get("code") == "POINTER_IN_USE"
                    and data.get("windowId") == int(window) and data.get("globalEventsPosted") == 0,
                    "Private gesture did not yield to title-bar drag")
        finally:
            if fixture.poll() is None:
                fixture.terminate()
            fixture.wait(timeout=5)
    print("RESULT user drag took over an in-flight PID drag, no later PID sample or release, pointer restored")


def run_queue_handoff(kind, core, sender, executable, env):
    """Move twice, then return the cursor during a wait. Never click or type."""
    activity = kind == "scroll"
    expected = "INPUT_DURING_WAIT" if activity else "USER_MOUSE_OVERRIDE"
    mode = "--queue-activity" if activity else "--queue-handoff"
    if kind == "scope":
        mode = "--queue-scope"
    if activity:
        before = json.loads(subprocess.check_output([core, "agent-control", "status"], env=env, timeout=5))
    with subprocess.Popen([executable, mode], env=env, stdout=subprocess.PIPE) as panel:
        require(select.select([panel.stdout], [], [], 10)[0], "No handoff window")
        parts = panel.stdout.readline().decode().split()
        if parts[:1] == ["SKIP"] or (not parts and panel.wait(timeout=3) == 3):
            reason = " ".join(parts[1:]) if parts else "no verified idle desktop or window"
            print(f"SKIP {reason}. No queue dispatched.", flush=True)
            raise SystemExit(3)
        require(len(parts) == (7 if kind == "scope" else 6) and parts[0] == "owned"
                and int(parts[1]) == panel.pid and int(parts[2]) > 0
                and panel.poll() is None, "Queue idle/ownership check failed")
        first, last, y = map(int, parts[3:6])
        require(abs(first - last) == 136, "Unexpected pointer path")
        if kind == "scope":
            fixture_id = "com.xyztech.xyzlcu.local.pointer-fixture"
            foreground_id = "com.xyztech.xyzlcu.local.scope-front"
            require(int(parts[6]) > 0 and int(parts[6]) != panel.pid, "Incorrect foreground fixture")
            scope = Path(env["HOME"]) / ".xyzlcu" / "session-scope.json"
            scope.parent.mkdir(mode=0o700, exist_ok=True)
            scope.write_text(json.dumps({"apps": [foreground_id]}))
            denied = subprocess.run([sender, "move", str(first), str(y), "--allow-global"], env=env,
                                    text=True, capture_output=True, timeout=4)
            reply = json.loads(denied.stdout)
            require(denied.returncode == 6 and reply.get("code") == "SESSION_SCOPE_APP_DENIED"
                    and reply.get("globalEventsCreated") == reply.get("globalEventsPosted") == 0
                    and fixture_id in denied.stdout + denied.stderr and panel.poll() is None,
                    "Covering app was not denied before the warp")
            print("PASS allowed front app cannot authorize a different covering app")
            scope.write_text(json.dumps({"apps": [foreground_id, fixture_id]}))
        steps = [f"move {first} {y} --allow-global", f"move {last} {y} --allow-global", "sleep 1600",
                 "move 99999999 99999999 --allow-global"]
        payload = None
        if kind.startswith("mcp-"):
            tool = "batch" if kind == "mcp-batch" else "run_plan"
            args = [core, "mcp"]
            payload = json.dumps({"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {
                "name": tool, "arguments": {"steps": steps, "continue_on_error": True}}}) + "\n"
        elif kind in ("plan", "scroll", "scope"):
            args = [sender, "plan", "--json", json.dumps({"stop_on_error": False, "steps": steps})]
        else:
            args = [sender, kind, "--continue-on-error"] + (["-c"] if kind == "batch" else []) + ["; ".join(steps)]
        with subprocess.Popen(args, env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                              stderr=subprocess.PIPE, text=True) as child:
            if payload:
                child.stdin.write(payload)
                child.stdin.flush()
            title, _ = panel.communicate(timeout=6)
            started = time.monotonic()
            output, error = child.communicate(timeout=8)
            elapsed = round((time.monotonic() - started) * 1_000)
        require(panel.returncode == 0 and b"queue takeover restored true" in title,
                f"Queue did not reach both owned positions or restore cursor (exit={child.returncode})")
        if payload:
            reply = json.loads(output)["result"]
            failed = child.returncode == 0 and reply.get("isError") is True
            output = "\n".join(row["text"] for row in reply["content"])
        else:
            failed = child.returncode == 6
        text = output + error
        print(f"OBSERVE {kind} exit={child.returncode}, {expected}={expected in text}, "
              f"next={'POINTER_OUT_OF_BOUNDS' in text}, reply after restoration {elapsed} ms")
        require(failed and expected in text and "POINTER_OUT_OF_BOUNDS" not in text,
                "Later step not stopped after pointer takeover")
        require(elapsed < 900, "No cooperative takeover check during the wait")
        status = json.loads(subprocess.check_output([core, "agent-control", "status"], env=env, timeout=5))
        if activity:
            require(before["mode"] == status["mode"] != "stopped", "Activity changed persistent stop")
        else:
            require(status["mode"] == "stopped", "Stop did not stay latched")
            # Only this test's own short-lived home and disposable daemon.
            subprocess.run([sender, "loop-reset"], env=env, check=True, stdout=subprocess.DEVNULL, timeout=5)
        probe = subprocess.run([sender, "batch", "-c", "sleep 10; sleep 10"], env=env, capture_output=True, timeout=5)
        require(probe.returncode == 0 and probe.stdout.splitlines() == [b"ok", b"ok"], "Pointer leaked across tasks")
        control = "no persistent stop" if activity else "stop retained until test reset"
        print(f"RESULT {kind} yielded, cursor restored, {control}, fresh test batch unaffected")


def run_window_move(root, sender, executable, env):
    """Only address our own process. Ask it for fresh NSWindow frames independently of AX."""
    with subprocess.Popen([executable], env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE) as fixture:
        def readback():
            require(fixture.poll() is None, "Owned movewin fixture exited")
            fixture.stdin.write(b"\x01")
            fixture.stdin.flush()
            require(select.select([fixture.stdout], [], [], 5)[0], "Window readback timed out")
            values = list(map(int, fixture.stdout.readline().split()))
            require(len(values) == 16 and values[0] == fixture.pid and len(set(values[1::5])) == 3
                    and min(values[1::5]) > 0, "Window fixture identity")
            return [values[i:i + 5] for i in (1, 6, 11)]

        def move(tx, ty, *options, title="Probe Main"):
            require(fixture.poll() is None, "Missing movewin receiver")
            command = [sender, "movewin", f"pid:{fixture.pid}", str(tx), str(ty), "--title", title,
                       *options, "--allow-global"]
            result = subprocess.run(command, capture_output=True, text=True, timeout=8, env=env)
            reply = json.loads(result.stdout)
            require(reply.get("globalEventsPosted", 0) == 0, "Unexpected global input")
            return result.returncode, reply, readback()

        try:
            before = readback()
            wid, x, y, width, height = before[0]
            x += 17
            y -= 12

            def refused(label, code, expected, *options, tx=x, title="Probe Main"):
                status, data, rows = move(tx, y, *options, title=title)
                require(status == code and data.get("code") == expected and rows == before,
                        f"{label}: exit={status} code={data.get('code')} unchanged={rows == before}")
                print(f"PASS {label}: all three original frames preserved")

            refused("two matching windows", 4, "WINDOW_AMBIGUOUS", title="Probe Twin")
            refused("invalid size", 4, "WINDOW_GEOMETRY_INVALID", "--w", "-7")
            refused("display gap", 4, "WINDOW_TOP_UNREACHABLE", tx=99999999)
            refused("extra argument", 1, "ARGUMENT_ERROR", "extra")
            state = root / ".xyzlcu"
            state.mkdir(mode=0o700, exist_ok=True)
            scope = state / "session-scope.json"
            scope.write_text('{"apps":["com.example.denied"]}')
            refused("destination excluded", 6, "SESSION_SCOPE_APP_DENIED")
            scope.write_text('{"apps":["com.xyztech.xyzlcu.local.pointer-fixture"]}')
            locks = state / "transactions"
            locks.mkdir(mode=0o700, exist_ok=True)
            gate = locks / f"pid-{fixture.pid}.lock"
            gate.touch(mode=0o600, exist_ok=True)
            with gate.open("r+b") as handle:
                fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
                refused("same process busy", 6, "APP_TRANSACTION_BUSY")
            for label, tx, ty, new_width, new_height, opts in (
                ("position", x, y, width, height, []),
                ("width only", x, y, width + 23, height, ["--w", str(width + 23)]),
                ("move and resize", x + 7, y + 10, width, height + 24, ["--w", str(width), "--h", str(height + 24)]),
            ):
                status, data, rows = move(tx, ty, *opts)
                expected = [wid, tx, ty, new_width, new_height]
                require(status == 0 and data.get("verified") is True and data.get("verification") == "window-geometry"
                        and data.get("windowId") == wid and rows == [expected, *before[1:]]
                        and data.get("frame") == dict(zip(("x", "y", "w", "h"), expected[1:])),
                        f"{label}: exit={status} code={data.get('code')} measured={rows[0]} expected={expected} "
                        f"stage={data.get('error') if data.get('code') == 'WINDOW_MOVE_UNVERIFIED' else '-'}")
                print(f"PASS {label}: independent frame and both decoys, "
                      f"position reads {data.get('positionSamples')}, size reads {data.get('sizeSamples')}")
            # Request a width smaller than the native window's configured
            # minimum. A provider can reject or clamp, never claim a match.
            status, data, rows = move(x + 7, y + 10, "--w", "130")
            require(status == 5 and not data.get("verified") and rows[0][3] != 130 and rows[1:] == before[1:],
                    f"minimum size: exit={status} code={data.get('code')} measured={rows[0]}")
            print(f"PASS native size constraint: width {rows[0][3]}, no false success")
        finally:
            fixture.stdin.close()
            fixture.wait(timeout=5)
    print("RESULT 10 window move cases, 3 owned windows, independent readback")


def run_cases(core, fixture, events, env, sender_pid, moving):
    pid, window = wait_for_receiver(fixture, events)

    def invoke(label, args, expected, code=0, timeout=5000, takeover=False):
        require(fixture.poll() is None, "Fixture exited before " + label)
        previous = len(events.read_text().splitlines())
        command = [core, *args, "--background", "--pid", pid, "--assert-no-contention"]
        with subprocess.Popen(command, env=dict(env, XYZLCU_COMMAND_TIMEOUT_MS=str(timeout)),
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True) as child:
            if takeover:
                limit = time.monotonic() + 2
                while child.poll() is None and time.monotonic() < limit:
                    new = events.read_text().splitlines()[previous:]
                    if new and new[0].startswith(("down ", "keydown ")):
                        break
                    time.sleep(0.01)
                else:
                    raise RuntimeError("Missing press before simulated takeover")
                # Same one-shot file as the passive Escape monitor, in the
                # private test home. Never send keystrokes to the desktop.
                home = Path(env["HOME"]) / ".xyzlcu"
                home.mkdir(mode=0o700, exist_ok=True)
                pending = home / "test-takeover"
                pending.write_text(json.dumps({"reason": "double-escape"}))
                stopped_at = time.monotonic()
                pending.replace(home / "user-takeover.json")
            output, error = child.communicate(timeout=8)
            if takeover:
                latency = time.monotonic() - stopped_at
                require(latency < 1.5, "Takeover was not checked during the long wait")
                print(f"OBSERVE takeover to process exit {latency * 1000:.0f} ms")
        require(child.returncode == code, f"{label} exited {child.returncode}: {error[:200]}")
        data = json.loads(output)
        require(data.get("globalEventsPosted", 0) == 0 and data.get("windowId") == int(window),
                label + " wrong target or global dispatch")
        require(data.get("frontmostBefore", {}).get("pid") == data.get("frontmostAfter", {}).get("pid"),
                label + " focus changed")
        if takeover:
            require(data.get("code") == "USER_DOUBLE_ESCAPE", label + " expected a takeover refusal")
        elif moving:
            require(data.get("code") == "LOCATE_TARGET_CHANGED", label + " missing target change refusal")
        elif code == 75:
            require(data.get("code") == "COMMAND_DEADLINE_EXPIRED", label + " unexpected deadline result")
        elif not code:
            require(data.get("background") and data.get("pid") == int(pid)
                    and not data.get("cursorMoved") and not data.get("frontmostChanged")
                    and data.get("verified") is False, label + " unexpected background receipt")
        time.sleep(0.15)
        received = []
        for row in events.read_text().splitlines()[previous:]:
            kind, x, y, when, sender = row.split()
            expected_pid = fixture.pid if kind == "moved" else (sender_pid or child.pid)
            require(int(sender) == expected_pid, label + " unexpected sender")
            received.append((kind, int(x), int(y), int(when)))
        require([item[:3] for item in received] == expected, f"{label}: {received}")
        elapsed = received[-1][3] - received[0][3] if received else 0
        if code == 75:
            # A deadline error reported only after the full 2–2.4 s hold is
            # insufficient. Check the target event span as well as the receipt.
            require(0 <= elapsed < timeout + 400, f"{label} did not release in time: {elapsed} ms")
        print(f"PASS {label} · {len(received)} records · {elapsed} ms")
        return elapsed

    if moving:
        invoke("target moved after press", ["drag", "55", "100", "105", "100", "--steps", "1", "--duration-ms", "450"],
               [("down", 55, 100), ("moved", 24, 0)], code=4)
        return
    run_plan_checks(core, pid, env)

    # A receipt alone cannot prove that no mouse-down reached the window.
    # Test each refusal before a valid drag in this same private session.
    state = Path(env["HOME"]) / ".xyzlcu"
    require(state.parent == events.parent, "Unexpected test state path")
    state.mkdir(mode=0o700, exist_ok=True)
    denied = [
        ("guide-mode.json", {"enabled": False}, "GUIDE_MODE_UNREADABLE"),
        ("guide-mode.json", {"schema": "xyzlcu-guide-mode-v1", "enabled": True}, "GUIDE_REFUSES_MUTATION"),
        ("session-scope.json", {"apps": False}, "SESSION_SCOPE_UNREADABLE"),
        ("session-scope.json", {"apps": ["com.example.not-the-test-window"]}, "SESSION_SCOPE_APP_DENIED"),
    ]
    for name, config, policy in denied:
        previous = events.read_bytes()
        path = state / name
        with path.open("x") as record:
            json.dump(config, record)
        try:
            result = subprocess.run(
                [core, "drag", "40", "85", "100", "85", "--background", "--pid", pid, "--assert-no-contention"],
                env=env, stdin=subprocess.DEVNULL, text=True, capture_output=True, timeout=5)
            data = json.loads(result.stdout)
            require(result.returncode == 6 and data.get("code") == policy and data.get("globalEventsPosted", 0) == 0,
                    f"{policy}: unexpected refusal {result.returncode}, {data.get('code')}")
            time.sleep(0.15)
            require(fixture.poll() is None and events.read_bytes() == previous, policy + " delivered input")
            print(f"PASS {policy} · no target events")
        finally:
            path.unlink()

    duration = invoke("three-step drag", ["drag", "40", "85", "100", "85", "--steps", "3", "--duration-ms", "240"],
                      [("down", 40, 85), ("drag", 60, 85), ("drag", 80, 85), ("drag", 100, 85), ("up", 100, 85)])
    require(200 <= duration < 1600, "Drag did not span the requested duration")
    invoke("omitted waypoint", ["stroke", "--points", "65,75;999,75;120,75", "--steps", "1"], [], code=4)
    invoke("timeout before first movement", ["stroke", "--points", "44,96;144,96", "--steps", "1",
                                             "--duration-ms", "2400"],
           [("down", 44, 96), ("up", 44, 96)], code=75, timeout=700)
    invoke("timeout after movement", ["drag", "48", "104", "168", "104", "--steps", "3", "--duration-ms", "2400"],
           [("down", 48, 104), ("drag", 88, 104), ("up", 88, 104)], code=75, timeout=1400)
    invoke("timeout during hold", ["click", "60", "120", "--via", "pid", "--hold", "2000", "--double"],
           [("down", 60, 120), ("up", 60, 120)], code=75, timeout=750)
    invoke("PID scroll", ["scroll", "0", "1", "--at", "94,125", "--via", "pid"], [("scroll", 94, 125)])
    invoke("paired double click", ["click", "75", "130", "--via", "pid", "--double", "--hold", "35"],
           [("down", 75, 130), ("up", 75, 130)] * 2)
    invoke("PID key pairs", ["key", "a", "b", "--via", "pid", "--hold", "25"],
           [("keydown", 0, 0), ("keyup", 0, 0), ("keydown", 11, 0), ("keyup", 11, 0)])
    invoke("PID key deadline", ["key", "a", "b", "--via", "pid", "--hold", "2400"],
           [("keydown", 0, 0), ("keyup", 0, 0)], code=75, timeout=750)
    invoke("PID key takeover", ["key", "a", "b", "--via", "pid", "--hold", "3000"],
           [("keydown", 0, 0)], code=6, takeover=True)
    # Last gesture only. Never send a new mouse-up into a revoked scope.
    invoke("user takeover", ["drag", "50", "95", "90", "95", "--steps", "1", "--duration-ms", "3000"],
           [("down", 50, 95)], code=6, takeover=True)
    for bad in ["nan", "inf", "-1", "120001", "1e50"]:
        invalid = subprocess.run([core, "version"], env=dict(env, XYZLCU_DELAY=bad), text=True,
                                 capture_output=True, timeout=5)
        require(invalid.returncode == 1 and "--delay" in invalid.stderr, "Unvalidated event delay")
    require(subprocess.check_output([core, "version"], env=env, timeout=5).startswith(b"xyzlcu "),
            "Previous failure leaked into a clean command")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--core", type=Path, default=Path("build/xyzlcu-core"))
    parser.add_argument("--daemon", action="store_true", help="use a new private daemon and its adjacent C client")
    live = parser.add_mutually_exclusive_group()
    live.add_argument("--held-drag", action="store_true",
                      help="ONLY on an idle desktop, synthesize a short drag on an owned window with a private daemon")
    live.add_argument("--handoff", action="store_true",
                      help="ONLY when idle, start a PID drag then a title-bar drag on two owned windows")
    live.add_argument("--window-move", action="store_true",
                      help="move and resize only a disposable test panel via AX, may activate the test app")
    live.add_argument("--queue-handoff", choices=["batch", "run", "plan", "mcp-batch", "mcp-plan", "scroll", "scope"],
                      help="ONLY when idle, move twice over an owned panel then restore during a wait; scroll adds one pixel")
    args = parser.parse_args()
    core = args.core.resolve(strict=True)
    require(platform.system() == "Darwin" and core.is_file() and os.access(core, os.X_OK),
            "This test needs macOS and a built xyzlcu-core")
    with tempfile.TemporaryDirectory(prefix="xyzlcu-pointer-") as name:
        root = Path(name)
        shared_pointer = args.held_drag or args.handoff or bool(args.queue_handoff)
        executable = build_fixture(root, shared_pointer, window_move=args.window_move)
        if args.queue_handoff == "scope":
            build_fixture(root / "front", True, foreground=True)
        receiver = build_fixture(root / "receiver", False) if args.handoff else None
        env = dict(HOME=name, CFFIXED_USER_HOME=name, TMPDIR=name + "/", PATH="/usr/bin:/bin:/usr/sbin:/sbin",
                   XYZLCU_DAEMON="0", XYZLCU_AUTOSTART="0", XYZLCU_PREWARM="0", XYZLCU_CURSOR_HIGHLIGHT="0",
                   XYZLCU_SOCKET=str(root / "absent.sock"))
        with isolated_sender(core, env, args.daemon or args.held_drag or args.handoff) as (sender, pid):
            if args.window_move:
                run_window_move(root, sender, executable, env)
                return
            if shared_pointer:
                print("Keep the desktop idle. Checking the test window and pointer in 9 seconds.", flush=True)
                time.sleep(9)
                if args.queue_handoff:
                    try:
                        run_queue_handoff(args.queue_handoff, core, sender, executable, env)
                    finally:
                        if args.queue_handoff == "scope":
                            # The second fixture exits on its own six-second timer.
                            time.sleep(6.2)
                    return
                if args.handoff:
                    env["XYZLCU_COMMAND_TIMEOUT_MS"] = "5000"
                    run_handoff(root, sender, pid, executable, receiver, env)
                    return
                env["XYZLCU_COMMAND_TIMEOUT_MS"] = "350"
                subprocess.run([executable, sender], env=env, check=True, timeout=10)
                print("RESULT owned title bar moved, competing PID drag and AX movewin refused, pointer restored")
                return
            for moving in [False, True]:
                events = root / ("moved" if moving else "events")
                with events.open("xb") as stream:
                    command = [executable, "--move-on-press"] if moving else [executable]
                    fixture = subprocess.Popen(command, env=env, stdout=stream)
                    try:
                        run_cases(sender, fixture, events, env, pid, moving)
                    finally:
                        if fixture.poll() is None:
                            fixture.terminate()
                        fixture.wait(timeout=5)
        print("RESULT 9 PID pointer and 3 key scenarios, 4 input refusals, process queue only, plus 2 read-only plans and delay validation")


if __name__ == "__main__":
    main()
