"""Verify traditional AX searches and full dump against an owned fixture."""
def check_bounded_legacy_ax(core, fixture, command, row, parsed, run):
    _, binding = parsed([core, "focus", "start", "--window-id",
                         str(fixture["windowIDs"][0]), "--no-border"])
    assert binding["available"], binding
    try:
        initial = command("refresh")
        selector = ["--role", "AXButton", "--title", "Fixture counter"]
        find = [core, "find"] + selector
        click = [core, "click-el"] + selector
        for invalid in ("nan", "inf", "1.5", "0", "20001", "9999999999999999999999"):
            result, denied = parsed(find + ["--max-nodes", invalid], allow_failure=True)
            assert result.returncode != 0 and "budget" in denied.get("error", ""), denied
        for request in (find, click):
            result, denied = parsed(request + ["--max-nodes", "1"], allow_failure=True)
            assert result.returncode != 0 and "budget" in denied.get("error", ""), denied
        assert command("refresh")["counter"] == initial["counter"]
        row("invalid and insufficient legacy AX budgets refuse without a click")
        _, found = parsed(find)
        assert found["title"] == "Fixture counter", found
        _, listed = parsed(find + ["--all", "--limit", "1"])
        assert len(listed["matches"]) == 1 and listed["resultLimitMayTruncate"], listed
        _, value = parsed([core, "value", "--role", "AXTextField", "--id", "xyzlcu-fixture-text-0"])
        assert value["value"] == initial["text"][0], value
        _, pressed = parsed(click)
        assert command("refresh")["counter"] == initial["counter"] + 1, pressed
        row("ordinary find, limited list, exact value and click retain behavior")
        result = run([core, "ax", "--depth", "0"])
        assert result.returncode == 0 and "resourcePartial=true" in result.stdout, result.stdout
        result = run([core, "ax", "--depth", "65"])
        assert result.returncode != 0, result.stdout
        row("full dump flags depth truncation and refuses excessive depth")
        command("populate-oversized-press-search")
        for request in (find, click, [core, "wait", "--role", "AXButton", "--title", "Absent fixture", "--gone", "--timeout", "0"]):
            result, denied = parsed(request, allow_failure=True)
            assert result.returncode != 0 and "budget" in denied.get("error", ""), denied
        result = run([core, "ax", "--depth", "64"])
        assert result.returncode == 0 and "resourcePartial=true" in result.stdout, result.stdout
        assert len(result.stdout.splitlines()) <= 3002, len(result.stdout.splitlines())
        actual = command("refresh")
        assert actual["counter"] == initial["counter"] + 1 and not actual["everFrontmost"], actual
        row("2100-button tree refuses legacy mutation and false gone, dump marked partial")
    finally:
        parsed([core, "focus", "stop"], allow_failure=True)
