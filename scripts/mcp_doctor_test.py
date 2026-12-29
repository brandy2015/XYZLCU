#!/usr/bin/env python3
"""Exercise xyzlcu doctor --mcp without changing focus or user config.

Build first on a Mac: ./build.sh
Then: python3 -B scripts/mcp_doctor_test.py
"""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

root = Path(__file__).resolve().parent.parent
# Match scripts/selftest.sh even when a scratch or extracted pair is being
# tested on a Mac that also has an unrelated build in the source tree.
core = Path(os.environ.get("XYZLCU_IDENTITY_TEST_CORE") or root / "build" / "xyzlcu-core").absolute()
client = core.with_name("xyzlcu")
if not core.is_file() or not client.is_file():
    raise SystemExit(f"mcp doctor test requires an adjacent pair: {client} and {core}")


def run(binary, home, args, daemon="0"):
    env = os.environ.copy()
    env["XYZLCU_DOCTOR_HOME"] = str(home)
    env["XYZLCU_DAEMON"] = daemon
    env["XYZLCU_SOCKET"] = str(Path(home) / "absent.sock")
    env["XYZLCU_PREWARM"] = "0"
    env["XYZLCU_STREAM"] = "0"
    env["XYZLCU_AUTO_RESTART"] = "0"
    env.pop("XYZLCU_CORE", None)
    env.pop("XYZLCU_SESSION", None)
    return subprocess.run([str(binary), *args], env=env, capture_output=True, text=True, timeout=45)


def report(binary, home, args=("doctor", "--mcp"), daemon="0"):
    result = run(binary, home, args, daemon)
    try:
        body = json.loads(result.stdout)
    except json.JSONDecodeError as error:
        raise AssertionError(f"doctor stdout was not JSON: {error}\n{result.stdout}\n{result.stderr}") from error
    return result, body


def source(body, source_id):
    sources = body["layers"]["registration"]["sources"]
    return next(item for item in sources if item["id"] == source_id)


