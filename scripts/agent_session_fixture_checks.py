"""Real background multi-agent acceptance, using two owned fixture processes."""
from concurrent.futures import ThreadPoolExecutor
import fcntl
import math
import threading
import json
import os
from pathlib import Path
import plistlib
import shutil
import signal
import subprocess
import time
import uuid
from fixture_process import FixtureProcess


def check_agent_sessions(core, env, work, first_app, host, fixture, command, state, row, wait_for, run, stress=False, scheduler=False, mixed=False, launchd_ax=False):
    work = Path(work)
    other_dir = work / "second"
    other_dir.mkdir()
    app = other_dir / "XYZLCUIdentityFixture.app"
    shutil.copytree(first_app, app)
    nonce = uuid.uuid4().hex
    plist_path = app / "Contents/Info.plist"
    plist = plistlib.loads(plist_path.read_bytes())
    plist.update(XYZLCUTestRunID=nonce, XYZLCUTestDirectory=str(other_dir))
    plist_path.write_bytes(plistlib.dumps(plist))
    result = run(["codesign", "--force", "--sign", "-", "--identifier", plist["CFBundleIdentifier"], app])
    assert result.returncode == 0, result.stderr
    owned = FixtureProcess(app, nonce)
    names = ["qa-" + uuid.uuid4().hex[:16] for _ in range(4)]
    root = Path.home() / ".xyzlcu" / "sessions"
    default_env = {k: v for k, v in env.items() if k != "XYZLCU_SESSION"}
    sessions = [{k: v for k, v in env.items() if k not in ("XYZLCU_SOCKET", "XYZLCU_SESSION")} | {"XYZLCU_SESSION": name} for name in names]
    targets = {}

    def cli(e, *args, success=True):
        result = run([core, *args], timeout=15, env=e)
        assert (result.returncode == 0) == success, (args, result.stdout, result.stderr)
        return json.loads(result.stdout)

    def mcp(e, tool, arguments):
        request = {"jsonrpc": "2.0", "id": 1, "method": "tools/call",
                   "params": {"name": tool, "arguments": arguments}}
        result = subprocess.run([core, "mcp"], env=e, input=json.dumps(request) + "\n",
                                capture_output=True, text=True, timeout=15, check=True)
        response = json.loads(result.stdout)["result"]
        assert not response["isError"], response
        return json.JSONDecoder().raw_decode(response["content"][0]["text"].lstrip())[0]

    def bind(e, pid, window):
        response = cli(e, "focus", "start", "--pid", str(pid), "--window-id", str(window), "--no-border")
        assert response["available"] and response["windowId"] == window, response
        return response

    def second_state():
        try:
            return json.loads((other_dir / "state.json").read_text())
        except (OSError, ValueError):
            return {}

    def refresh_second():
        request = owned.command("refresh")
        return wait_for(lambda: (s if (s := second_state()).get("lastCommand") == request else None),
                        "second fixture refresh")

    try:
        launch = run([host, "launch", app])
        assert launch.returncode == 0, launch.stderr
        launched = json.loads(launch.stdout)
        owned.watch_launch(launched)
        second = wait_for(lambda: (s if (s := second_state()).get("runID") == nonce else None), "second fixture ready")
        assert second["pid"] != fixture["pid"] and second["bundlePath"] == str(app), second
        row("two distinct native application processes launched without activation")
        a, b, c, empty = sessions
        for forbidden in [("set-text", "--role", "AXTextField", "unsafe"),
                          ("key", "a"), ("type", "unsafe"), ("activate", "Safari"), ("focus", "start")]:
            denial = cli(empty, *forbidden, success=False)
            assert denial["code"] == "FOCUS_SCOPE_REFUSED" and denial["globalEventsCreated"] == 0, denial
        row("unbound named session fails closed without keyboard or global fallback")
        cfg = cli(empty, "mcp-config")
        server = cfg["mcpServers"]["xyzlcu-" + names[3]]
        assert server["env"]["XYZLCU_SESSION"] == names[3] and server["env"]["XYZLCU_DAEMON"] == "0", cfg
        for invalid in ("../invalid", "UPPER", "", "bad/name"):
            result = run([core, "focus", "status"], env=dict(empty, XYZLCU_SESSION=invalid))
            assert result.returncode != 0, result
        result = run([core, "focus", "status"], env=dict(empty, XYZLCU_SOCKET=str(work / "unused.sock")))
        assert result.returncode != 0, result
        row("named MCP export and malformed namespace rejection")

        targets[names[0]] = bind(a, fixture["pid"], fixture["windowIDs"][0])
        targets[names[1]] = bind(b, fixture["pid"], fixture["windowIDs"][1])
        targets[names[2]] = bind(c, second["pid"], second["windowIDs"][0])
        assert len({t["session"] for t in targets.values()}) == 3
        for e, name in zip(sessions[:3], names[:3]):
            actual = cli(e, "focus", "status")
            assert actual["session"] == targets[name]["session"] and actual["agentSession"] == name, actual
        row("three independent focus sessions keep their exact window bindings")
        if mixed or launchd_ax:
            from scheduler_mixed_fixture_checks import check_mixed_service
            check_mixed_service(core, env, names, command, refresh_second, row, launchd=launchd_ax)
            return
        if scheduler:
            from scheduler_fixture_checks import check_scheduler
            check_scheduler(core, env, work, names, fixture, second, command, state, refresh_second, row)
            return
        for e in (empty, default_env):
            denied = cli(e, "focus", "start", "--window-id", str(fixture["windowIDs"][0]), "--no-border", success=False)
            assert denied["code"] == "WINDOW_ALREADY_RESERVED", denied
            assert not cli(e, "focus", "status")["active"]
        denied = cli(b, "focus", "switch", "--window-id", str(fixture["windowIDs"][0]), success=False)
        assert denied["code"] == "WINDOW_ALREADY_RESERVED", denied
        assert cli(b, "focus", "status")["session"] == targets[names[1]]["session"]
        row("duplicate window claims refused across named and custom-root default sessions; failed switch preserves binding")
        result = cli(a, "set-text", "--role", "AXTextField", "--id", "xyzlcu-fixture-text-0", "agent A")
        assert result["route"] == "ax-direct-value" and result["verified"], result
        result = cli(b, "set-text", "--role", "AXTextField", "--id", "xyzlcu-fixture-text-1", "agent B")
        assert result["route"] == "ax-direct-value" and result["verified"], result
        assert command("refresh")["text"] == ["agent A", "agent B"]
        row("separate windows in one app receive only their own exact AX text writes")
        assert mcp(c, "focus_status", {})["session"] == targets[names[2]]["session"]
        result = mcp(c, "xyzlcu", {"args": ["set-text", "--role", "AXTextField", "--id", "xyzlcu-fixture-text-0", "MCP C"]})
        assert result["verified"], result
        assert refresh_second()["text"][0] == "MCP C"
        row("named MCP has independent binding and AX-only text write")
        # Hold the actual process gate deterministically. Same-process windows and
        # an isolated default-focus session must refuse while another PID proceeds.
        cli(b, "focus", "stop")
        legacy = bind(default_env, fixture["pid"], fixture["windowIDs"][1])
        denied = cli(b, "focus", "start", "--window-id", str(fixture["windowIDs"][1]), "--no-border", success=False)
        assert denied["code"] == "WINDOW_ALREADY_RESERVED", denied
        row("explicit release permits new owner; custom-root default reservation blocks named claim")
        gate = Path.home() / ".xyzlcu" / "transactions" / f"pid-{fixture['pid']}.lock"
        with gate.open("r+") as held:
            fcntl.flock(held, fcntl.LOCK_EX | fcntl.LOCK_NB)
            for e in (a, default_env):
                denied = cli(e, "click-el", "--role", "AXButton", "--title", "Fixture counter", success=False)
                assert denied["code"] == "APP_TRANSACTION_BUSY", denied
                assert denied["globalEventsCreated"] == denied["globalEventsPosted"] == 0, denied
            row("same-app named and default writers refuse when application transaction is held")
            result = cli(c, "set-text", "--role", "AXTextField", "--id", "xyzlcu-fixture-text-0", "independent PID")
            assert result["verified"] and refresh_second()["text"][0] == "independent PID", result
            row("different application remains writable while first application's gate is held")
        cli(default_env, "focus", "stop")
        targets[names[1]] = bind(b, fixture["pid"], fixture["windowIDs"][1])
        # Truly overlap two independent subprocess requests.
        with ThreadPoolExecutor(max_workers=2) as pool:
            left = pool.submit(cli, a, "set-text", "--role", "AXTextField", "--id", "xyzlcu-fixture-text-0", "parallel A")
            right = pool.submit(cli, c, "set-text", "--role", "AXTextField", "--id", "xyzlcu-fixture-text-0", "parallel C")
            assert left.result()["verified"] and right.result()["verified"]
        assert command("refresh")["text"] == ["parallel A", "agent B"]
        assert refresh_second()["text"] == ["parallel C", "Owned fixture text"]
        row("parallel direct AX writes to two application processes preserve both documents")
        # A real asynchronous worker must keep its parent's app and session
        # gates alive, even after the initiating CLI exits.
        dispatched = cli(a, "press", "--role", "AXButton", "--title", "Fixture slow press", "--async")
        assert dispatched["async"] and dispatched["taskId"] and not dispatched["verified"], dispatched
        task = dispatched["taskId"]
        wait_for(lambda: state().get("slowPressStarted"), "async owned fixture press began", seconds=4)
        invoking = cli(a, "worker-status", task)
        assert invoking["available"] and invoking["phase"] == "invoking" and not invoking["terminal"], invoking
        assert invoking["invocationMayHaveOccurred"] and not invoking["businessVerified"] and not invoking["retrySafe"], invoking
        assert not cli(c, "worker-status", task)["available"]
        blocked = cli(a, "worker-ack", task, "--accept-uncertainty", success=False)
        assert blocked["code"] == "SESSION_TRANSACTION_BUSY", blocked
        row("async receipt is queryable and isolated; acknowledgment cannot bypass active worker gate")
        with gate.open("r+") as attempt:
            try:
                fcntl.flock(attempt, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                pass
            else:
                fcntl.flock(attempt, fcntl.LOCK_UN)
                raise AssertionError("async child did not retain application gate")
        with (root / names[0] / "lock.json.mutation").open("r+") as attempt:
            try:
                fcntl.flock(attempt, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                pass
            else:
                fcntl.flock(attempt, fcntl.LOCK_UN)
                raise AssertionError("async child did not retain original session gate")
        row("asynchronous AX worker retains application and session gates after parent exits")
        wait_for(lambda: state().get("slowPressFinished"), "async fixture press finished", seconds=5)
        with gate.open("r+") as attempt:
            def released():
                try:
                    fcntl.flock(attempt, fcntl.LOCK_EX | fcntl.LOCK_NB)
                    fcntl.flock(attempt, fcntl.LOCK_UN)
                    return True
                except BlockingIOError:
                    return False
            wait_for(released, "worker gate released", seconds=5)
        row("asynchronous worker releases gate after the provider returns")
        receipt = cli(a, "worker-status", task)
        assert receipt["terminal"] and receipt["taskId"] == task, receipt
        assert (receipt["phase"], receipt["axStatus"]) in (("axReturned", 0), ("providerError", -25204)), receipt
        assert not receipt["businessVerified"] and not receipt["retrySafe"], receipt
        assert state()["slowPressFinished"], receipt
        row("slow action receipt records actual provider outcome separately from observed effect",
            reason=f"provider={receipt['phase']}, axStatus={receipt['axStatus']}, fixtureFinished=true")
        before = command("refresh")["counter"]
        if receipt["requiresAcknowledgment"]:
            denied = cli(a, "press", "--role", "AXButton", "--title", "Fixture counter", "--async", success=False)
            assert denied["code"] == "AX_WORKER_OUTCOME_UNRESOLVED", denied
            assert command("refresh")["counter"] == before
            acknowledgment = cli(a, "worker-ack", task, "--accept-uncertainty")
            assert acknowledgment["acknowledged"] and not acknowledgment["requiresAcknowledgment"], acknowledgment
            assert acknowledgment["phase"] == receipt["phase"] and not acknowledgment["retrySafe"], acknowledgment
            row("uncertain provider result blocks further async dispatch until explicit acknowledgment")
        fast = cli(a, "press", "--role", "AXButton", "--title", "Fixture counter", "--async")
        assert fast["taskId"] != task and not fast["verified"], fast
        completed = wait_for(lambda: (r if (r := cli(a, "worker-status", fast["taskId"])).get("terminal") else None),
                             "fast action receipt terminal", seconds=5)
        assert completed["phase"] == "axReturned" and completed["axStatus"] == 0, completed
        assert command("refresh")["counter"] == before + 1
        assert not completed["businessVerified"] and not completed["retrySafe"]
        assert not cli(a, "worker-status", task)["available"]
        assert mcp(a, "worker_status", {"task_id": fast["taskId"]})["taskId"] == fast["taskId"]
        row("fast action returns AX success; exact effect checked separately; latest receipt query via MCP")
        # Simulate an interrupted worker using only this disposable namespace's
        # completed receipt, with no worker active. Never edit real receipts.
        record_path = root / names[0] / "ax-worker-latest.json"
        with (root / names[0] / "lock.json.mutation").open("r+") as session_gate, gate.open("r+") as app_gate:
            fcntl.flock(session_gate, fcntl.LOCK_EX | fcntl.LOCK_NB)
            fcntl.flock(app_gate, fcntl.LOCK_EX | fcntl.LOCK_NB)
            record = json.loads(record_path.read_text())
            record["phase"] = "invoking"
            record.pop("axStatus", None)
            record.pop("acknowledgedAt", None)
            record_path.write_text(json.dumps(record))
        unknown = cli(a, "worker-status", fast["taskId"])
        assert unknown["requiresAcknowledgment"] and not unknown["terminal"], unknown
        cli(a, "worker-ack", str(uuid.uuid4()), "--accept-uncertainty", success=False)
        denied = cli(a, "press", "--role", "AXButton", "--title", "Fixture counter", "--async", success=False)
        assert denied["code"] == "AX_WORKER_OUTCOME_UNRESOLVED", denied
        assert command("refresh")["counter"] == before + 1
        acknowledged = cli(a, "worker-ack", fast["taskId"], "--accept-uncertainty")
        assert acknowledged["acknowledged"] and not acknowledged["requiresAcknowledgment"], acknowledged
        assert acknowledged["phase"] == "invoking" and not acknowledged["terminal"] and not acknowledged["retrySafe"], acknowledged
        row("simulated interrupted receipt preserves uncertainty; explicit acknowledgment never dispatches an action")
        # Real termination of ONLY this test-created CLI worker. The target
        # fixture and unrelated user processes are never signalled. Verify
        # receipt identity, exact fixture PID/window, executable argv, and
        # task namespace before the signal.
        crash = cli(a, "press", "--role", "AXButton", "--title", "Fixture interrupted press", "--async")
        crash_id = crash["taskId"]
        wait_for(lambda: state().get("interruptedPressStarted"), "owned fixture action started", seconds=3)
        live = cli(a, "worker-status", crash_id)
        assert live["phase"] == "invoking" and live["workerIdentityAtProbe"] == "identityMatches", live
        assert live["sessionGateAtProbe"] == live["applicationGateAtProbe"] == "exclusiveHolderAtProbe", live
        assert not live["receiptChangedDuringProbe"] and live["targetPID"] == fixture["pid"], live
        assert live["windowId"] == fixture["windowIDs"][0] and live["session"] == targets[names[0]]["session"]
        worker = live["workerPID"]
        assert worker > 1 and worker not in (fixture["pid"], second["pid"], os.getpid()), live
        argv = subprocess.check_output(["ps", "-ww", "-p", str(worker), "-o", "command="], text=True).strip()
        assert argv.startswith(str(Path(core).resolve()) + " __ax-press ") and f"--pid {fixture['pid']} " in argv, argv
        rechecked = cli(a, "worker-status", crash_id)
        assert rechecked["workerPID"] == worker and rechecked["workerProcessStart"] == live["workerProcessStart"]
        assert rechecked["phase"] == "invoking" and rechecked["workerIdentityAtProbe"] == "identityMatches", rechecked
        os.kill(worker, signal.SIGKILL)
        def worker_exited():
            r = cli(a, "worker-status", crash_id)
            return r if (r["workerIdentityAtProbe"] in ("notPresentAtProbe", "unverifiable") and
                r["sessionGateAtProbe"] == r["applicationGateAtProbe"] == "noExclusiveHolderAtProbe") else None
        interrupted = wait_for(worker_exited, "owned worker exited and kernel released gates", seconds=5)
        assert interrupted["phase"] == "invoking" and not interrupted["terminal"], interrupted
        assert interrupted["requiresAcknowledgment"] and not interrupted["retrySafe"], interrupted
        row("real disposable AX worker termination leaves ambiguous receipt; both kernel gates released")
        # The recipient may still finish after its caller dies.
        finished = wait_for(lambda: (v if (v := state()).get("interruptedPressFinished") else None),
                            "recipient finished after worker exit", seconds=8)
        assert finished["interruptedPressCount"] == 1, finished
        denied = cli(a, "press", "--role", "AXButton", "--title", "Fixture interrupted press", "--async", success=False)
        assert denied["code"] == "AX_WORKER_OUTCOME_UNRESOLVED", denied
        assert command("refresh")["interruptedPressCount"] == 1
        ack = cli(a, "worker-ack", crash_id, "--accept-uncertainty")
        assert ack["acknowledged"] and ack["phase"] == "invoking" and not ack["retrySafe"]
        row("recipient effect survived real worker exit; automatic repeat blocked and explicit acknowledgment preserves uncertainty")
        # Independent subsequent action, not a replay of the interrupted one.
        recovered = cli(a, "press", "--role", "AXButton", "--title", "Fixture counter", "--async")
        done = wait_for(lambda: (r if (r := cli(a, "worker-status", recovered["taskId"])).get("terminal") else None),
                        "new independent async action completed", seconds=5)
        assert done["phase"] == "axReturned" and done["axStatus"] == 0, done
        assert command("refresh")["counter"] == before + 2
        row("new independent action succeeds after explicit acknowledgment; interrupted action stays exactly once")
        # Explicit per-element AX timeout against an owned four-second
        # action. A messaging error is not proof of provider cancellation.
        for bad in (["--ax-timeout-ms", "250"], ["--async", "--ax-timeout-ms", "249"],
                    ["--async", "--ax-timeout-ms", "10001"], ["--async", "--ax-timeout-ms", "nan"],
                    ["--async", "--list", "--ax-timeout-ms", "250"]):
            cli(a, "press", "--role", "AXButton", "--title", "Fixture interrupted press", *bad, success=False)
        assert command("refresh")["interruptedPressCount"] == 1
        row("invalid or non-async message timeout refuses without effect")
        timed = mcp(a, "press", {"role": "AXButton", "title": "Fixture interrupted press",
                                  "async": True, "ax_timeout_ms": 250})
        assert timed["messageTimeoutMs"] == 250 and not timed["verified"], timed
        timed_result = wait_for(lambda: (r if (r := cli(a, "worker-status", timed["taskId"])).get("terminal") else None),
                                "explicit messaging timeout returned", seconds=6)
        assert timed_result["phase"] == "providerError" and timed_result["axStatus"] == -25204, timed_result
        assert timed_result["messageTimeoutMs"] == 250 and timed_result["providerElapsedMs"] is not None, timed_result
        assert timed_result["providerElapsedMs"] < 2500, timed_result
        assert timed_result["requiresAcknowledgment"] and not timed_result["retrySafe"] and not timed_result["timeoutIsCancellation"]
        assert state()["interruptedPressCount"] == 1, "provider finished before observed timeout"
        row("explicit 250 ms messaging timeout returned before recipient completed",
            reason=f"AX={timed_result['axStatus']}, observedMs={timed_result['providerElapsedMs']:.2f}")
        wait_for(lambda: state()["interruptedPressCount"] == 2, "timed-out recipient completed independently", seconds=8)
        denied = cli(a, "press", "--role", "AXButton", "--title", "Fixture interrupted press", "--async", success=False)
        assert denied["code"] == "AX_WORKER_OUTCOME_UNRESOLVED", denied
        assert command("refresh")["interruptedPressCount"] == 2
        cli(a, "worker-ack", timed["taskId"], "--accept-uncertainty")
        row("timed-out action independently completed once and repeat was blocked")


        # Simulate an interrupted previous claim using only the owned fixture's
        # actual record, after its authoritative binding was released.
        claim = gate.parent / f"window-{fixture['pid']}-{fixture['windowIDs'][0]}.json"
        previous_record = claim.read_bytes()
        released = cli(a, "focus", "stop")
        assert released["reservationCleanup"] == "removed" and not claim.exists(), released
        row("normal stop removes only its own released reservation")
        with claim.open("xb") as record:
            os.fchmod(record.fileno(), 0o600)
            record.write(b"{malformed")
        try:
            denied = cli(empty, "focus", "start", "--window-id", str(fixture["windowIDs"][0]), "--no-border", success=False)
            assert denied["code"] == "WINDOW_RESERVATION_UNAVAILABLE", denied
            assert not cli(empty, "focus", "status")["active"]
            row("corrupt reservation fails closed without binding or mutation")
        finally:
            # Only the malformed record just created for this owned fixture.
            claim.unlink()
        with claim.open("xb") as record:
            os.fchmod(record.fileno(), 0o600)
            record.write(previous_record)
        # Two clients contend for the same released window at the same time.
        # At most one can acquire; a busy loser must not acquire on retry.
        contenders = [a, empty]
        def race(e):
            r = run([core, "focus", "start", "--window-id", str(fixture["windowIDs"][0]), "--no-border"], env=e)
            return r.returncode, json.loads(r.stdout)
        with ThreadPoolExecutor(max_workers=2) as pool:
            results = list(pool.map(race, contenders))
        assert sum(code == 0 for code, _ in results) == 1, results
        winner = next(i for i, (code, _) in enumerate(results) if code == 0)
        loser = 1 - winner
        denied = cli(contenders[loser], "focus", "start", "--window-id", str(fixture["windowIDs"][0]), "--no-border", success=False)
        assert denied["code"] == "WINDOW_ALREADY_RESERVED", denied
        cli(contenders[winner], "focus", "stop")
        assert not claim.exists()
        row("concurrent claim race recovers stale record, elects one owner, rejects later duplicate retry")
        assert cli(b, "focus", "status")["session"] == targets[names[1]]["session"]
        assert cli(c, "focus", "status")["session"] == targets[names[2]]["session"]
        row("stopping one agent preserves other independent bindings")
        assert not command("refresh")["everFrontmost"] and not refresh_second()["everFrontmost"]
        row("neither test application became frontmost")
        if stress:
            cli(b, "focus", "stop")
            cli(c, "focus", "stop")
            stress_agent_sessions(core, env, fixture, second, command, refresh_second, row, run)
    finally:
        for e in sessions:
            try:
                cli(e, "focus", "stop")
            except Exception as error:
                row("named fixture session cleanup", "FAIL", str(error))
        try:
            cli(default_env, "focus", "stop")
        except Exception as error:
            row("isolated default session cleanup", "FAIL", str(error))
        owned.stop()
        # Only test-created random session directories; no other sessions touched.
        for name in names:
            path = root / name
            if path.is_dir() and not path.is_symlink() and not (path / "lock.json").exists():
                shutil.rmtree(path)


def stress_agent_sessions(core, env, first, second, refresh_first, refresh_second, row, run):
    """Bounded real CLI namespaces, two owned PIDs, no foreground/input events."""
    def bounded(name, default, low, high):
        raw = os.environ.get(name, str(default))
        value = int(raw)
        if not low <= value <= high:
            raise ValueError(f"{name} must be between {low} and {high}")
        return value

    clients = bounded("XYZLCU_QA_CLIENTS", 20, 4, 50)
    workers = bounded("XYZLCU_QA_WORKERS", 8, 2, clients)
    claim_rounds = bounded("XYZLCU_QA_CLAIM_ROUNDS", 3, 1, 10)
    min_writes = bounded("XYZLCU_QA_WRITE_ROUNDS", 10, 1, 200)
    min_seconds = bounded("XYZLCU_QA_MIN_SECONDS", 0, 0, 120)
    max_writes = 400
    root = Path.home() / ".xyzlcu" / "sessions"
    names = ["qa-stress-" + uuid.uuid4().hex[:12] for _ in range(clients)]
    environments = [
        {k: v for k, v in env.items() if k not in ("XYZLCU_SESSION", "XYZLCU_SOCKET")}
        | {"XYZLCU_SESSION": name} for name in names
    ]
    pids = [first["pid"], second["pid"]]
    windows = [first["windowIDs"], second["windowIDs"]]

    timings = {}
    timing_lock = threading.Lock()

    def cli(i, *args):
        began = time.monotonic()
        result = run([core, *args], timeout=20, env=environments[i])
        data = json.loads(result.stdout)
        elapsed = (time.monotonic() - began) * 1000
        key = args[0] + (" " + args[1] if args[0] == "focus" else "")
        with timing_lock:
            timings.setdefault(key, []).append(elapsed)
        return result.returncode, data

    def rss_kib(pid):
        result = run(["ps", "-p", str(pid), "-o", "rss="])
        assert result.returncode == 0 and result.stdout.strip().isdigit(), result.stderr
        return int(result.stdout.strip())

    def percentile(samples, percent):
        ordered = sorted(samples)
        return round(ordered[max(0, math.ceil(percent * len(ordered)) - 1)], 2)

    def require_ok(i, *args):
        code, data = cli(i, *args)
        assert code == 0, (i, args, code, data)
        return data

    def assert_no_events(data):
        assert data.get("globalEventsCreated", 0) == 0 and data.get("globalEventsPosted", 0) == 0, data

    start = time.monotonic()
    claims = 0
    writes = 0
    busy = 0
    rejected = 0
    completed_rounds = 0
    rss_before = [rss_kib(pid) for pid in pids]
    rss_peak = rss_before[:]
    rss_after = None
    cleaned = 0
    try:
        with ThreadPoolExecutor(max_workers=workers) as pool:
            for round_number in range(claim_rounds):
                def claim(i):
                    group = i % 2
                    return cli(i, "focus", "start", "--pid", str(pids[group]),
                               "--window-id", str(windows[group][0]), "--no-border")

                results = list(pool.map(claim, range(clients)))
                claims += len(results)
                winners = [i for i, (code, _) in enumerate(results) if code == 0]
                assert len(winners) == 2 and {i % 2 for i in winners} == {0, 1}, results
                for i, (code, data) in enumerate(results):
                    assert_no_events(data)
                    if code:
                        assert data.get("code") in ("APP_TRANSACTION_BUSY", "WINDOW_ALREADY_RESERVED"), (round_number, i, data)
                        busy += data.get("code") == "APP_TRANSACTION_BUSY"
                        rejected += 1
                    status = require_ok(i, "focus", "status")
                    assert bool(status["active"]) == (i in winners), (i, status)
                    if i in winners:
                        assert status["windowId"] == windows[i % 2][0]
                        lock = root / names[i] / "lock.json"
                        assert lock.stat().st_mode & 0o777 == 0o600
                for i in winners:
                    released = require_ok(i, "focus", "stop")
                    assert released["reservationCleanup"] == "removed", released
            row(f"{clients} clients, {workers} concurrent slots, {claim_rounds} rounds, {claims} claims: exactly one owner per target PID/window each round",
                reason=f"refusedClaims={rejected}")

            owners = [(0, 0, 0), (2, 0, 1), (1, 1, 0), (3, 1, 1)]
            bindings = {}
            for i, app, window in owners:
                binding = require_ok(i, "focus", "start", "--pid", str(pids[app]),
                                     "--window-id", str(windows[app][window]), "--no-border")
                assert binding["windowId"] == windows[app][window]
                bindings[i] = binding["session"]

            # Numeric PID selectors remain exact constraints; a different
            # live fixture PID must never be substituted for the bound one.
            code, denial = cli(0, "set-text", "--pid", str(pids[1]), "--role", "AXTextField",
                               "--id", "xyzlcu-fixture-text-0", "wrong process")
            assert code != 0 and denial["code"] == "FOCUS_SCOPE_REFUSED", denial
            assert_no_events(denial)
            row("conflicting explicit PID is rejected before any mutation")

            # A deterministic busy denial must distinguish the session gate
            # from the shared app gate, and must not dispatch any input.
            with (root / names[0] / "lock.json.mutation").open("r+") as held:
                fcntl.flock(held, fcntl.LOCK_EX | fcntl.LOCK_NB)
                code, denial = cli(0, "set-text", "--role", "AXTextField", "--id",
                                   "xyzlcu-fixture-text-0", "must not write")
                assert code != 0 and denial["code"] == "SESSION_TRANSACTION_BUSY", denial
                assert_no_events(denial)
            row("held session gate reports typed pre-dispatch busy without mutation")

            write_start = time.monotonic()
            for round_number in range(max_writes):
                def write(owner):
                    i, app, window = owner
                    value = f"stress-{round_number}-{i}"
                    for attempt in range(20):
                        code, data = cli(i, "set-text", "--role", "AXTextField", "--id",
                                         f"xyzlcu-fixture-text-{window}", value)
                        assert_no_events(data)
                        if code == 0:
                            assert data["verified"] and data["route"] == "ax-direct-value", data
                            return i, value, attempt
                        # Only a typed, proven pre-dispatch gate denial may
                        # retry. No timeout/ambiguous write is retried.
                        assert data.get("code") in ("APP_TRANSACTION_BUSY", "SESSION_TRANSACTION_BUSY"), data
                        current = require_ok(i, "focus", "status")
                        assert current["available"] and current["session"] == bindings[i] and current["windowId"] == windows[app][window], current
                        time.sleep(min(0.01 * (attempt + 1), 0.15))
                    raise AssertionError("bounded write contention retries exhausted")

                results = list(pool.map(write, owners))
                values = {i: value for i, value, _ in results}
                writes += len(results)
                busy += sum(attempt for _, _, attempt in results)
                assert refresh_first("refresh")["text"] == [values[0], values[2]]
                assert refresh_second()["text"] == [values[1], values[3]]
                completed_rounds += 1
                if completed_rounds % 10 == 0:
                    rss_peak = [max(peak, rss_kib(pid)) for peak, pid in zip(rss_peak, pids)]
                    print(f"STRESS: rounds={completed_rounds}, verifiedWrites={writes}, elapsed={time.monotonic()-write_start:.2f}s", flush=True)
                if completed_rounds >= min_writes and time.monotonic() - write_start >= min_seconds:
                    break
            assert completed_rounds >= min_writes and time.monotonic() - write_start >= min_seconds, "bounded soak duration not reached"
            row(f"four window owners complete {writes} verified AX writes in {completed_rounds} rounds with independent exact readback")
            for i, _, _ in owners:
                require_ok(i, "focus", "stop")
        assert not refresh_first("refresh")["everFrontmost"] and not refresh_second()["everFrontmost"]
        rss_after = [rss_kib(pid) for pid in pids]
        rss_peak = [max(peak, after) for peak, after in zip(rss_peak, rss_after)]
        row("stress run preserves background-only execution",
            reason=f"claims={claims}, verifiedWrites={writes}, typedBusyDenials={busy}, elapsedSeconds={time.monotonic()-start:.2f}")
        row("fixture resource sampling (RSS KiB; not controller heap or leak proof)",
            reason=json.dumps({"baseline": rss_before, "sampledPeak": rss_peak, "final": rss_after}))
    finally:
        for i, name in enumerate(names):
            try:
                require_ok(i, "focus", "stop")
                path = root / name
                if path.is_dir() and not path.is_symlink() and not (path / "lock.json").exists():
                    shutil.rmtree(path)
                assert not path.exists(), f"owned session directory retained: {name}"
                cleaned += 1
            except Exception as error:
                row("stress-owned session cleanup", "FAIL", str(error))
        row("stress namespace cleanup", "PASS" if cleaned == clients else "FAIL",
            reason=f"removed={cleaned}/{clients}")
        for pid, window_ids in zip(pids, windows):
            for wid in window_ids:
                record = root.parent / "transactions" / f"window-{pid}-{wid}.json"
                assert not record.exists(), "owned window reservation remained after stop"
            gate_path = root.parent / "transactions" / f"pid-{pid}.lock"
            with gate_path.open("r+") as gate:
                fcntl.flock(gate, fcntl.LOCK_EX | fcntl.LOCK_NB)
                fcntl.flock(gate, fcntl.LOCK_UN)
        row("owned reservation cleanup and application gates released")
        row("CLI end-to-end latency samples in milliseconds (includes startup, contention denials and readback)",
            reason=json.dumps({name: {"count": len(values), "p50": percentile(values, 0.5),
                                     "p95": percentile(values, 0.95), "max": round(max(values), 2)}
                               for name, values in sorted(timings.items())}))
