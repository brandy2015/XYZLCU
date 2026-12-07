#!/usr/bin/env python3
"""Transport regression using private sockets only; no GUI or production daemon."""
import json
import os
from pathlib import Path
import socket
import struct
import subprocess
import sys
import tempfile
import threading
import time

core = Path(sys.argv[1]).resolve()
client = Path(sys.argv[2]).resolve()
base_env = {k: v for k, v in os.environ.items() if not k.startswith("XYZLCU_")}
base_env.update(XYZLCU_AUTO_RESTART="0", XYZLCU_PREWARM="0", XYZLCU_STREAM="0")
def frame(code=0, out=b"remote-ok\n", err=b"", binary=b""):
    return b"XYZ2" + struct.pack(">I", code) + b"".join(struct.pack(">I", len(x)) + x for x in (out, err, binary))
def unpack(data):
    assert data[:4] == b"XYZ2", data
    code = struct.unpack_from(">I", data, 4)[0]
    pos = 8
    fields = []
    for _ in range(3):
        size = struct.unpack_from(">I", data, pos)[0]
        pos += 4
        fields.append(data[pos:pos+size])
        pos += size
    assert pos == len(data)
    return code, *fields
def recv_all(conn):
    chunks = []
    while True:
        x = conn.recv(65536)
        if not x: return b"".join(chunks)
        chunks.append(x)

with tempfile.TemporaryDirectory(prefix="xl8-", dir="/tmp") as tmp:
    path = str(Path(tmp)/"sock")
    stub = Path(tmp)/"core-stub"
    stub.write_text("#!/bin/sh\nprintf 'LOCAL-FALLBACK\\n'\nexit 42\n")
    stub.chmod(0o700)
    env = dict(base_env, XYZLCU_SOCKET=path, XYZLCU_SOCKET_TIMEOUT_MS="250",
               XYZLCU_CORE=str(stub))
    def fake(binary, response, expected, delay=0):
        requests = []
        errors = []
        with socket.socket(socket.AF_UNIX) as server:
            server.bind(path);server.listen(1);server.settimeout(4)
            def worker():
                try:
                    with server.accept()[0] as conn:
                        conn.settimeout(3)
                        requests.append(json.loads(recv_all(conn)))
                        if delay: time.sleep(delay)
                        try: conn.sendall(response)
                        except BrokenPipeError: pass
                except Exception as exc: errors.append(exc)
            thread = threading.Thread(target=worker)
            thread.start()
            start = time.monotonic()
            result = subprocess.run([str(binary), "sleep", "0"], env=env, capture_output=True, timeout=5)
            elapsed = time.monotonic() - start
            thread.join(timeout=5)
        os.unlink(path)
        assert not thread.is_alive() and not errors and len(requests)==1, errors
        assert "deadlineMonotonicMs" in requests[0], requests
        assert result.returncode == expected, (binary, result.returncode, result.stdout, result.stderr)
        if expected == 75:
            assert b"TRANSPORT_OUTCOME_UNCERTAIN" in result.stderr and b"LOCAL-FALLBACK" not in result.stdout and result.stdout == b"", result
        if delay: assert elapsed < 2, elapsed
        return result
    for binary in (core, client):
        assert fake(binary, frame(), 0).stdout == b"remote-ok\n"
        fake(binary, b'{"code":98,"err":"version mismatch"', 75)
        fake(binary, frame()+b"trailing", 75)
        fake(binary, b"not a frame", 75)
        fake(binary, frame(), 75, delay=0.65)
        mismatch = b'{"version":"99.0.0","err":"version mismatch","code":98}'
        r = fake(binary, mismatch, 42 if binary==client else 0)
        assert r.stdout == (b"LOCAL-FALLBACK\n" if binary==client else b"ok\n"), r
        print("PASS", binary.name, "valid frame, malformed mismatch, trailing bytes, invalid reply, delayed reply, explicit version mismatch", flush=True)
    # Real isolated daemon: reject a syntactically valid already-expired request.
    daemon_env = dict(base_env, XYZLCU_SOCKET=path, XYZLCU_DAEMON="0")
    daemon = subprocess.Popen([str(core), "serve"], env=daemon_env, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
    try:
        until=time.monotonic()+5
        while not os.path.exists(path):
            assert daemon.poll() is None, daemon.stderr.read()
            assert time.monotonic()<until
            time.sleep(.025)
        version=subprocess.check_output([str(client),"--client-version"],env=daemon_env,text=True).strip().split()[-1]
        with socket.socket(socket.AF_UNIX) as conn:
            conn.settimeout(5);conn.connect(path)
            conn.sendall(json.dumps({"v":version,"proto":2,"argv":["sleep","0"],"deadlineMonotonicMs":1}).encode())
            conn.shutdown(socket.SHUT_WR)
            code,out,err,bin_data=unpack(recv_all(conn))
            assert code==75 and not out and b"REQUEST_DEADLINE_EXPIRED" in err,(code,out,err)
        with socket.socket(socket.AF_UNIX) as conn:
            conn.settimeout(5);conn.connect(path)
            conn.sendall(json.dumps({"v":version,"proto":2,"argv":["sleep","0"]}).encode())
            conn.shutdown(socket.SHUT_WR)
            code,out,err,bin_data=unpack(recv_all(conn))
            assert code==0 and out==b"ok\n",(code,out,err)
        print("PASS isolated daemon expired request refused, next valid request succeeds",flush=True)
    finally:
        daemon.terminate()
        try: daemon.wait(timeout=5)
        except subprocess.TimeoutExpired: daemon.kill();daemon.wait()
        daemon.stderr.close()
    local_env=dict(base_env,XYZLCU_DAEMON="0",XYZLCU_BATCH_TIMEOUT_MS="100")
    r=subprocess.run([str(core),"run","--continue-on-error","sleep 250; version"],env=local_env,capture_output=True,timeout=5)
    assert r.returncode==75 and r.stdout==b"ok\n" and b"BATCH_DEADLINE_EXPIRED" in r.stderr,r
    print("PASS CLI batch expiry prevents next step",flush=True)
    request={"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"batch","arguments":{"steps":["sleep 250","version"],"continue_on_error":True}}}
    r=subprocess.run([str(core),"mcp"],env=local_env,input=(json.dumps(request)+"\n").encode(),capture_output=True,timeout=5,check=True)
    result=json.loads(r.stdout)["result"]
    content="\n".join(x["text"] for x in result["content"])
    assert result["isError"] and "BATCH_DEADLINE_EXPIRED" in content and "batch: 1 steps" in content, result
    print("PASS MCP batch expiry prevents next step",flush=True)
print("PASS 15 transport and batch checks")
