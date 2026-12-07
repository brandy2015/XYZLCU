"""Native range control fixture acceptance; no pointer events."""
import json
from pathlib import Path
import shutil
import subprocess
import uuid
def check_range_controls(core, env, fixture, command, state, row, wait_for, parsed):
    command("populate-range")
    _, binding = parsed([core, "focus", "start", "--window-id", str(fixture["windowIDs"][0]), "--no-border"])
    assert binding["available"]
    try:
        base = [core, "range-control", "--range-id", "xyzlcu-fixture-slider-0"]
        _, initial = parsed(base)
        assert initial["minimum"] == 0 and initial["maximum"] == 100 and initial["value"] == 25 and initial["writable"], initial
        row("native slider exact range inspection")
        for args in (["--expected-value", "24", "--set-value", "60"],
                     ["--expected-value", "25", "--set-value", "101"],
                     ["--expected-value", "25", "--set-value", "nan"],
                     ["--set-value", "60"]):
            result, denied = parsed(base + args, allow_failure=True)
            assert result.returncode != 0, denied
        result, denied = parsed([core, "range-control", "--range-id", "xyzlcu-fixture-disabled-slider",
                                 "--expected-value", "10", "--set-value", "60"], allow_failure=True)
        assert result.returncode != 0, denied
        assert command("refresh")["sliderValues"] == [25,25,10]
        row("stale expected value, malformed values, out-of-range and disabled controls refused")
        _, change = parsed(base + ["--expected-value", "25", "--set-value", "75"])
        assert change["verified"] and change["changed"] and change["value"] == 75 and not change["businessVerified"], change
        actual = command("refresh")
        assert actual["sliderValues"] == [75,25,10], actual
        row("semantic slider movement independently confirmed by native AppKit state", reason=f"callbacks={actual['sliderCallbacks']}")
        _, noop = parsed(base + ["--expected-value", "75", "--set-value", "75"])
        assert not noop["changed"] and noop["action"] == "none"
        assert command("refresh")["sliderCallbacks"] == actual["sliderCallbacks"]
        row("same value is a no-op without new callback")
        result, denied = parsed([core, "range-control", "--range-id", "xyzlcu-fixture-slider-1",
                                 "--expected-value", "25", "--set-value", "60"], allow_failure=True)
        assert result.returncode != 0, denied
        assert command("refresh")["sliderValues"] == [75,25,10]
        assert not command("refresh")["everFrontmost"]
        row("foreign window slider refused; target remained background")
    finally:
        parsed([core, "focus", "stop"], allow_failure=True)


    name = "qa-range-" + uuid.uuid4().hex[:12]
    directory = Path.home() / ".xyzlcu" / "sessions" / name
    named = {k: v for k, v in env.items() if k not in ("XYZLCU_SOCKET", "XYZLCU_SESSION")}
    named["XYZLCU_SESSION"] = name

    def cli(*args):
        result = subprocess.run([str(core), *args], env=named, capture_output=True, text=True, timeout=15)
        assert result.returncode == 0, (args, result.stdout, result.stderr)
        return json.loads(result.stdout)

    def mcp(args, error=False):
        request = {"jsonrpc": "2.0", "id": 1, "method": "tools/call",
                   "params": {"name": "range_control", "arguments": args}}
        result = subprocess.run([str(core), "mcp"], env=named, input=json.dumps(request)+"\n",
                                capture_output=True, text=True, timeout=15, check=True)
        response = json.loads(result.stdout)["result"]
        assert response["isError"] == error, response
        if not error:
            return json.JSONDecoder().raw_decode(response["content"][0]["text"].lstrip())[0]

    assert not directory.exists()
    try:
        binding = cli("focus", "start", "--window-id", str(fixture["windowIDs"][1]), "--no-border")
        assert binding["available"] and binding["agentSession"] == name, binding
        params = {"range_id": "xyzlcu-fixture-slider-1"}
        initial = mcp(params)
        assert initial["value"] == 25 and initial["minimum"] == 0 and initial["maximum"] == 100
        before = command("refresh")
        for invalid in (params | {"expected_value": True, "set_value": 50},
                        params | {"expected_value": 25}, params | {"unknown": True},
                        params | {"expected_value": 25, "set_value": -1}):
            mcp(invalid, error=True)
        assert command("refresh")["sliderValues"] == before["sliderValues"]
        row("named MCP invalid and boolean values refuse without mutation")
        changed = mcp(params | {"expected_value": 25, "set_value": 50})
        actual = command("refresh")
        assert changed["verified"] and changed["changed"] and changed["value"] == 50
        assert actual["sliderValues"] == [75,50,10] and actual["sliderCallbacks"] == before["sliderCallbacks"] + 1, actual
        assert not actual["everFrontmost"]
        row("named MCP slider movement independently verified in second window")
    finally:
        cli("focus", "stop")
        if directory.is_dir() and not directory.is_symlink() and not (directory / "lock.json").exists():
            shutil.rmtree(directory)
