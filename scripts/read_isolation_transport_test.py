#!/usr/bin/env python3
"""Fail closed when explicit read isolation cannot use a current daemon."""
import json
import os
from pathlib import Path
import socket
import subprocess
import sys
import tempfile
import threading

core, client = (Path(x).resolve() for x in sys.argv[1:3])
base = {k: v for k, v in os.environ.items() if not k.startswith("XYZLCU_")}
with tempfile.TemporaryDirectory(prefix="xl84-", dir="/tmp") as temp:
    path = str(Path(temp) / "sock")
    stub = Path(temp) / "core-stub"
    stub.write_text("#!/bin/sh\nprintf 'UNEXPECTED-FALLBACK\\n'\nexit 42\n")
    stub.chmod(0o700)
    env = dict(base, XYZLCU_SOCKET=path, XYZLCU_READ_ISOLATION_MS="500",
               XYZLCU_CORE=str(stub), XYZLCU_AUTO_RESTART="0")
    for argv in [
        ["wait-text", "never seen", "--timeout", "0"],
        ["find", "--role", "AXButton"], ["value", "--role", "AXTextField"],
        ["wait", "--role", "AXButton", "--timeout", "0"]
    ]:
        for binary in (core, client):
            for setting in (None, "0"):
                current = dict(env)
                if setting is not None: current["XYZLCU_DAEMON"] = setting
                r = subprocess.run([str(binary), *argv], env=current, capture_output=True, timeout=5)
                assert r.returncode == 6 and json.loads(r.stdout)["code"] == "READ_ISOLATION_UNAVAILABLE", r
            print("PASS", argv[0], binary.name, "missing daemon and explicit direct mode refuse")
            errors = []
            captured = []
            with socket.socket(socket.AF_UNIX) as server:
                server.bind(path); server.listen(1); server.settimeout(5)
                def mismatch():
                    try:
                        with server.accept()[0] as conn:
                            conn.settimeout(3)
                            parts = []
                            while data := conn.recv(65536): parts.append(data)
                            captured.append(json.loads(b"".join(parts)))
                            conn.sendall(b'{"code":98,"err":"version mismatch","version":"0.1.0"}')
                    except Exception as error:
                        errors.append(error)
                thread = threading.Thread(target=mismatch)
                thread.start()
                r = subprocess.run([str(binary), *argv], env=env, capture_output=True, timeout=5)
                thread.join(timeout=5)
            os.unlink(path)
            assert not thread.is_alive() and not errors and len(captured) == 1, errors
            assert captured[0]["env"]["XYZLCU_READ_ISOLATION_MS"] == "500", captured
            assert r.returncode == 6 and json.loads(r.stdout)["code"] == "READ_ISOLATION_UNAVAILABLE", r
            print("PASS", argv[0], binary.name, "version mismatch refuses without fallback")
    request = {"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"wait_text","arguments":{"text":"never seen"}}}
    r = subprocess.run([str(core), "mcp"], env=dict(env, XYZLCU_DAEMON="0"),
                       input=(json.dumps(request)+"\n").encode(), capture_output=True, timeout=5, check=True)
    result = json.loads(r.stdout)["result"]
    assert result["isError"] and "READ_ISOLATION_UNAVAILABLE" in json.dumps(result), result
    print("PASS MCP local mode refuses explicit isolation")
print("PASS 25 isolation routing checks")
