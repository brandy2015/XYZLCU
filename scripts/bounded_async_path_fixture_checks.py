"""Refuse an over-width async path before worker dispatch."""
def check_bounded_async_path(core, fixture, command, row, parsed):
    _, binding = parsed([core, "focus", "start", "--window-id",
                         str(fixture["windowIDs"][0]), "--no-border"])
    assert binding["available"], binding
    try:
        _, before = parsed([core, "worker-status"])
        counter = command("refresh")["counter"]
        command("populate-oversized-async-path")
        result, denied = parsed([core, "press", "--role", "AXButton", "--title",
                                 "Fixture counter", "--async"], allow_failure=True)
        assert result.returncode != 0 and "path search budget exhausted" in denied.get("error", ""), denied
        _, after = parsed([core, "worker-status"])
        assert before.get("available") == after.get("available") and before.get("taskId") == after.get("taskId"), (before,after)
        assert command("refresh")["counter"] == counter
        row("1100-button native view refuses over-budget async path before receipt or action")
    finally:
        parsed([core, "focus", "stop"], allow_failure=True)
