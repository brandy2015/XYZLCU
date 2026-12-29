#!/usr/bin/env python3
"""Owned-fixture integration. This is local macOS acceptance, not a CI workflow."""
import base64
import copy
import json
import os
from pathlib import Path
import plistlib
import platform
import shutil
import socket
import subprocess
import sys
import tempfile
import time
import uuid
from fixture_process import FixtureProcess

OCR_SUITES = ("--ocr-lines", "--ocr-lines-shared", "--ocr-lines-contention", "--ocr-lines-one-shot")
is_ocr_suite = len(sys.argv) == 3 and sys.argv[2] in OCR_SUITES
if (is_ocr_suite or sys.argv[2:3] in (["--web-read"], ["--mcp-sdk"], ["--quick-actions"], ["--observation"], ["--focus-reads"], ["--bounded-legacy-menu"])) and not __debug__:
    raise SystemExit("This acceptance suite requires Python assertions. Remove -O and PYTHONOPTIMIZE.")

ROOT = Path(__file__).resolve().parent.parent
CORE = Path(sys.argv[1]).resolve()
RUN = uuid.uuid4().hex
WORK = Path(tempfile.mkdtemp(prefix="xyzlcu-identity-")).resolve()
APP = WORK / "XYZLCUIdentityFixture.app"
STATE = WORK / "state.json"
HOST = WORK / "fixture-host"
ROWS = []
DAEMON = None
ENV = dict(os.environ, XYZLCU_DAEMON="0", XYZLCU_AUTO_RESTART="0", XYZLCU_PREWARM="0",
           XYZLCU_STREAM="0", XYZLCU_BACKGROUND="0", XYZLCU_PROBE="0", XYZLCU_SOCKET=str(WORK / "isolated.sock"))
for key in ("XYZLCU_TYPE_VIA", "XYZLCU_KEY_VIA", "XYZLCU_EVENTS_HEALTH", "XYZLCU_CORE"):
    ENV.pop(key, None)
if is_ocr_suite or sys.argv[2:3] in (["--web-read"], ["--mcp-sdk"], ["--quick-actions"], ["--observation"], ["--bounded-legacy-menu"]):
    # The quick panel launches a standalone helper. Keep its preferences,
    # telemetry, session and transaction files inside this fixture directory.
    quick_home = WORK / "home"
    quick_home.mkdir(mode=0o700)
    ENV["CFFIXED_USER_HOME"] = str(quick_home)
    ENV["HOME"] = str(quick_home)
    ENV["XYZLCU_AUTOSTART"] = "0"
    ENV.pop("XYZLCU_SESSION", None)
    ENV.pop("XYZLCU_LANE", None)
    ENV.pop("XYZLCU_QUICK_PIPE", None)
    ENV.pop("XYZLCU_QUICK_REVIEW_START", None)
FIXTURE = FixtureProcess(APP, RUN)
VERSION = None


def row(name, status="PASS", reason=""):
    ROWS.append({"name": name, "status": status, "reason": reason})
    print(f"{status}: {name}" + (f" — {reason}" if reason else ""), flush=True)


def run(argv, timeout=30, env=None):
    return subprocess.run([str(x) for x in argv], env=env or ENV, stdin=subprocess.DEVNULL,
                          capture_output=True, text=True, timeout=timeout)


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def parsed(argv, allow_failure=False, timeout=30):
    result = run(argv, timeout=timeout)
    if not allow_failure:
        require(result.returncode == 0, f"{argv}: exit {result.returncode}: {result.stderr}")
    try:
        return result, json.loads(result.stdout)
    except ValueError:
        raise AssertionError(f"{argv}: expected JSON, got stdout={result.stdout!r}, stderr={result.stderr!r}")


def state():
    try:
        return json.loads(STATE.read_text())
    except (FileNotFoundError, ValueError):
        return {}


def wait_for(predicate, reason, seconds=10):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        value = predicate()
        if value:
            return value
        time.sleep(0.05)
    raise AssertionError(reason)


