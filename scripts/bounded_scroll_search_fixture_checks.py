"""Focused scrolling against an owned native scroll view only."""
def check_bounded_scroll_search(core, fixture, command, row, parsed):
    _, binding = parsed([core, "focus", "start", "--window-id",
                         str(fixture["windowIDs"][0]), "--no-border"])
    assert binding["available"], binding
    try:
        initial = command("populate-list")
        start = initial["scrollOriginY"]
        base = [core, "scroll", "0", "4", "--ax", "--role", "AXScrollArea"]
        reveal = [core, "scroll-to", "--role", "AXButton", "--title", "Item 70"]
        for limit in ("1", "12001"):
            result, denied = parsed(reveal + ["--max-nodes", limit], allow_failure=True)
            assert result.returncode != 0 and "budget" in denied.get("error", ""), denied
        assert command("refresh")["scrollOriginY"] == start
        row("invalid and insufficient scroll-to budgets refuse before effect")
        _, scrolled = parsed(base)
        assert scrolled["verified"] and scrolled["axes"]["vertical"]["verified"], scrolled
        actual = command("refresh")
        assert actual["scrollOriginY"] != start, (scrolled, actual)
        row("scoped AX scrollbar readback agrees with actual AppKit scroll offset")
        _, revealed = parsed(reveal)
        assert revealed["verified"] and revealed["visible"], revealed
        actual = command("refresh")
        assert actual["counter"] == initial["counter"], actual
        row("scroll-to reports target visible without invoking the button")
        command("populate-oversized-press-search")
        previous = command("refresh")["scrollOriginY"]
        for request in (base, reveal):
            result, denied = parsed(request, allow_failure=True)
            assert result.returncode != 0 and "budget" in denied.get("error", ""), denied
        actual = command("refresh")
        assert actual["scrollOriginY"] == previous and actual["counter"] == initial["counter"] and not actual["everFrontmost"], actual
        row("oversized native tree refuses scroll and scroll-to without changing offset")
    finally:
        parsed([core, "focus", "stop"], allow_failure=True)
