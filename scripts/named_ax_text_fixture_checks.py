"""Owned native text fixture: exact code units, no-op and window isolation."""
import json
import subprocess
import uuid


def check_named_ax_text(core, env, fixture, command, row):
    named = {k: v for k, v in env.items() if k not in ("XYZLCU_SOCKET", "XYZLCU_SESSION")}
    named["XYZLCU_SESSION"] = "qa-axtext-" + uuid.uuid4().hex[:10]

    def cli(*args, success=True):
        result = subprocess.run([str(core), *args], env=named, capture_output=True,
                                text=True, timeout=20)
        receipt = json.loads(result.stdout)
        assert (result.returncode == 0) == success, receipt
        return receipt

    binding = cli("focus", "start", "--window-id", str(fixture["windowIDs"][0]), "--no-border")
    assert binding["available"], binding
    fields = ["--role", "AXTextField", "--id", "xyzlcu-fixture-text-0"]
    try:
        baseline = command("refresh")["text"]
        assert len(baseline) == 2
        result = cli("set-text", *fields, baseline[0])
        assert result["verified"] and result["changed"] is False, result
        assert command("refresh")["text"] == baseline
        row("native exact no-op preserves both documents")
        # Canonically equivalent Unicode strings still differ in code units.
        for value in ("e\u0301 🌐", "\u00e9 🌐"):
            result = cli("set-text", *fields, value)
            assert result["verified"] and result["changed"] is True, result
            actual = command("refresh")
            assert actual["text"] == [value, baseline[1]] and not actual["everFrontmost"], actual
        row("native exact decomposed/composed Unicode replacements independently verified")
        result = cli("set-text", *fields, "\u00e9 🌐")
        assert result["verified"] and result["changed"] is False, result
        row("second native exact no-op correctly reported")
        denial = cli("set-text", "--role", "AXTextField", "--id", "xyzlcu-fixture-text-1",
                     "foreign document must not change", success=False)
        assert denial["globalEventsCreated"] == denial["globalEventsPosted"] == 0, denial
        actual = command("refresh")
        assert actual["text"] == ["\u00e9 🌐", baseline[1]] and not actual["everFrontmost"], actual
        row("other document remains unchanged; no global event or activation")
    finally:
        cli("focus", "stop")
