"""Validate conservative search refusals on an owned native fixture only."""
def check_bounded_press_search(core, fixture, command, row, parsed):
    _, binding = parsed([core, "focus", "start", "--window-id",
                         str(fixture["windowIDs"][0]), "--no-border"])
    assert binding["available"], binding
    base = [core, "press", "--role", "AXButton", "--title", "Fixture counter"]
    try:
        count = command("refresh")["counter"]
        for limit in ["1", "12001"]:
            result, denied = parsed(base + ["--max-nodes", limit], allow_failure=True)
            assert result.returncode != 0 and "budget" in denied.get("error", ""), denied
        result, denied = parsed(base + ["--max-nodes", "1", "--list"], allow_failure=True)
        assert result.returncode != 0 and "budget" in denied.get("error", ""), denied
        assert command("refresh")["counter"] == count
        row("insufficient/invalid scoped search budgets reject before action or partial list")
        _, listed = parsed(base + ["--list"])
        assert listed["count"] == 1, listed
        assert command("refresh")["counter"] == count
        row("complete ordinary scoped list returns one candidate without action")
        _, pressed = parsed(base)
        assert pressed["route"] == "ax-press", pressed
        assert command("refresh")["counter"] == count + 1
        row("ordinary scoped press preserves ordinal selection and exact fixture effect")
        _, before = parsed([core, "worker-status"])
        command("populate-oversized-press-search")
        for extra in ([], ["--list"], ["--async"]):
            result, denied = parsed(base + extra, allow_failure=True)
            assert result.returncode != 0 and "Scoped press search budget exhausted" in denied.get("error", ""), denied
        _, after = parsed([core, "worker-status"])
        assert before.get("available") == after.get("available") and before.get("taskId") == after.get("taskId"), (before, after)
        actual = command("refresh")
        assert actual["counter"] == count + 1 and not actual["everFrontmost"], actual
        row("2100-button native view refuses sync, async and list without a new receipt or effect")
    finally:
        parsed([core, "focus", "stop"], allow_failure=True)
