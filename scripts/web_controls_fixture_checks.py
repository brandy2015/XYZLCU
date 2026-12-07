"""Owned local WKWebView acceptance; fixture-only DOM readback, no global input."""
import json
from pathlib import Path
import shutil
import subprocess
import uuid


def check_web_controls(core, env, fixture, command, state, row, wait_for, parsed):
    command("populate-web")

    def refresh():
        serial = state().get("webRefreshSerial", 0)
        command("refresh-web")
        return wait_for(lambda: (s if (s := state()).get("webRefreshSerial", 0) > serial else None),
                        "independent fixture DOM refresh", seconds=5)

    _, binding = parsed([core, "focus", "start", "--window-id", str(fixture["windowIDs"][0]), "--no-border"])
    assert binding["available"], binding
    try:
        # Wait for the local script to load. Early evaluation may return nil.
        def ready():
            command("refresh-web")
            return state().get("webSelection") == "Monthly"
        wait_for(ready, "local WKWebView fixture ready", seconds=10)
        def ax_ready():
            result = subprocess.run([str(core), "ax", "--depth", "20"], env=env,
                                    capture_output=True, text=True, timeout=10)
            return result.returncode == 0 and 'AXButton title="Plan: Monthly"' in result.stdout
        wait_for(ax_ready, "local AX document and trigger ready", seconds=10)
        row("owned WebKit document loaded in background")
        _, press = parsed([core, "press", "--role", "AXButton", "--title", "Plan: Monthly"])
        assert refresh()["webToggleCount"] == 1
        row("existing scoped AXPress opens local custom web group")
        choice = [core, "web-choice", "--web-group", "Plan options", "--before-title", "Plan: Monthly", "--after-title", "Plan: Annual", "--item"]
        for item in ["Unavailable", "Not present"]:
            result, denied = parsed(choice + [item], allow_failure=True)
            assert result.returncode != 0 and denied["code"] == "FOCUS_SCOPE_REFUSED", denied
        before = refresh()
        assert before["webSelectionCount"] == before["webDecoyCount"] == 0, before
        row("disabled and missing group choices refuse without DOM mutation")
        _, selected = parsed(choice + ["Annual"])
        assert selected["verified"] and selected["groupClosed"] and not selected["businessVerified"], selected
        actual = refresh()
        assert actual["webSelectionCount"] == 1 and actual["webDecoyCount"] == 0, actual
        assert actual["webSelection"] == "Annual" and not actual["everFrontmost"]
        row("exact scoped choice ignores duplicate outside group and independently verifies DOM effect")
        result, denied = parsed(choice + ["Annual"], allow_failure=True)
        assert result.returncode != 0, denied
        assert refresh()["webSelectionCount"] == 1
        row("closed group or stale marker refuses replay")
        _, switched = parsed([core, "focus", "switch", "--window-id", str(fixture["windowIDs"][1])])
        assert switched["available"], switched
        result, denied = parsed(choice + ["Annual"], allow_failure=True)
        assert result.returncode != 0 and refresh()["webSelectionCount"] == 1, denied
        row("different document cannot select original web group")
    finally:
        parsed([core, "focus", "stop"], allow_failure=True)

    name = "qa-web-" + uuid.uuid4().hex[:12]
    directory = Path.home() / ".xyzlcu" / "sessions" / name
    named = {k: v for k, v in env.items() if k not in ("XYZLCU_SOCKET", "XYZLCU_SESSION")}
    named["XYZLCU_SESSION"] = name
    def cli(*args):
        result = subprocess.run([str(core), *args], env=named, capture_output=True, text=True, timeout=15)
        assert result.returncode == 0, (args, result.stdout, result.stderr)
        return json.loads(result.stdout)
    def mcp(args, error=False):
        request = {"jsonrpc": "2.0", "id": 1, "method": "tools/call",
                   "params": {"name": "web_choice", "arguments": args}}
        result = subprocess.run([str(core), "mcp"], env=named, input=json.dumps(request)+"\n",
                                capture_output=True, text=True, timeout=15, check=True)
        response = json.loads(result.stdout)["result"]
        assert response["isError"] == error, response
        if not error:
            return json.JSONDecoder().raw_decode(response["content"][0]["text"].lstrip())[0]
    assert not directory.exists()
    try:
        bind = cli("focus", "start", "--window-id", str(fixture["windowIDs"][0]), "--no-border")
        assert bind["available"] and bind["agentSession"] == name, bind
        cli("press", "--role", "AXButton", "--title", "Plan: Annual")
        assert refresh()["webToggleCount"] == 2
        params = {"group": "Plan options", "item": "Monthly", "before_title": "Plan: Annual", "after_title": "Plan: Monthly"}
        for invalid in (params | {"unknown": True}, params | {"item": True}, params | {"after_title": "Plan: Annual"}):
            mcp(invalid, error=True)
        assert refresh()["webSelectionCount"] == 1
        row("named MCP rejects malformed or non-changing expected state")
        selected = mcp(params)
        assert selected["verified"] and selected["groupClosed"] and not selected["businessVerified"], selected
        actual = refresh()
        assert actual["webSelection"] == "Monthly" and actual["webSelectionCount"] == 2 and actual["webDecoyCount"] == 0, actual
        assert not actual["everFrontmost"]
        row("named MCP choice succeeds with independent DOM readback and zero decoy clicks")
    finally:
        cli("focus", "stop")
        if directory.is_dir() and not directory.is_symlink() and not (directory / "lock.json").exists():
            shutil.rmtree(directory)
