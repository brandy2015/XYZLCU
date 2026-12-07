"""Exercise cooperative expiry on an owned focused native fixture."""
import json
import time


def check_command_deadline(core, env, fixture, command, row, parsed, run):
    _, binding = parsed([core, "focus", "start", "--window-id",
                         str(fixture["windowIDs"][0]), "--no-border"])
    assert binding["available"], binding
    try:
        initial = command("refresh")
        started = time.monotonic()
        result = run([core, "wait", "--role", "AXButton", "--title",
                      "Never-present deadline fixture button", "--timeout", "10"],
                     env=dict(env, XYZLCU_COMMAND_TIMEOUT_MS="250"))
        payload = json.loads(result.stdout)
        assert result.returncode == 75 and payload["code"] == "COMMAND_DEADLINE_EXPIRED", (result, payload)
        assert time.monotonic() - started < 3, result
        assert payload["globalEventsPosted"] == 0, payload
        current = command("refresh")
        assert current["counter"] == initial["counter"] and not current["everFrontmost"], current
        row("focused wait expires without target mutation or posted events")
        _, status = parsed([core, "focus", "status"])
        assert status["available"] and status["windowId"] == binding["windowId"], status
        _, pressed = parsed([core, "press", "--role", "AXButton", "--title", "Fixture counter"])
        actual = command("refresh")
        assert actual["counter"] == initial["counter"] + 1 and not actual["everFrontmost"], (pressed, actual)
        row("next focused command keeps binding and invokes counter exactly once")
    finally:
        parsed([core, "focus", "stop"], allow_failure=True)
