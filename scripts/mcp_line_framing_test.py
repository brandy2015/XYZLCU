#!/usr/bin/env python3
"""Read-only protocol tests against a private MCP subprocess."""
import json
import os
from pathlib import Path
import subprocess
import sys

LIMIT = 1024 * 1024


def message(identifier):
    return json.dumps({"jsonrpc": "2.0", "id": identifier,
                       "method": "ping"}, separators=(",", ":")).encode("utf-8")


def run(core, payload):
    env = dict(os.environ)
    env.pop("XYZLCU_SESSION", None)
    env.pop("XYZLCU_SOCKET", None)
    env.update(XYZLCU_DAEMON="0", XYZLCU_STREAM="0", XYZLCU_PREWARM="0")
    result = subprocess.run([str(core), "mcp"], input=payload,
                            capture_output=True, env=env, timeout=15)
    assert result.returncode == 0, result.stderr.decode(errors="replace")
    return [json.loads(line) for line in result.stdout.splitlines() if line]


def success(identifier):
    return {"jsonrpc": "2.0", "id": identifier, "result": {}}


def error(code, text):
    return {"jsonrpc": "2.0", "id": None, "error": {"code": code, "message": text}}


def main():
    core = Path(sys.argv[1]).resolve(strict=True)
    exact = message(2).ljust(LIMIT, b" ")
    oversized = message(3).ljust(LIMIT + 1, b" ")
    huge = message(4).ljust(3 * LIMIT, b" ")
    result = run(core, b"\n" + message(1) + b"\r\n" + exact + b"\n" +
                 oversized + b"\n" + huge + b"\n" + b"\xff\n" +
                 b"{bad json}\n" + message(5) + b"\n" + message(6))
    assert result == [
        success(1), success(2),
        error(-32000, "MCP request exceeds 1048576 bytes"),
        error(-32000, "MCP request exceeds 1048576 bytes"),
        error(-32700, "invalid UTF-8"),
        error(-32700, "parse error"), success(5),
        error(-32700, "unterminated MCP request")
    ], result
    print("PASS: CRLF and exact byte limit, blank lines, oversized and 3 MiB line rejection, invalid UTF-8, malformed JSON, recovery, incomplete EOF refusal")
    result = run(core, huge)
    assert result == [error(-32000, "MCP request exceeds 1048576 bytes")], result
    print("PASS: oversized unterminated request emits one refusal, no prefix execution")
    count = 1000
    result = run(core, b"".join(message(n) + b"\n" for n in range(count)))
    assert result == [success(n) for n in range(count)]
    print("PASS: 1000 ordered ping requests, clean EOF exit")


if __name__ == "__main__":
    main()