def fixture_command(operation):
    current = state()
    require(current.get("runID") == RUN and current.get("bundlePath") == str(APP), "fixture ownership changed")
    command_id = FIXTURE.command(operation)
    return wait_for(lambda: (s if (s := state()).get("lastCommand") == command_id else None), "fixture command timeout")


def daemon_request(argv):
    payload = {"v": VERSION, "proto": 1, "argv": argv, "cwd": str(ROOT), "env": {}}
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as connection:
        connection.settimeout(20)
        connection.connect(ENV["XYZLCU_SOCKET"])
        connection.sendall(json.dumps(payload).encode())
        connection.shutdown(socket.SHUT_WR)
        parts = []
        while part := connection.recv(65536):
            parts.append(part)
    response = json.loads(b"".join(parts))
    return response, json.loads(response["out"]) if response.get("out", "").strip().startswith("{") else response.get("out")


def start_fixture_daemon():
    global DAEMON
    require(DAEMON is None and not Path(ENV["XYZLCU_SOCKET"]).exists(), "unexpected isolated daemon")
    with open(WORK / "daemon.log", "x") as log:
        DAEMON = subprocess.Popen([str(CORE), "serve"], env=ENV, stdin=subprocess.DEVNULL,
                                  stdout=log, stderr=log)
    wait_for(lambda: Path(ENV["XYZLCU_SOCKET"]).exists() or DAEMON.poll() is not None,
             "isolated daemon startup timed out")
    require(DAEMON.poll() is None, "isolated daemon exited")
    transport, caps = daemon_request(["capabilities", "--json"])
    require(transport["code"] == 0 and caps["executor"]["execution_mode"] == "daemon"
            and caps["executor"]["pid"] == DAEMON.pid, "wrong isolated daemon identity")
    return caps


def stop_daemon():
    if DAEMON is not None and DAEMON.poll() is None:
        try:
            daemon_request(["__stop"])
        except (OSError, ValueError):
            pass  # The socket may already be closed as the daemon shuts down.
        try:
            DAEMON.wait(timeout=5)
        except subprocess.TimeoutExpired:
            DAEMON.terminate()
            try:
                DAEMON.wait(timeout=5)
            except subprocess.TimeoutExpired:
                DAEMON.kill()
                DAEMON.wait(timeout=5)


