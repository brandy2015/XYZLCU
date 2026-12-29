"""Stdio compatibility checks. No installation, AX calls or window capture."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile


def check(core, version, named):
    requests = []

    def add(method, params):
        message = {"jsonrpc": "2.0", "id": len(requests) + 1, "method": method, "params": params}
        requests.append(message)
        return message["id"]

    if version:
        init = add("initialize", {"protocolVersion": version, "capabilities": {},
                                  "clientInfo": {"name": "read-compatibility", "version": "1"}})
    listing = add("tools/list", {})
    status = add("tools/call", {"name": "focus_status"})
    invalid = add("tools/call", {"name": "verify_text", "arguments": {"ref": "#1", "expected": "private-marker"}})
    malformed = [add("tools/call", {"name": "focus_status", "arguments": value})
                 for value in (None, False, 0, "", [], ["private-marker"])]
    malformed.extend(add("tools/call", value) for value in ({}, {"name": False}, {"name": ""}, [], None))
    again = add("tools/call", {"name": "focus_status", "arguments": {}})
    ping = add("ping", {})
    with tempfile.TemporaryDirectory(prefix="xyzlcu-read-contract-") as home:
        env = dict(os.environ, HOME=home, CFFIXED_USER_HOME=home, XYZLCU_DAEMON="0", XYZLCU_STREAM="0",
                   XYZLCU_PREWARM="0", XYZLCU_AUTOSTART="0", XYZLCU_AUTO_RESTART="0",
                   XYZLCU_SOCKET=home + "/test.sock", XYZLCU_PROBE="0")
        for key in ("XYZLCU_SESSION", "XYZLCU_LANE", "XYZLCU_CORE", "XYZLCU_READ_ISOLATION_MS"):
            env.pop(key, None)
        if named:
            env.pop("XYZLCU_SOCKET")
            env["XYZLCU_SESSION"] = "typed-fixture"
        payload = "".join(json.dumps(message) + "\n" for message in requests)
        reply = subprocess.run([str(core), "mcp"], input=payload, text=True, capture_output=True,
                               env=env, timeout=20, check=True)
    assert "private-marker" not in reply.stdout + reply.stderr
    messages = [json.loads(line) for line in reply.stdout.splitlines()]
    assert [message["id"] for message in messages] == list(range(1, len(requests) + 1))
    assert all(message["jsonrpc"] == "2.0" for message in messages)
    results = {message["id"]: message for message in messages}
    negotiated = "2025-06-18" if version == "2025-11-25" else version
    if version:
        assert results[init]["result"]["protocolVersion"] == negotiated
    structured = negotiated == "2025-06-18"
    tools = results[listing]["result"]["tools"]
    catalog = {tool["name"]: tool for tool in tools}
    assert len(catalog) == len(tools) and {"focus_status", "verify_text"}.issubset(catalog)
    assert ("ocr" in catalog) == (not named)
    table = catalog["table_rows"]["inputSchema"]
    assert table["additionalProperties"] is False and table["required"] == ["table_id"]
    fields = table["properties"]
    for field in ("row_offset", "select_index"):
        assert fields[field]["minimum"] == 0 and fields[field]["type"] == "integer"
    assert (fields["row_limit"]["minimum"], fields["row_limit"]["maximum"]) == (1, 50)
    assert (fields["scroll_fraction"]["minimum"], fields["scroll_fraction"]["maximum"]) == (0, 1)
    assert catalog["observe"]["inputSchema"]["additionalProperties"] is False
    assert catalog["observe"]["inputSchema"]["properties"]["since"]["minLength"] == 64
    assert catalog["verify_text"]["inputSchema"]["properties"]["ref"]["minLength"] == 39
    advertised = {name for name, t in catalog.items() if "outputSchema" in t}
    assert advertised == ({"focus_status", "verify_text"} if structured else set())
    for name in advertised:
        schema = catalog[name]["outputSchema"]
        assert catalog[name]["annotations"]["readOnlyHint"] and schema["type"] == "object"
        assert schema["additionalProperties"] is False and set(schema["required"]) <= schema["properties"].keys()
    for identifier in (status, again):
        result = results[identifier]["result"]
        assert not result["isError"] and len(result["content"]) == 1
        original = json.loads(result["content"][0]["text"])
        assert original == {"active": False}
        if structured:
            assert result["structuredContent"] == original
        else:
            assert "structuredContent" not in result
    refused = results[invalid]["result"]
    assert refused["isError"] and "structuredContent" not in refused
    for identifier in malformed:
        message = results[identifier]
        assert "result" not in message and message["error"]["code"] == -32602
    assert results[ping]["result"] == {}
    return len(requests)


def main():
    if not __debug__ or len(sys.argv) != 2:
        raise SystemExit("usage: python3 -B scripts/mcp_read_contract_test.py CORE (assertions required)")
    core = Path(sys.argv[1]).resolve(strict=True)
    versions = [None, "2024-11-05", "2025-03-26", "2025-06-18", "2025-11-25"]
    count = sum(check(core, version, named) for version in versions for named in (False, True))
    print(f"PASS: MCP read contracts, {count} replies across 10 isolated default and named connections")


if __name__ == "__main__":
    main()
