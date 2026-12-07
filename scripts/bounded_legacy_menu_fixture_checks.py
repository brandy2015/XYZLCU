"""App-wide menu tests only on the owned passive AppKit fixture."""
def check_bounded_legacy_menu(core, fixture, command, row, parsed):
    initial = command("populate-menu")
    count = initial["counter"]
    pid = str(fixture["pid"])
    base = [core, "menu", "--pid", pid]
    result, denied = parsed(base + [">".join(["Item"] * 33)], allow_failure=True)
    assert result.returncode != 0 and "budget" in denied.get("error", ""), denied
    assert command("refresh")["counter"] == count
    row("oversized menu path refused before AX press")
    _, pressed = parsed(base + ["Fixture Menu>Increment fixture"])
    assert pressed["pressed"] == "Fixture Menu>Increment fixture", pressed
    assert command("refresh")["counter"] == count + 1
    row("native exact menu path increments fixture once")
    _, key = parsed([core, "key", "--pid", pid, "--via", "menu", "cmd+9"])
    assert key["route"] == "menu", key
    assert command("refresh")["counter"] == count + 2
    row("native shortcut discovery uses AX menu without PID event")
    command("populate-duplicate-menu")
    result, denied = parsed(base + ["Fixture Menu>Increment fixture"], allow_failure=True)
    assert result.returncode != 0 and "ambiguous" in denied.get("error", ""), denied
    assert command("refresh")["counter"] == count + 2
    row("duplicate menu labels refused without mutation")
    command("populate-wide-menu")
    result, denied = parsed(base + ["Fixture Menu>Increment fixture"], allow_failure=True)
    assert result.returncode != 0 and "budget" in denied.get("error", ""), denied
    actual = command("refresh")
    assert actual["counter"] == count + 2 and not actual["everFrontmost"], actual
    row("2100-item native menu refuses oversized child array")