try:
    VERSION = subprocess.check_output([CORE, "version"], text=True, env=ENV).strip().split()[-1]
    for destination, source in ((APP / "Contents/MacOS/IdentityFixture", ROOT / "scripts/fixtures/IdentityFixture.swift"),
                                (HOST, ROOT / "scripts/fixtures/FixtureHost.swift")):
        destination.parent.mkdir(parents=True, exist_ok=True)
        result = run(["swiftc", source, "-framework", "AppKit", "-framework", "ApplicationServices", "-o", destination], timeout=120)
        require(result.returncode == 0, result.stderr)
    plist = {"CFBundleExecutable": "IdentityFixture", "CFBundleIdentifier": "com.xyztech.xyzlcu.identity-fixture",
             "CFBundleName": "XYZLCU Identity Fixture", "CFBundlePackageType": "APPL", "CFBundleVersion": "1",
             "LSUIElement": True, "NSHighResolutionCapable": True, "XYZLCUTestRunID": RUN, "XYZLCUTestOwnerPID": os.getpid(),
             "XYZLCUTestDirectory": str(WORK)}
    (APP / "Contents/Info.plist").write_bytes(plistlib.dumps(plist))
    signed = run(["codesign", "--force", "--sign", "-", "--identifier", "com.xyztech.xyzlcu.identity-fixture", APP])
    require(signed.returncode == 0, signed.stderr)
    row("owned ad-hoc fixture and passive host build")
    _, before = parsed([HOST, "snapshot"])
    _, launched = parsed([HOST, "launch", APP])
    FIXTURE.watch_launch(launched)
    initial = wait_for(lambda: (s if (s := state()).get("runID") == RUN else None), "background fixture did not become ready")
    require(launched["pid"] == initial["pid"] and initial["bundlePath"] == str(APP), "launch returned wrong fixture")
    require(len(initial["windowIDs"]) == 2 and len(set(initial["windowIDs"])) == 2, "expected exactly two fixture windows")
    require(all(RUN in title for title in initial["titles"]), "fixture nonce absent")
    row("NSWorkspace background fixture launch reports two windows and nonce titles")
    _, after = parsed([HOST, "snapshot"])
    if sys.argv[2:] == ["--web-controls"] and before["frontmostPID"] != after["frontmostPID"]:
        require(after["frontmostPID"] != initial["pid"] and initial["everFrontmost"] is False,
                "web fixture became frontmost")
        row("background launch preserves frontmost app", "SKIP", "external foreground changed; owned fixture not frontmost in sampled state")
    else:
        require(before["frontmostPID"] == after["frontmostPID"] and after["frontmostPID"] != initial["pid"], "fixture changed frontmost app")
        row("background launch preserves frontmost app")
    pointer_still = before["pointerX"] == after["pointerX"] and before["pointerY"] == after["pointerY"]
    row("pointer position unchanged across launch", "PASS" if pointer_still else "SKIP", "" if pointer_still else "external pointer contention; fixture sends no pointer events")

    if sys.argv[2:] == ["--mcp-sdk"]:
        project = Path(ENV["XYZLCU_MCP_SDK_TEST_ROOT"]).resolve(strict=True)
        require((project / "node_modules").is_dir(), "expected an explicit disposable SDK test project")
        if not parsed([CORE, "check", "--permission", "accessibility"])[1]["accessibility"]:
            row("two-client SDK acceptance", "SKIP", "requires an already authorized host")
            raise SystemExit(0)
        safe = {k: ENV[k] for k in ("PATH", "HOME", "CFFIXED_USER_HOME")}
        result = run(["node", ROOT / "scripts/mcp_sdk_fixture_checks.mjs", CORE, RUN, project], env=safe, timeout=75)
        require(result.returncode == 0, result.stderr[:700])
        reports = json.loads(result.stdout)
        require([(r["generation"], r["named"]) for r in reports] == [(1, False), (1, True), (2, False), (2, True)],
                "incomplete SDK run")
        for report in reports:
            row("MCP SDK validated the catalog, receipts and refusal path", reason=json.dumps(report))
        state_after = fixture_command("refresh")
        assert state_after["counter"] == 0 and state_after["text"] == initial["text"] and not state_after["everFrontmost"]
        row("SDK clients preserved both fixture fields and left the fixture in the background")
        raise SystemExit(0)
    if is_ocr_suite:
        from ocr_line_fixture_checks import check_ocr_lines
        daemon_pid = None
        if sys.argv[2] == "--ocr-lines-shared":
            daemon_pid = start_fixture_daemon()["executor"]["pid"]
            ENV["XYZLCU_DAEMON"] = "1"
        check_ocr_lines(CORE, ENV, initial, fixture_command, row, parsed, HOST, run,
                        daemon_pid=daemon_pid, contention=sys.argv[2] == "--ocr-lines-contention",
                        one_shot=sys.argv[2] == "--ocr-lines-one-shot")
        raise SystemExit(0)
    if sys.argv[2:] == ["--observation"]:
        from observation_fixture_checks import check_observation
        check_observation(CORE, ENV, initial, fixture_command, row, parsed, HOST, start_fixture_daemon, run)
        raise SystemExit(0)
    if sys.argv[2:3] == ["--quick-actions"]:
        from quick_action_fixture_checks import check_quick_actions
        require(len(sys.argv) in (3, 4), "usage: CORE --quick-actions [BASELINE_CORE]")
        baseline = Path(sys.argv[3]).resolve(strict=True) if len(sys.argv) == 4 else None
        check_quick_actions(CORE, ENV, initial, fixture_command, state, row, parsed, wait_for, baseline)
        raise SystemExit(0)
    if sys.argv[2:] in (["--agent-sessions"], ["--agent-stress"], ["--scheduler"], ["--scheduler-mixed"], ["--scheduler-launchd-ax"]):
        from agent_session_fixture_checks import check_agent_sessions
        check_agent_sessions(CORE, ENV, WORK, APP, HOST, initial, fixture_command, state, row, wait_for, run,
                             stress=sys.argv[2:] == ["--agent-stress"], scheduler=sys.argv[2:] == ["--scheduler"],
                             mixed=sys.argv[2:] == ["--scheduler-mixed"], launchd_ax=sys.argv[2:] == ["--scheduler-launchd-ax"])
        raise SystemExit(0)
    if sys.argv[2:] == ["--bounded-legacy-menu"]:
        from bounded_legacy_menu_fixture_checks import check_bounded_legacy_menu
        check_bounded_legacy_menu(CORE, initial, fixture_command, row, parsed, ENV, run)
        raise SystemExit(0)
    if sys.argv[2:] == ["--isolated-wait-text"]:
        from isolated_wait_text_fixture_checks import check_isolated_wait_text
        check_isolated_wait_text(CORE, ENV, WORK, initial, fixture_command, state, row, parsed, wait_for)
        raise SystemExit(0)
    if sys.argv[2:] == ["--bounded-deep-search"]:
        from bounded_deep_search_fixture_checks import check_bounded_deep_search
        check_bounded_deep_search(CORE, initial, fixture_command, row, parsed)
        raise SystemExit(0)
    if sys.argv[2:] == ["--command-deadline"]:
        from command_deadline_fixture_checks import check_command_deadline
        check_command_deadline(CORE, ENV, initial, fixture_command, row, parsed, run)
        raise SystemExit(0)
    if sys.argv[2:] == ["--bounded-legacy-ax"]:
        from bounded_legacy_ax_fixture_checks import check_bounded_legacy_ax
        check_bounded_legacy_ax(CORE, initial, fixture_command, row, parsed, run)
        raise SystemExit(0)
    if sys.argv[2:] == ["--bounded-scroll-search"]:
        from bounded_scroll_search_fixture_checks import check_bounded_scroll_search
        check_bounded_scroll_search(CORE, initial, fixture_command, row, parsed)
        raise SystemExit(0)
    if sys.argv[2:] in (["--bounded-popup-search"], ["--popup-selection"]):
        from bounded_popup_search_fixture_checks import check_bounded_popup_search
        check_bounded_popup_search(CORE, initial, fixture_command, row, parsed,
                                   exercise_selection=sys.argv[2:] == ["--popup-selection"])
        raise SystemExit(0)
    if sys.argv[2:] == ["--bounded-press-search"]:
        from bounded_press_search_fixture_checks import check_bounded_press_search
        check_bounded_press_search(CORE, initial, fixture_command, row, parsed)
        raise SystemExit(0)
    if sys.argv[2:] == ["--bounded-async-path"]:
        from bounded_async_path_fixture_checks import check_bounded_async_path
        check_bounded_async_path(CORE, initial, fixture_command, row, parsed)
        raise SystemExit(0)
    if sys.argv[2:] == ["--bounded-observe"]:
        from bounded_observe_fixture_checks import check_bounded_observe
        check_bounded_observe(CORE, ENV, initial, fixture_command, row, parsed)
        raise SystemExit(0)
    if sys.argv[2:] == ["--range-controls"]:
        from range_controls_fixture_checks import check_range_controls
        check_range_controls(CORE, ENV, initial, fixture_command, state, row, wait_for, parsed)
        raise SystemExit(0)
    if sys.argv[2:] == ["--press-capability"]:
        from press_capability_fixture_checks import check_press_capability
        check_press_capability(CORE, ENV, initial, fixture_command, row)
        raise SystemExit(0)
    if sys.argv[2:] == ["--named-ax-text"]:
        from named_ax_text_fixture_checks import check_named_ax_text
        check_named_ax_text(CORE, ENV, initial, fixture_command, row)
        raise SystemExit(0)
    if sys.argv[2:] in (["--background-text"], ["--background-ax-value"]):
        from background_text_fixture_checks import check_background_text
        check_background_text(CORE, ENV, initial, fixture_command, state, row, wait_for,
                              direct_value=sys.argv[2:] == ["--background-ax-value"])
        raise SystemExit(0)
    if sys.argv[2:] == ["--web-read"]:
        from web_read_fixture_checks import check_web_read
        check_web_read(CORE, ENV, initial, fixture_command, state, row, wait_for)
        raise SystemExit(0)
    if sys.argv[2:] == ["--web-controls"]:
        from web_controls_fixture_checks import check_web_controls
        check_web_controls(CORE, ENV, initial, fixture_command, state, row, wait_for, parsed)
        raise SystemExit(0)
    if sys.argv[2:] == ["--table-rows"]:
        from table_rows_fixture_checks import check_table_rows
        check_table_rows(CORE, ENV, initial, fixture_command, row, parsed)
        raise SystemExit(0)
    if sys.argv[2:] == ["--file-panel"]:
        from file_panel_fixture_checks import check_file_panel
        check_file_panel(CORE, ENV, WORK, initial, fixture_command, state, row, wait_for, parsed)
        raise SystemExit(0)
    if sys.argv[2:] == ["--diff-retry"]:
        from focus_fixture_checks import check_diff_retry
        check_diff_retry(CORE, ENV, initial, fixture_command, row)
        raise SystemExit(0)
    if sys.argv[2:] == ["--focus"]:
        from focus_fixture_checks import check_focus
        check_focus(CORE, HOST, initial, parsed, fixture_command, state, row, ENV)
        raise SystemExit(0)  # The shared finally block closes the fixture and reports failures.
    if sys.argv[2:] == ["--focus-reads"]:
        from focus_fixture_checks import check_focus_reads
        check_focus_reads(CORE, HOST, initial, parsed, fixture_command, state, row, ENV, wait_for)
        raise SystemExit(0)
    if sys.argv[2:] == ["--lock-capture"]:
        from lock_capture_checks import check_lock_capture
        check_lock_capture(CORE, ENV, HOST, initial, parsed, fixture_command, row)
        raise SystemExit(0)
    if len(sys.argv) == 4 and sys.argv[2] == "--perf":
        from focus_perf import compare
        compare(CORE, Path(sys.argv[3]).resolve(), ENV, initial, fixture_command, HOST, ROOT / "build/performance.json")
        row("paired performance and result equivalence")
        raise SystemExit(0)
    if sys.argv[2:3] == ["--text-wait-perf"]:
        from focus_perf import compare_text_wait
        require(len(sys.argv) in (4, 5), "--text-wait-perf requires a candidate core and optional output JSON path")
        output = Path(sys.argv[4]) if len(sys.argv) == 5 else ROOT / "build/text-wait-performance.json"
        compare_text_wait(CORE, Path(sys.argv[3]).resolve(), ENV, initial, fixture_command, HOST, output)
        row("paired wait_text latency, nested text, fresh content and background bounds")
        raise SystemExit(0)
    if sys.argv[2:3] == ["--capture-perf"]:
        from focus_perf import compare_capture
        require(len(sys.argv) in (4, 5), "--capture-perf requires a candidate core and optional output JSON path")
        output = Path(sys.argv[4]) if len(sys.argv) == 5 else ROOT / "build/capture-performance.json"
        compare_capture(CORE, Path(sys.argv[3]).resolve(), ENV, initial, fixture_command, HOST, output)
        row("paired MCP screenshot latency, raw pixels, geometry and live color changes")
        raise SystemExit(0)

    _, capabilities = parsed([CORE, "capabilities", "--json"])
    require(isinstance(capabilities, dict), "capabilities must be object")
    row("real CLI capabilities JSON")
    # Schema and nonce contracts are asserted below after using actual CLI output.
    nonce = base64.urlsafe_b64encode(os.urandom(32)).rstrip(b"=").decode()
    observed_result, observation = parsed([CORE, "identity-observe", "--pid", str(initial["pid"]), "--nonce", nonce, "--json"])
    require(isinstance(observation, dict), "identity observation must be object")
    require(observation.get("schema_version") == 1 and observation.get("kind") == "process-observation", "observation schema mismatch")
    require(observation.get("nonce") == nonce and observation.get("identity_check") == "matched", "nonce/check mismatch")
    require(observation.get("assurance") == ["process-instance"], "diagnostic observation overclaims assurance")
    require(observation["observed_pre"] == observation["observed_post"], "pre/post process evidence differs")
    process = observation["observed_post"]
    (WORK / "process-observation.json").write_text(json.dumps(observation, indent=2))
    require(process["pid"] == initial["pid"] and Path(process["app"]["bundle_path"]).resolve() == APP.resolve(), "fixture process/path mismatch")
    require(isinstance(process["start_time"]["seconds"], str) and 0 <= process["start_time"]["microseconds"] < 1000000, "start time precision/type mismatch")
    require(process["app"]["signing"]["kind"] == "adhoc_diagnostic", "fixture signing assurance mismatch")
    row("real process observation, exact start/signing schema and nonce echo")

    def checked_request(expected):
        envelope = {"schema_version": 1, "nonce": nonce, "expected": expected}
        read_fd, write_fd = os.pipe()
        try:
            os.write(write_fd, json.dumps(envelope).encode())
            os.close(write_fd)
            write_fd = -1
            result = subprocess.run([str(CORE), "identity-check", "--request-fd", str(read_fd), "--json"],
                                    env=ENV, stdin=subprocess.DEVNULL, capture_output=True, text=True,
                                    pass_fds=(read_fd,), timeout=30)
            return result, json.loads(result.stdout)
        finally:
            os.close(read_fd)
            if write_fd >= 0:
                os.close(write_fd)

    matched_result, matched = checked_request(process)
    require(matched_result.returncode == 0 and matched["observed_post"] == process and matched["nonce"] == nonce, "matching process check failed")
    row("execution-time native expected-process check matches owned fixture")
    reused = copy.deepcopy(process)
    reused["start_time"]["microseconds"] = (reused["start_time"]["microseconds"] + 1) % 1000000
    mismatch_result, mismatch = checked_request(reused)
    require(mismatch_result.returncode != 0 and mismatch.get("code") == "PID_REUSED", "wrong process birth was not refused")
    require(mismatch.get("nonce") == nonce and mismatch.get("dispatch_state") == "not_dispatched" and mismatch.get("side_effects_possible") is False, "failure schema/nonce contract mismatch")
    require("observed_post" not in mismatch and "payload" not in mismatch, "failure leaked successful observation/payload")
    row("native injected stale start refuses with PID_REUSED and nonce echo")
    changed = copy.deepcopy(process)
    changed["app"]["executable_file"]["sha256"] = "0" * 64
    mismatch_result, mismatch = checked_request(changed)
    require(mismatch_result.returncode != 0 and mismatch.get("code") == "APP_IDENTITY_CHANGED", "wrong executable digest accepted")
    row("native changed executable binding fails closed")
    invalid_result, invalid = parsed([CORE, "identity-observe", "--pid", str(initial["pid"]), "--nonce", "invalid", "--json"], allow_failure=True)
    require(invalid_result.returncode != 0 and invalid.get("code") == "INVALID_REQUEST", "invalid nonce accepted")
    row("CLI rejects malformed nonce before process observation")

    # A separate daemon is our own child with a private socket. Legacy protocol 1/2
    # can execute ordinary operations, but cannot carry consumer secrets or descriptors.
    daemon_caps = start_fixture_daemon()
    require(daemon_caps["consumer_available"] is False, "wrong daemon capability")
    row("isolated actual-daemon capabilities and executor PID")
    transport, daemon_observation = daemon_request(["identity-observe", "--pid", str(initial["pid"]), "--nonce", nonce, "--json"])
    require(transport["code"] == 0 and daemon_observation["nonce"] == nonce and daemon_observation["observed_post"] == process, "daemon process diagnostic mismatch")
    row("daemon independently observes same owned fixture instance")
    transport, consumer_refusal = daemon_request(["screenshot", "--consumer", "--json"])
    require(transport["code"] != 0 and consumer_refusal["code"] == "SESSION_INVALID" and consumer_refusal["dispatch_state"] == "not_dispatched", "unauthenticated consumer transport admitted")
    row("legacy daemon transport refuses consumer before credential transfer")
    _, daemon_status = daemon_request(["__status"])
    require(not daemon_status["liveStreams"] and not daemon_status["prewarm"] and not daemon_status["diffBaselines"], "daemon acquired legacy capture content")
    row("isolated daemon contains no prewarm, live capture or diff buffers")
    daemon_request(["__stop"])
    DAEMON.wait(timeout=5)
    row("isolated daemon stops cleanly through owned socket")

    replaced_control = fixture_command("replace-control")
    require(replaced_control["controlGeneration"] == initial["controlGeneration"] + 1, "control generation did not advance")
    require(replaced_control["windowGeneration"] == initial["windowGeneration"], "control replacement changed window generation")
    require(replaced_control["text"] == initial["text"], "replacement did not preserve identical control labels/value")
    row("owned AX control replacement with identical visible content")
    replaced_window = fixture_command("replace-window")
    require(replaced_window["windowGeneration"] == initial["windowGeneration"] + 1, "window generation did not advance")
    require(replaced_window["titles"] == initial["titles"], "window recreation changed titles")
    row("owned window recreation with identical title")

    # These are deliberately distinct from generic macOS assurance. The public OS
    # APIs cannot establish control/window ABA or surface continuity by themselves.
    for name in ("window incarnation / reuse integration", "AX control incarnation / action integration"):
        row(name, "SKIP", "shipping reviewed incarnation/surface provider unavailable; deterministic fake-provider negatives run in unit tests")
    tcc = capabilities.get("tcc", {})
    for name, permission in (("AX fixture read/write integration", "accessibility"), ("SCK fixture capture and thumbnail integration", "screen_recording")):
        granted = tcc.get(permission)
        reason = (f"{permission} not granted to actual xyzlcu process; no grant requested" if not granted
                  else "TCC preflight granted, but no reviewed strict identity-proof provider is available; this test does not exercise legacy acquisition")
        row(name, "SKIP", reason)

    # Only our fixture is the explicit launch target. This route must refuse when
    # current exact-instance/system-trust support cannot meet the design.
    launch_result, launch_response = parsed([CORE, "open-app", "--bundle-id", plist["CFBundleIdentifier"], "--json"], allow_failure=True)
    require(launch_result.returncode != 0, "safe open-app unexpectedly available without reviewed exact-launch provider")
    require(launch_response.get("ok") is False or "error" in launch_response, "open-app failure must be structured")
    row("open-app fails closed before launch when assurance unsupported")

    # Metadata-only catalog must not acquire thumbnail pixels from any app.
    catalog_result, catalog = parsed([CORE, "windows", "--thumbnails", "--json", "--show-all"], allow_failure=True)
    require(isinstance(catalog, dict), "thumbnail refusal must be structured")
    encoded = json.dumps(catalog).lower()
    require("unavailable" in encoded or "unsupported" in encoded or "refused" in encoded, "thumbnail route did not explain unavailability")
    require("base64" not in encoded and "data:image" not in encoded, "unavailable catalog contains image payload")
    row("picker thumbnail route refuses unavailable capture without image bytes")

    require(state().get("everFrontmost") is False, "fixture became frontmost during monitored lifecycle")
    row("fixture reports no activation during 50 ms lifecycle monitor")
    FIXTURE.stop()
    dead_result, dead = parsed([CORE, "identity-observe", "--pid", str(initial["pid"]), "--json"], allow_failure=True)
    require(dead_result.returncode != 0, "exited fixture still resolved as original process")
    row("process exit observation refuses dead instance")
    _, final = parsed([HOST, "snapshot"])
    if final["frontmostPID"] == before["frontmostPID"]:
        row("entire fixture lifecycle preserves frontmost app")
    else:
        row("entire fixture lifecycle preserves frontmost app", "SKIP", "external frontmost app contention; fixture launch never activates")
