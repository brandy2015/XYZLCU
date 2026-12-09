"""Owned WKWebView: independent DOM readback; no focus, HID or clipboard fallback."""
import json
from pathlib import Path
import subprocess
import uuid


def check_background_text(core, env, fixture, command, state, row, wait_for, direct_value=False):
    command("populate-web")
    name = "qa-text-" + uuid.uuid4().hex[:12]
    named = {k: v for k, v in env.items() if k not in ("XYZLCU_SOCKET", "XYZLCU_SESSION")}
    named["XYZLCU_SESSION"] = name

    def cli(*args):
        result = subprocess.run([str(core), *args], env=named, capture_output=True,
                                text=True, timeout=20)
        try:
            payload = json.loads(result.stdout)
        except ValueError:
            raise AssertionError((args, result.stdout, result.stderr))
        return result, payload

    def refresh():
        serial = state().get("webRefreshSerial", 0)
        command("refresh-web")
        return wait_for(lambda: (s if (s := state()).get("webRefreshSerial", 0) > serial else None),
                        "independent DOM readback", seconds=5)

    def ready():
        command("refresh-web")
        return state().get("webNotes") == "Initial fixture note"

    wait_for(ready, "fixture web notes ready", seconds=10)
    result, binding = cli("focus", "start", "--window-id", str(fixture["windowIDs"][0]), "--no-border")
    assert result.returncode == 0 and binding["available"]
    try:
        fields = ["--role", "AXTextArea", "--title", "Fixture notes"]
        def ax_ready():
            r = subprocess.run([str(core), "ax", "--depth", "20"], env=named,
                               capture_output=True, text=True, timeout=15)
            return r.returncode == 0 and "Fixture notes" in r.stdout and "AXTextArea" in r.stdout
        wait_for(ax_ready, "local textarea AX tree ready", seconds=15)
        result, found = cli("find", *fields, "--all")
        assert result.returncode == 0 and len(found["matches"]) == 1, found
        if direct_value:
            # This is an independently launched owned fixture, not a retry
            # after an uncertain dispatch to another target.
            row("direct AXValue baseline", "PASS", str(found["matches"][0]))
            result, unchanged = cli("set-text", *fields, "Initial fixture note")
            observed = refresh()
            assert result.returncode == 0 and unchanged.get("verified") and unchanged.get("changed") is False, unchanged
            assert observed["webNotes"] == "Initial fixture note" and observed["webNotesInputCount"] == 0, observed
            row("direct AXValue exact no-op leaves DOM and input count unchanged")
            marker = "Line one\n第二行 🌐\nLine three"
            result, receipt = cli("set-text", *fields, marker)
            observed = refresh()
            assert observed["webNotesDecoy"] == "Preserve this text" and not observed["everFrontmost"], observed
            success = result.returncode == 0 and receipt.get("verified") and observed["webNotes"] == marker
            row("WebKit direct AXValue replacement with independent multiline DOM readback",
                "PASS" if success else "FAIL",
                str({"receipt": receipt, "actualMatches": observed["webNotes"] == marker,
                     "inputEvents": observed["webNotesInputCount"]}))
            return
        # First prove a no-op without editing a read-only or foreign control.
        result, receipt = cli("set-text", *fields, "--via", "ax-selection", "Initial fixture note")
        assert result.returncode == 0 and receipt["verified"] and receipt["changed"] is False, receipt
        assert refresh()["webNotesInputCount"] == 0
        row("exact unchanged value requires no selection or text mutation")
        # A distinct controlled replacement on an owned web page. A provider
        # refusal is an explicit failed acceptance, not a passing upload.
        marker = "Line one\n第二行 🌐\nLine three"
        result, receipt = cli("set-text", *fields, "--via", "ax-selection", marker)
        observed = refresh()
        assert observed["webNotesDecoy"] == "Preserve this text" and not observed["everFrontmost"], observed
        success = result.returncode == 0 and receipt.get("verified") and observed["webNotes"] == marker
        row("WebKit AX selection replacement with independent multiline DOM readback",
            "PASS" if success else "FAIL",
            str({"receipt": receipt, "actualMatches": observed["webNotes"] == marker,
                 "inputEvents": observed["webNotesInputCount"]}))
        # Never automatically replay the failed action with another route.
        result, denial = cli("set-text", "--role", "AXTextArea", "--title", "Fixture readonly notes",
                             "--via", "ax-selection", "not permitted")
        assert result.returncode != 0 and refresh()["webNotesDecoy"] == "Preserve this text", denial
        row("readonly control remains unchanged")
    finally:
        cli("focus", "stop")
