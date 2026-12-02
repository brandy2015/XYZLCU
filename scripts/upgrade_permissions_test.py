#!/usr/bin/env python3
"""Observe existing grants across real release pairs using an isolated install prefix."""
import argparse
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import tempfile

from install_pair import NAMES, install


def grants(cmd, env):
    def run(*args, data=None):
        return subprocess.check_output([cmd, *args], input=data, text=True, env=env, timeout=15)

    rpc = {"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "check", "arguments": {}}}
    reply = json.loads(run("mcp", data=json.dumps(rpc) + "\n"))["result"]
    assert not reply.get("isError"), reply
    checks = {"cli": json.loads(run("check")), "mcp": json.loads(reply["content"][0]["text"])}
    result = {}
    for mode, check in checks.items():
        host = check.get("responsibleProcessInfo", {})
        result[mode] = {"host": host.get("bundleId") or host.get("name"),
                        **{p: check[p] for p in ("accessibility", "screenRecording", "inputMonitoring")}}
    return {"version": run("version").strip(), **result}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pairs", type=Path, nargs="+", help="existing signed releases in upgrade order")
    parser.add_argument("--report", type=Path, required=True)
    args = parser.parse_args()
    if len(args.pairs) < 2:
        parser.error("at least two prebuilt releases are required")
    rows = []
    with tempfile.TemporaryDirectory(prefix="xyzlcu-permissions-") as tmp:
        bin_dir = Path(tmp) / "bin"
        bin_dir.mkdir()
        env = {k: v for k, v in os.environ.items() if not k.startswith("XYZLCU_")}
        env.update(XYZLCU_DAEMON="0", XYZLCU_SOCKET=str(Path(tmp) / "absent.sock"), XYZLCU_PROBE="0")
        for index, source in enumerate(args.pairs):
            if index == 0:
                for name in NAMES:
                    shutil.copy2(source / name, bin_dir / name)
            else:
                install(source, bin_dir)
            rows.append(grants(bin_dir / "xyzlcu", env))
    report = {"macOS": platform.mac_ver()[0], "rows": rows}
    report["sameHostAndGrants"] = all(row[m] == rows[0][m] for row in rows for m in ("cli", "mcp"))
    args.report.write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report))
    return 0 if report["sameHostAndGrants"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
