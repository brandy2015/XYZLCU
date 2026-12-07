"""Owned background native fixture: exhaustive search refusal, not a GUI input test."""


def check_bounded_deep_search(core, fixture, command, row, parsed):
    _, binding = parsed([core, "focus", "start", "--window-id",
                         str(fixture["windowIDs"][0]), "--no-border"])
    assert binding["available"], binding
    try:
        initial = command("refresh")
        _, present = parsed([core, "wait-text", "Fixture counter", "--timeout", "0"])
        assert present["found"], present
        _, absent = parsed([core, "wait-text", "Absent deadline fixture string", "--gone", "--timeout", "0"])
        assert absent["gone"] and not absent["found"], absent
        row("focused complete text traversal distinguishes presence and absence")
        parsed([core, "focus", "stop"])
        target = "pid:" + str(fixture["pid"])
        window = fixture["titles"][0]
        press = [core, "press", target, "--window", window, "--role", "AXButton", "--title", "Fixture counter"]
        for extra in (["--max-nodes", "1"], ["--max-nodes", "12001"], ["--max-nodes", "1", "--list"]):
            result, denied = parsed(press + extra, allow_failure=True)
            assert result.returncode != 0 and "budget" in denied.get("error", "").lower(), denied
        assert command("refresh")["counter"] == initial["counter"]
        row("unfocused deep search invalid and insufficient budgets refuse before action")
        _, listed = parsed(press + ["--list"])
        assert listed["count"] == 1, listed
        _, pressed = parsed(press)
        assert pressed["route"] == "ax-press", pressed
        assert command("refresh")["counter"] == initial["counter"] + 1
        row("unfocused deep list and native press retain exact effect")
        command("populate-oversized-press-search")
        for extra in ([], ["--list"]):
            result, denied = parsed(press + extra, allow_failure=True)
            assert result.returncode != 0 and "budget" in denied.get("error", "").lower(), denied
        result, denied = parsed([core, "wait-text", target, "Absent deadline fixture string",
                                "--window", window, "--gone", "--timeout", "0"], allow_failure=True)
        assert result.returncode != 0 and "budget" in denied.get("error", "").lower(), denied
        row("wide unfocused tree refuses press/list and false text absence")
        _, binding = parsed([core, "focus", "start", "--window-id",
                             str(fixture["windowIDs"][0]), "--no-border"])
        assert binding["available"], binding
        result, denied = parsed([core, "wait-text", "Absent deadline fixture string", "--gone", "--timeout", "0"], allow_failure=True)
        assert result.returncode != 0 and "budget" in denied.get("error", "").lower(), denied
        actual = command("refresh")
        assert actual["counter"] == initial["counter"] + 1 and not actual["everFrontmost"], actual
        row("wide focused tree cannot prove gone and preserves target effect")
    finally:
        parsed([core, "focus", "stop"], allow_failure=True)
