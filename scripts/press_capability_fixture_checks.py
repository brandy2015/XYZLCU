"""Owned native controls: capability evidence and fail-closed named dispatch."""
import json
import subprocess
import time
import uuid


def check_press_capability(core, env, fixture, command, row):
    named = {k: v for k, v in env.items() if k not in ("XYZLCU_SOCKET", "XYZLCU_SESSION")}
    named["XYZLCU_SESSION"] = "qa-press-" + uuid.uuid4().hex[:10]

    def cli(*args, success=True):
        result = subprocess.run([str(core), *args], env=named, capture_output=True,
                                text=True, timeout=30)
        receipt = json.loads(result.stdout)
        assert (result.returncode == 0) == success, receipt
        return receipt

    binding = cli("focus", "start", "--window-id", str(fixture["windowIDs"][0]), "--no-border")
    assert binding["available"], binding
    enabled = ["--role", "AXButton", "--title", "Fixture counter"]
    disabled = ["--role", "AXButton", "--title", "Fixture disabled action"]
    try:
        baseline = command("populate-press-capability")["counter"]
        listed = cli("press", *enabled, "--list")
        assert listed["count"] == 1 and listed["candidates"][0]["index"] == 1, listed
        cap = listed["candidates"][0]["pressCapability"]
        assert cap["pointInTime"] and cap["canAttemptPress"] and cap["actionState"] == "advertised", cap
        assert cap["enabledState"] == "enabled" and "AXPress" in cap["advertisedActions"], cap
        assert cap["actionStatus"] == cap["enabledStatus"] == 0, cap
        assert command("refresh")["counter"] == baseline
        row("enabled native button advertises exact capability; listing has no effect")
        listed = cli("press", *disabled, "--list")
        assert listed["count"] == 1 and listed["candidates"][0]["index"] == 1, listed
        cap = listed["candidates"][0]["pressCapability"]
        assert cap["enabledState"] == "disabled" and not cap["canAttemptPress"], cap
        row("disabled native button remains in ordinal list but cannot be pressed")
        before = cli("worker-status")
        for extra in ([], ["--async"]):
            denial = cli("press", *disabled, *extra, success=False)
            assert denial["code"] == "FOCUS_SCOPE_REFUSED" and "enabled=disabled" in denial.get("hint",""), denial
            assert denial["globalEventsCreated"] == denial["globalEventsPosted"] == 0, denial
        after = cli("worker-status")
        assert before.get("available") == after.get("available") and before.get("taskId") == after.get("taskId")
        assert command("refresh")["counter"] == baseline
        row("disabled sync and async requests refuse before action or worker creation")
        pressed = cli("press", *enabled)
        assert pressed["route"] == "ax-press", pressed
        assert command("refresh")["counter"] == baseline + 1
        row("enabled scoped press retains its exact native effect")
        pending = cli("press", *enabled, "--async")
        assert pending["route"] == "ax-press-async", pending
        deadline = time.monotonic() + 10
        done = {}
        while time.monotonic() < deadline:
            done = cli("worker-status", pending["taskId"])
            if done.get("terminal"):
                break
            time.sleep(0.05)
        assert done.get("terminal") and done.get("phase") == "axReturned", done
        actual = command("refresh")
        assert actual["counter"] == baseline + 2 and not actual["everFrontmost"], actual
        row("named asynchronous worker revalidates and applies exactly one native action")
    finally:
        cli("focus", "stop")