with tempfile.TemporaryDirectory(prefix="xyzlcu-doctor-") as tmp:
    home = Path(tmp)
    version = subprocess.check_output([str(core), "--version"], text=True).strip()
    result, body = report(core, home)
    assert result.returncode == 0, result.stderr
    assert body["ok"] is True and body["exitCode"] == 0 and body["command"] == "doctor --mcp"
    assert body["sessionHint"] == body["layers"]["registration"]["hint"]
    assert "Instant" in body["sessionHint"] and "Secure MCP Tunnel" in body["sessionHint"]
    assert "Instant" in result.stderr
    layers = body["layers"]
    beside = core.parent / ".xyzlcu-install" / "active" / "xyzlcu-core"
    if beside.is_file() and os.access(beside, os.X_OK):
        assert layers["binary"]["source"] == "active-install"
    else:
        assert layers["binary"]["source"] == "running-process"
        assert os.path.realpath(layers["binary"]["path"]) == os.path.realpath(core)
    assert version == "xyzlcu " + layers["binary"]["version"]
    assert layers["binary"]["signing"] in {"ad-hoc", "signed", "unsigned", "invalid", "unavailable"}
    assert layers["mcp"]["status"] == "pass"
    assert layers["mcp"]["acceptedProtocolVersions"] == ["2024-11-05", "2025-03-26", "2025-06-18"]
    assert layers["mcp"]["ping"] is True and layers["mcp"]["usedDaemon"] is False
    assert layers["mcp"]["toolCount"] >= 10
    assert layers["tool"]["name"] == "focus_status" and layers["tool"]["status"] == "pass"
    assert isinstance(layers["tool"]["active"], bool)
    assert layers["registration"]["status"] == "warn"
    assert layers["registration"]["registered"] is False
    assert layers["registration"]["sessionTypeDetected"] is False
    assert {source(body, "codex-config")["present"], source(body, "agents-marketplace")["present"], source(body, "codex-plugins")["present"]} == {False}

    enabled = home / "enabled"
    enabled.mkdir()
    config = enabled / ".codex"
    config.mkdir()
    (config / "config.toml").write_text('[mcp_servers.xyzlcu]\ncommand = "/opt/xyzlcu-core"\nargs = ["mcp"]\n', encoding="utf-8")
    result, body = report(core, enabled)
    assert result.returncode == 0, result.stderr
    assert body["layers"]["registration"]["status"] == "pass"
    assert body["layers"]["registration"]["registered"] is True
    assert body["layers"]["registration"]["enabled"] is True
    assert source(body, "codex-config")["command"] == "/opt/xyzlcu-core"
    assert source(body, "codex-config")["args"] == ["mcp"]

    disabled = home / "disabled"
    disabled.mkdir()
    (disabled / ".codex").mkdir()
    (disabled / ".codex" / "config.toml").write_text("[mcp_servers.xyzlcu]\nenabled = false\ncommand = \"/opt/xyzlcu-core\"\n", encoding="utf-8")
    result, body = report(core, disabled)
    assert result.returncode == 0, result.stderr
    assert body["ok"] is True
    assert body["layers"]["registration"]["status"] == "warn"
    assert body["layers"]["registration"]["registered"] is True
    assert body["layers"]["registration"]["enabled"] is False
    assert body["layers"]["mcp"]["status"] == "pass"

    cached = home / "cache"
    plugin = cached / ".codex" / "plugins" / "cache" / "demo" / "xyzlcu" / "1.0.0"
    plugin.mkdir(parents=True)
    result, body = report(core, cached)
    assert result.returncode == 0, result.stderr
    assert body["layers"]["registration"]["registered"] is True
    assert body["layers"]["registration"]["enabled"] is None
    assert body["layers"]["registration"]["status"] == "warn"

    market = home / "market"
    (market / ".agents" / "plugins").mkdir(parents=True)
    (market / ".agents" / "plugins" / "marketplace.json").write_text(
        json.dumps({"plugins": [{"name": "xyzlcu", "enabled": True}]}), encoding="utf-8")
    result, body = report(core, market)
    assert result.returncode == 0, result.stderr
    assert body["layers"]["registration"]["status"] == "pass"
    assert body["layers"]["registration"]["enabled"] is True

    relative = os.environ.copy()
    relative["XYZLCU_DOCTOR_HOME"] = "relative"
    relative["XYZLCU_DAEMON"] = "0"
    relative["XYZLCU_SOCKET"] = str(home / "absent.sock")
    relative.pop("XYZLCU_CORE", None)
    relative.pop("XYZLCU_SESSION", None)
    refused = subprocess.run([str(core), "doctor", "--mcp"], env=relative, capture_output=True, text=True, timeout=45)
    refused_body = json.loads(refused.stdout)
    assert refused.returncode == 0, refused.stderr
    assert "XYZLCU_DOCTOR_HOME" in refused_body["layers"]["registration"]["detail"]
    assert refused_body["layers"]["mcp"]["status"] == "pass"

    usage = run(core, home, ["doctor"])
    assert usage.returncode == 1
    assert json.loads(usage.stdout)["ok"] is False
    extra = run(core, home, ["doctor", "--mcp", "extra"])
    assert extra.returncode == 1

    client_result, client_body = report(client, home, daemon="1")
    assert client_result.returncode == 0, client_result.stderr
    assert client_body["layers"]["mcp"]["status"] == "pass"

    link_home = home / "links"
    bin_dir = link_home / "bin"
    active = bin_dir / ".xyzlcu-install" / "active"
    active.mkdir(parents=True)

    def place(destination):
        shutil.copy2(core, destination)
        os.chmod(destination, 0o755)
        if shutil.which("codesign"):
            subprocess.run(["codesign", "-s", "-", "-f", "-i", "com.xyztech.xyzlcu", str(destination)],
                           check=False, capture_output=True, text=True)

    place(bin_dir / "xyzlcu-core")
    place(active / "xyzlcu-core")
    result, body = report(bin_dir / "xyzlcu-core", link_home)
    assert result.returncode == 0, result.stderr
    assert body["layers"]["binary"]["source"] == "active-install"
    assert os.path.realpath(body["layers"]["binary"]["path"]) == os.path.realpath(active / "xyzlcu-core")

    help_text = subprocess.check_output([str(core), "--help"], text=True)
    assert "doctor --mcp" in help_text
    config_text = subprocess.check_output([str(core), "mcp-config"], text=True, env={**os.environ, "XYZLCU_DAEMON": "0"})
    exported = json.loads(config_text)["mcpServers"]["xyzlcu"]
    assert exported["args"] == ["mcp"]
    assert os.path.realpath(exported["command"]) == os.path.realpath(core)
    handshake = {"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2025-06-18", "capabilities": {}, "clientInfo": {"name": "test", "version": "1"}}}
    mcp = subprocess.run([str(core), "mcp"], input=json.dumps(handshake) + "\n", capture_output=True, text=True, timeout=15, check=True,
                         env={**os.environ, "XYZLCU_DAEMON": "0", "XYZLCU_SOCKET": str(home / "absent.sock")})
    assert json.loads(mcp.stdout)["result"]["serverInfo"]["name"] == "xyzlcu"

print("mcp doctor: binary, handshake, focus_status, registration, client routing, and mcp-config passed")
