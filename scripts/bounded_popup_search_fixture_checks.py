"""Check popup discovery refusals and no-op on an owned AppKit fixture."""
def check_bounded_popup_search(core, fixture, command, row, parsed, exercise_selection=False):
    _, binding = parsed([core, "focus", "start", "--window-id",
                         str(fixture["windowIDs"][0]), "--no-border"])
    assert binding["available"], binding
    try:
        initial = command("populate-popup")
        assert initial["popupValue"] == "Monthly", initial
        base = [core, "select", "--popup", "Fixture popup", "--item", "Monthly"]
        _, before = parsed([core, "worker-status"])
        for limit in ("1", "12001"):
            result, denied = parsed(base + ["--max-nodes", limit], allow_failure=True)
            assert result.returncode != 0 and "budget" in denied.get("error", ""), denied
        _, noop = parsed(base)
        assert noop["verified"] and noop["changed"] is False, noop
        assert command("refresh")["popupCallbacks"] == initial["popupCallbacks"]
        row("ordinary scoped popup no-op and invalid/insufficient budgets")
        expected_value = "Monthly"
        expected_callbacks = initial["popupCallbacks"]
        if exercise_selection:
            # Exercise the native popup only on the owned fixture.
            _, chosen = parsed([core, "select", "--popup", "Fixture popup", "--item", "Annual"])
            assert chosen["verified"] and chosen["changed"] is True, chosen
            updated = command("refresh")
            assert updated["popupValue"] == "Annual" and updated["popupCallbacks"] == expected_callbacks + 1, updated
            expected_value = "Annual"
            expected_callbacks = updated["popupCallbacks"]
            row("native popup selection exact readback and independent AppKit callback")
        _, before = parsed([core, "worker-status"])
        command("populate-oversized-press-search")
        result, denied = parsed(base, allow_failure=True)
        assert result.returncode != 0 and "budget" in denied.get("error", ""), denied
        _, after = parsed([core, "worker-status"])
        assert before.get("taskId") == after.get("taskId") and before.get("available") == after.get("available"), (before, after)
        actual = command("refresh")
        assert actual["popupValue"] == expected_value and actual["popupCallbacks"] == expected_callbacks and not actual["everFrontmost"], actual
        row("oversized native view refuses popup selection before worker or callback")
    finally:
        parsed([core, "focus", "stop"], allow_failure=True)
