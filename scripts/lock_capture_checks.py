"""Exercise the legacy window lock with the executor's current grants."""
import json
from pathlib import Path

from focus_perf import Client


def check_lock_capture(core, env, host, fixture, parsed, fixture_command, row):
    window = fixture["windowIDs"][0]
    pid = fixture["pid"]
    client = Client(core, env)

    def cli(*args):
        return parsed([core, *args])[1]

    def manual_guidance(permission):
        status = cli("check", "--permission", permission)
        hint = status["settingsGuidance"][permission]
        assert status["requestCommands"] == {} and status["requestedPermissions"] == [], status
        assert status["responsibleProcessInfo"]["name"] in hint and f"check --permission {permission}" in hint, hint
        assert "系统设置" in hint and "xyzlcu request" not in hint, hint
        return hint

    try:
        expected_ids = set(fixture["windowIDs"])
        for selector, value in (("pid", pid), ("app", fixture["bundleID"])):
            listed = cli("windows", "--" + selector, str(value))
            remote = client.call("windows", {selector: value})[0]
            for windows in (listed, remote):
                assert {w["pid"] for w in windows} == {pid}
                assert {w["id"] for w in windows} == expected_ids
        for windows in (cli("windows", "--all", "--pid", str(pid)),
                        client.call("windows", {"all": True, "pid": pid})[0]):
            assert {w["pid"] for w in windows} == {pid}
            assert expected_ids <= {w["id"] for w in windows}
        assert cli("windows", "--pid", "2147483647") == []
        assert client.call("windows", {"pid": 2147483647})[0] == []
        row("CLI and MCP list only the selected app's windows by PID or bundle ID")

        access = cli("check", "--permission", "accessibility")["accessibility"]
        screen = cli("check", "--permission", "screen-recording")["screenRecording"]
        original = parsed([host, "snapshot"])[1]
        locked = cli("lock", "--pid", str(pid), "--window-id", str(window))
        assert locked["locked"] and locked["strict"] and locked["windowId"] == window, locked
        assert locked["axWindow"] is access, locked
        row("CLI locks the selected fixture window", reason=f"accessibility={access}, axWindow={locked['axWindow']}")
        cli("unlock")

        locked = client.call("lock", {"pid": pid, "window_id": window})[0]
        assert locked["locked"] and locked["strict"] and locked["windowId"] == window, locked
        assert locked["axWindow"] is access and cli("lock", "--status")["windowId"] == window, locked
        row("MCP locks the same window and reports AX availability")
        if screen:
            parts = client.parts("screenshot", {})[0]
            meta = json.loads(parts[-1]["text"])
            assert meta["windowId"] == window and meta["pid"] == pid and meta["route"] == "sck-window", meta
            assert any(part["type"] == "image" and part["data"] for part in parts)
            row("MCP captures the locked window using the real Screen Recording grant")
        else:
            path = Path(env["XYZLCU_SOCKET"]).parent / "denied.png"
            proc, result = parsed([core, "screenshot", "--out", path], allow_failure=True)
            assert proc.returncode and result["hint"] == manual_guidance("screen-recording") and not path.exists(), result
            row("capture reports missing Screen Recording permission and writes no image")
        if not access:
            hint = manual_guidance("accessibility")
            for command in (["set-text", "--via", "ax", "--role", "AXTextField", "denied"],
                            ["observe"], ["find", "--role", "AXTextField"], ["ax", "--compact"]):
                proc, result = parsed([core, *command], allow_failure=True)
                assert proc.returncode and result["hint"] == hint, (command, result)
            assert fixture_command("refresh")["text"] == fixture["text"]
            row("AX reads and edits refuse, and both fixture fields retain their original text")
        final = parsed([host, "snapshot"])[1]
        assert all(original[key] == final[key] for key in ("frontmostPID", "pointerX", "pointerY"))
        assert not fixture_command("refresh")["everFrontmost"]
        row("recorded pointer and foreground remain unchanged")
    finally:
        try:
            cli("unlock")
        finally:
            client.close()
