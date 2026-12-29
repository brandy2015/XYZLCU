"""Readbacks on the owned AppKit probe. The fixture starts with a known value."""
import json

from focus_perf import Client


def check_verification(core, env, fixture, client, cli, command, row, read, unique, reject, counter):
    first, second = fixture["windowIDs"]
    initial = fixture["text"][0]
    view = read(client, controls_only=True)
    field = unique(view, "AXTextField")
    calls = counter(0)["valueReads"]
    for invalid in ({"ref": field}, {"ref": field, "expected": True},
                    {"ref": "#1", "expected": initial}, {"ref": field, "expected": 0},
                    {"ref": field, "expected": "x" * 65537}, {"ref": field, "expected": "a\0b"},
                    {"ref": field, "expected": "", "pid": fixture["pid"]}):
        reject(client, "verify_text", invalid, "verify_text")
    reject(client, "verify_text", {"ref": unique(view, "AXButton", "Fixture counter"),
                                   "expected": initial}, "GUARDED_FIELD_REQUIRED")
    assert counter(0)["valueReads"] == calls
    row("malformed, oversized, non-field and unguarded comparisons read no field value")

    def compare(expected, status):
        reply = client.rpc("tools/call", {"name": "verify_text", "arguments": {"ref": field, "expected": expected}})[0]
        assert not reply["isError"]
        result = json.loads(reply["content"][0]["text"])
        assert reply["structuredContent"] == result
        assert result["status"] == status and result["verified"] == (status == "matched")
        assert result["matches"] == result["verified"] and result["stable"] == (status != "unstable")
        assert result["samples"] == 3 and result["comparison"] == "exact_utf16"
        assert not result["dispatched"] and not result["businessEffectVerified"] and not result["retrySafe"]
        assert result["windowId"] == first and result["pid"] == fixture["pid"]
        assert initial not in str(result) and (not expected or expected not in str(result))
        assert {"value", "expected", "length", "title", "summary", "hash"}.isdisjoint(result)

    compare(initial, "matched")
    compare("other complete value", "different")
    command("script-unstable-value")
    compare(initial, "unstable")
    assert counter(0)["valueReads"] == calls + 9
    assert client.call("dry_run", {"ref": field})[0]["rechecked"]
    row("three samples per comparison distinguished equal, different and transient rollback without consuming refs")
    command("script-missing-value")
    reject(client, "verify_text", {"ref": field, "expected": initial}, "TEXT_READ_UNAVAILABLE")
    assert counter(0)["valueReads"] == calls + 10
    command("clear-probe-value")
    compare("", "matched")
    command("delta-edit")
    compare("Delta 中文 e\u0301", "matched")
    compare("Delta 中文 é", "different")
    command("delta-restore")
    assert counter(0)["text"] == fixture["text"]
    row("missing AXValue failed closed, empty strings matched and Unicode normalization stayed distinct")
    local = cli("observe", "--guard-refs", "--controls-only")
    cli_ref = unique(local, "AXTextField")
    result = cli("value", "--ref", cli_ref, "--equals", "--", initial)
    assert result["matches"] and initial not in str(result)
    marker = "verification-private-value"
    output = client.rpc("tools/call", {"name": "batch", "arguments": {
        "steps": [f"value --ref '{field}' --equals -- '{marker}'"]}})[0]
    assert not output["isError"] and "different" in str(output)
    assert marker not in str(output) and initial not in str(output)
    row("C client and MCP batch kept actual and expected strings out of comparison receipts")

    named_env = dict(env, XYZLCU_SESSION="verify-owned")
    named_env.pop("XYZLCU_SOCKET", None)
    other = Client(core, named_env)
    binding = None
    try:
        assert other.call("focus_status", {})[0].get("active") is False
        binding = other.call("focus", {"action": "start", "pid": fixture["pid"],
                                      "window_id": second, "no_border": True})[0]
        assert binding["available"] and binding["windowId"] == second
        tools = other.rpc("tools/list", {})[0]["tools"]
        assert any(t["name"] == "verify_text" and t["annotations"]["readOnlyHint"] for t in tools)
        other_view = read(other, controls_only=True)
        rows = [x for x in other_view["elements"] if x["role"] == "AXTextField" and x["windowId"] == second]
        assert len(rows) == 1
        named_ref = rows[0]["ref"]
        result = other.call("verify_text", {"ref": named_ref, "expected": fixture["text"][1]})[0]
        assert result["verified"] and result["windowId"] == second
        reject(other, "verify_text", {"ref": field, "expected": initial}, "STALE_OBSERVATION")
        reject(client, "verify_text", {"ref": named_ref, "expected": initial}, "STALE_OBSERVATION")
        assert counter(0)["text"] == fixture["text"]
        row("named MCP used only its own original window and rejected exchanged refs")
    finally:
        try:
            if binding:
                actual = other.call("focus_status", {})[0]
                if actual.get("session") == binding.get("session") and actual.get("windowId") == second:
                    assert other.call("focus", {"action": "stop"})[0]["stopped"]
        finally:
            other.close()

    command("install-secure-probe")
    secured = read(client, controls_only=True)
    protected = unique(secured, "AXTextField")
    reject(client, "verify_text", {"ref": protected, "expected": initial}, "GUARDED_FIELD_REQUIRED")
    reject(client, "xyzlcu", {"args": ["value", "--ref", protected]}, "GUARDED_FIELD_REQUIRED")
    reject(client, "act", {"ref": protected, "action": "set_text", "text": "refused"}, "GUARDED_FIELD_REQUIRED")
    assert initial not in str(secured)
    assert counter(0)["text"] == fixture["text"]
    row("owned secure control refused both guarded comparison and replacement")
