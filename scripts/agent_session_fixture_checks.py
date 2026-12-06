"""Real background multi-agent acceptance, using two owned fixture processes."""
from concurrent.futures import ThreadPoolExecutor
import fcntl
import json
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import uuid
from fixture_process import FixtureProcess


def check_agent_sessions(core, env, work, first_app, host, fixture, command, state, row, wait_for, run):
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
        assert dispatched["async"], dispatched
        wait_for(lambda: state().get("slowPressStarted"), "async owned fixture press began", seconds=4)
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
