"""App-wide menu tests only on the owned passive AppKit fixture."""
import json


def check_bounded_legacy_menu(core, fixture, command, row, parsed, env, run):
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
    command("populate-menu-evidence")
    count = check_menu_evidence(base, command, parsed, row, count + 2)
    result = run(base + ["--exact", "Fixture Menu>Delayed setting"],
                 env=dict(env, XYZLCU_COMMAND_TIMEOUT_MS="400"))
    receipt = json.loads(result.stdout)
    actual = command("refresh")
    assert result.returncode == 75 and receipt["code"] == "COMMAND_DEADLINE_EXPIRED", receipt
    assert receipt["dispatched"] and receipt["providerAccepted"] and not receipt["retrySafe"], receipt
    assert not receipt["verified"] and not receipt["businessEffectVerified"], receipt
    count += 1
    assert actual["counter"] == count and actual["lastMenuTitle"] == "Delayed setting", actual
    row("deadline after the sole delayed press preserves provider evidence and an uncertain outcome")
    _, binding = parsed([core, "focus", "start", "--window-id", str(fixture["windowIDs"][0]), "--no-border"])
    assert binding["available"], binding
    try:
        for flags in [["--inspect"], ["--exact"], ["--inspect", "--exact"]]:
            result, denied = parsed(base + flags + ["Fixture Menu>Increment fixture"], allow_failure=True)
            assert result.returncode != 0 and not denied.get("ok"), denied
        assert command("refresh")["counter"] == count
        row("new app-wide menu paths remain outside a window focus")
    finally:
        _, current = parsed([core, "focus", "status"])
        assert current["session"] == binding["session"], current
        parsed([core, "focus", "stop"])
    command("populate-duplicate-menu")
    for flags in [[], ["--exact"], ["--inspect", "--exact"]]:
        result, denied = parsed(base + flags + ["Fixture Menu>Increment fixture"], allow_failure=True)
        assert result.returncode != 0 and "ambiguous" in denied.get("error", ""), denied
        assert command("refresh")["counter"] == count
    row("duplicate menu labels refused in normalized, literal and inspection modes")
    command("populate-wide-menu")
    result, denied = parsed(base + ["Fixture Menu>Increment fixture"], allow_failure=True)
    assert result.returncode != 0 and "budget" in denied.get("error", ""), denied
    actual = command("refresh")
    assert actual["counter"] == count and not actual["everFrontmost"], actual
    row("2100-item native menu refuses oversized child array")


def check_menu_evidence(base, command, parsed, row, count):
    def unchanged():
        state = command("refresh")
        assert state["counter"] == count and not state["everFrontmost"], state
        return state

    for bad in ["Fixture Menu>>Open Sample", "Fixture Menu|>Open Sample", "Fixture Menu>Open Sample|"]:
        result, denied = parsed(base + [bad], allow_failure=True)
        assert result.returncode == 4 and "invalid" in denied["error"], denied
    unchanged()
    row("empty menu components and aliases never shorten a path")
    for flags in [["--activate"], ["--window", "Fixture"], ["--no-lock"], ["--background"]]:
        result, denied = parsed(base + ["--inspect", "Fixture Menu>Open Sample"] + flags, allow_failure=True)
        assert result.returncode != 0 and denied.get("ok") is False, denied
    unchanged()
    row("inspection refuses activation, window changes, lock override and background mode")
    for flags, target in [([], "Open Sample"), (["--exact"], "Open Sample..."),
                          (["--exact"], "open sample"), (["--exact"], "Open Sample|Open Sample…")]:
        result, denied = parsed(base + flags + ["Fixture Menu>" + target], allow_failure=True)
        assert result.returncode == 4, denied
    unchanged()
    row("ambiguous aliases, folded collision and inexact literal titles refused")
    for flags in [["--inspect"], ["--exact"]]:
        result, denied = parsed(base + flags + ["Fixture Menu>Missing"], allow_failure=True)
        assert result.returncode == 4 and denied["code"] == "MENU_TITLE_NOT_FOUND", denied
        assert "Toggle setting" not in json.dumps(denied), denied
    unchanged()
    row("inspection and literal misses do not disclose neighboring menu titles")
    disabled = "Fixture Menu>Disabled sample"
    _, inspected = parsed(base + ["--inspect", "--exact", disabled])
    assert inspected["readOnly"] and not inspected["dispatched"] and not inspected["activated"], inspected
    assert inspected["inspected"] == disabled and inspected["enabledKnown"] and not inspected["enabled"], inspected
    assert not inspected.get("verified") and "reason" not in inspected, inspected
    for flags in [[], ["--exact"]]:
        result, denied = parsed(base + flags + [disabled], allow_failure=True)
        assert result.returncode == 4 and denied["code"] == "MENU_DISABLED", denied
    unchanged()
    row("AXEnabled=false observable without activation and denied on both press paths")
    for target in ["Open Sample", "Open Sample…"]:
        path = "Fixture Menu>" + target
        _, pressed = parsed(base + ["--exact", path])
        count += 1
        assert unchanged()["lastMenuTitle"] == target, pressed
        assert pressed["pressed"] == path and pressed["providerAccepted"] and pressed["dispatched"], pressed
        assert not pressed["verified"] and not pressed["businessEffectVerified"] and not pressed["retrySafe"], pressed
        assert pressed["markObservation"] in ["unchanged", "unavailable"], pressed
    row("literal titles with and without an ellipsis fire their distinct callbacks exactly once")
    toggle = "Fixture Menu>Toggle setting"
    for expected in [True, False]:
        _, inspected = parsed(base + ["--inspect", toggle])
        assert inspected["enabled"] and not inspected["dispatched"], inspected
        assert unchanged()["menuMarked"] != expected
        _, pressed = parsed(base + ["--exact", toggle])
        count += 1
        assert unchanged()["menuMarked"] == expected, pressed
        assert pressed["markBefore"] == inspected["mark"], pressed
        assert pressed["verified"] and pressed["markChanged"] and not pressed["businessEffectVerified"], pressed
        assert pressed["verificationScope"] == "menu_mark" and pressed["markObservation"] == "changed", pressed
        assert pressed["markAfter"]["state"] == ("marked" if expected else "unmarked"), pressed
        _, readback = parsed(base + ["--inspect", "--exact", toggle])
        assert readback["mark"] == pressed["markAfter"], readback
        unchanged()
    row("both toggle directions match two AX samples and independent AppKit state")
    return count