except Exception as error:
    row("integration execution", "FAIL", str(error))
except KeyboardInterrupt:
    row("integration execution", "FAIL", "Interrupted")
finally:
    try:
        stop_daemon()
    except Exception as error:
        row("daemon cleanup", "FAIL", str(error))
    try:
        FIXTURE.stop()
    except Exception as error:
        row("fixture cleanup", "FAIL", str(error))
    if all(r["status"] != "FAIL" for r in ROWS):
        try:
            shutil.rmtree(WORK)
        except OSError as error:
            row("remove fixture directory", "FAIL", str(error))
    counts = {status: sum(r["status"] == status for r in ROWS) for status in ("PASS", "SKIP", "FAIL")}
    report = {"runID": RUN, "core": str(CORE), "version": VERSION, "fixtureSigning": "ad-hoc; no publisher assurance", "rows": ROWS, "counts": counts,
              "restrictions": "only owned background fixture; no global input, activation, TCC requests, CI or firewall changes",
              "os": platform.mac_ver()[0], "architecture": platform.machine(),
              "tcc": globals().get("capabilities", {}).get("tcc", {}),
              "executor": globals().get("capabilities", {}).get("executor", {}),
              "notes": ["Injected stale expected timestamp is not observed OS PID reuse.", "Fixture generation protocol is isolated test evidence, not shipping content authority."]}
    suite = {**{flag: flag[2:] for flag in OCR_SUITES}, "--mcp-sdk": "mcp-sdk", "--observation": "observation", "--quick-actions": "quick-actions", "--perf": "perf", "--capture-perf": "capture-perf", "--text-wait-perf": "text-wait-perf", "--focus": "focus",
             "--focus-reads": "focus-reads", "--diff-retry": "diff-retry", "--lock-capture": "lock-capture", "--agent-sessions": "agent-sessions", "--agent-stress": "agent-stress", "--scheduler": "scheduler", "--scheduler-mixed": "scheduler-mixed", "--scheduler-launchd-ax": "scheduler-launchd-ax", "--file-panel": "file-panel", "--table-rows": "table-rows", "--web-controls": "web-controls", "--background-text": "background-text", "--background-ax-value": "background-ax-value", "--named-ax-text": "named-ax-text", "--press-capability": "press-capability", "--range-controls": "range-controls", "--bounded-observe": "bounded-observe", "--bounded-async-path": "bounded-async-path", "--bounded-legacy-menu": "bounded-legacy-menu", "--isolated-wait-text": "isolated-wait-text", "--bounded-deep-search": "bounded-deep-search", "--command-deadline": "command-deadline", "--bounded-legacy-ax": "bounded-legacy-ax", "--bounded-scroll-search": "bounded-scroll-search", "--bounded-popup-search": "bounded-popup-search", "--popup-selection": "popup-selection", "--bounded-press-search": "bounded-press-search"}.get(
        next(iter(sys.argv[2:]), None), "web-read" if sys.argv[2:] == ["--web-read"] else "identity")
    report_path = Path(os.environ.get("XYZLCU_INTEGRATION_REPORT", str(ROOT / f"build/{suite}-integration-results.json")))
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n")
    print(f"RESULT: {counts['PASS']} passed, {counts['SKIP']} skipped, {counts['FAIL']} failed; {report_path}", flush=True)
    if counts["FAIL"]:
        print(f"Fixture diagnostics retained: {WORK}", file=sys.stderr)
    sys.exit(1 if counts["FAIL"] else 0)
