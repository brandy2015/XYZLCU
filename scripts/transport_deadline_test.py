#!/usr/bin/env python3
"""Transport regression using private sockets only; no GUI or production daemon."""
import json
import os
from pathlib import Path
import select
import socket
import struct
import subprocess
import sys
import tempfile
import threading
import time

if not __debug__:
    raise SystemExit("Transport checks need assertions. Remove -O and PYTHONOPTIMIZE.")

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
    base_env.update(HOME=tmp, CFFIXED_USER_HOME=tmp, XYZLCU_AUTOSTART="0", TMPDIR=tmp+"/")
    path = str(Path(tmp)/"sock")
    stub = Path(tmp)/"core-stub"
    stub.write_text("#!/bin/sh\nprintf 'LOCAL-FALLBACK\\n'\nexit 42\n")
    stub.chmod(0o700)
    env = dict(base_env, XYZLCU_SOCKET=path, XYZLCU_SOCKET_TIMEOUT_MS="250",
               XYZLCU_CORE=str(stub))
    def fake(binary, response, expected, delay=0, *, restart=False, required=False, mcp_input=None):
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
            settings = dict(env, XYZLCU_AUTO_RESTART="1") if restart else env
            if required:
                settings = dict(settings, XYZLCU_DAEMON="1")
            args = ["mcp"] if mcp_input is not None else ["sleep", "0"]
            result = subprocess.run([str(binary), *args], input=mcp_input, env=settings, capture_output=True, timeout=5)
            elapsed = time.monotonic() - start
            thread.join(timeout=5)
            if required:
                server.settimeout(0.04)
                try:
                    extra = server.accept()[0]
                except socket.timeout:
                    pass
                else:
                    extra.close()
                    raise AssertionError("additional connection after the only expected request")
        os.unlink(path)
        assert not thread.is_alive() and not errors and len(requests)==1, errors
        assert "deadlineMonotonicMs" in requests[0], requests
        if required:
            assert requests[0]["argv"] == ["sleep", "0"]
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
    # Simulate a movement before the daemon's answer arrives. The point is
    # deliberately unreachable even if a regression bypasses this local stub.
    # Never use real input or write a takeover flag in the account home.
    def mcp_move_receipt(output, expected):
        with tempfile.TemporaryDirectory(dir=tmp) as home:
            path = str(Path(home)/"move.sock")
            isolated = dict(base_env, XYZLCU_SOCKET=path, XYZLCU_DAEMON="1", XYZLCU_AUTOSTART="0",
                            XYZLCU_SOCKET_TIMEOUT_MS="1200", XYZLCU_TAKEOVER_GUARD="1",
                            HOME=home, CFFIXED_USER_HOME=home, TMPDIR=home+"/")
            payload = {"jsonrpc":"2.0", "id":1, "method":"tools/call", "params":{"name":"batch",
                       "arguments":{"steps":["move 99999999 99999999 --allow-global", "sleep 0"],
                                    "continue_on_error":True}}}
            with socket.socket(socket.AF_UNIX) as server:
                server.bind(path)
                server.listen(2)
                server.settimeout(5)
                with subprocess.Popen([str(core), "mcp"], env=isolated, stdin=subprocess.PIPE,
                                      stdout=subprocess.PIPE, stderr=subprocess.PIPE) as proc:
                    proc.stdin.write((json.dumps(payload)+"\n").encode())
                    proc.stdin.flush()
                    # MCP can open an empty readiness probe before its first
                    # request. Accept no more than one non-empty request.
                    for _ in range(2):
                        with server.accept()[0] as conn:
                            conn.settimeout(3)
                            raw = recv_all(conn)
                            if not raw:
                                continue
                            requested = json.loads(raw)
                            conn.sendall(frame(out=output))
                            break
                    else:
                        raise AssertionError("Missing MCP request")
                    stdout, error = proc.communicate(timeout=6)
                    assert not select.select([server], [], [], 0)[0], "Unexpected second daemon request"
                assert proc.returncode == 0 and requested["argv"][0] == "move", error
                assert requested["env"]["XYZLCU_MCP_MOVE_RECEIPT"] == "1"
                response = json.loads(stdout)["result"]
                text = "\n".join(row["text"] for row in response["content"])
                assert response["isError"] and expected in text and "batch: 1 steps" in text, response
            os.unlink(path)
    mcp_move_receipt(b"ok\n", "POINTER_RECEIPT_UNCERTAIN")
    mcp_move_receipt(b'{"route":"events-hid","lastPostedPointer":{"x":99999999,"y":99999999}}', "USER_MOUSE_OVERRIDE")
    print("PASS MCP missing or displaced daemon move receipts stop the batch without a second request", flush=True)

    # A private mock returns the exact pre-dispatch version mismatch. Even
    # when automatic restart is enabled, no restart transaction may begin.
    marker = subprocess.check_output([str(client), "--client-version"], env=env, text=True).strip().split()[-1]
    peers = ["0.1.0-dev.1"]
    if "-dev." in marker:
        peers.extend(["1.1.7", "2.0.0-rc.3"])
    for other in peers:
        response = json.dumps({"version": other, "err": "version mismatch", "code": 98}).encode()
        result = fake(core, response, 0, restart=True)
        assert result.stdout == b"ok\n" and not os.path.lexists(path + ".restart")
    print("PASS development mismatch preserves the other daemon", peers, flush=True)
    malformed = [
        b'{"version":"1.0.0","version":"2.0.0","code":98,"err":"version mismatch"}',
        b'{"version":"2.0.0","code":98.0,"err":"version mismatch"}',
        b'{"version":"2.0.0","code":98,"err":"version mismatch",}',
        b'{"version":"2.0.0","code":98,"err":"version mismatch","out":""}',
        b'{"version":"2.0.0","code":98,"err":"version mismatch"}' + b" " * 4096,
        b'{"version":"1.0\\u002e0","code":98,"err":"version mismatch"}',
    ]
    for value in (marker, "1 " + marker, "1" * 129):
        malformed.append(json.dumps({"version": value, "code": 98, "err": "version mismatch"}).encode())
    for binary in (core, client):
        for response in malformed:
            fake(binary, response, 75)
    print("PASS", len(malformed), "ambiguous version replies per binary preserved uncertainty", flush=True)
    for binary in (core, client):
        result = fake(binary, mismatch, 5, required=True, restart=True)
        assert b"DAEMON_VERSION_MISMATCH" in result.stderr and not result.stdout
        assert not os.path.lexists(path + ".restart")
        assert fake(binary, frame(), 0, required=True).stdout == b"remote-ok\n"
        fake(binary, frame() + b"x", 75, required=True)
        absent = subprocess.run([binary, "sleep", "0"], env=dict(env, XYZLCU_DAEMON="1"),
                                capture_output=True, timeout=5)
        assert absent.returncode == 5 and not absent.stdout
    print("PASS required CLI and C client route, absence, mismatch and uncertain transport", flush=True)

    def call(name, args=None):
        request = {"jsonrpc": "2.0", "id": 8, "method": "tools/call",
                   "params": {"name": name, "arguments": args or {}}}
        return (json.dumps(request) + "\n").encode()

    def mcp_text(result, error):
        assert result.returncode == 0, result.returncode
        answer = json.loads(result.stdout)["result"]
        assert answer["isError"] is error and (not error or "structuredContent" not in answer)
        return "\n".join(item["text"] for item in answer["content"])

    def direct_mcp(payload, settings, *, error):
        return mcp_text(subprocess.run([core, "mcp"], input=payload, env=settings,
                                       capture_output=True, timeout=5), error)

    strict = dict(base_env, XYZLCU_DAEMON="1", XYZLCU_SOCKET=path, XYZLCU_SOCKET_TIMEOUT_MS="250")
    assert "MCP_DAEMON_REQUIRED" in direct_mcp(call("focus_status"), strict, error=True)
    named_strict = dict(base_env, XYZLCU_DAEMON="1", XYZLCU_SESSION="testdaemon")
    assert "MCP_DAEMON_ROUTE_CONFLICT" in direct_mcp(call("focus_status"), named_strict, error=True)
    assert "MCP_DAEMON_ROUTE_CONFLICT" in direct_mcp(call("xyzlcu", {"args": ["capabilities"]}), strict, error=True)
    payload = call("batch", {"steps": ["ocr --query private-test-marker", "version"], "continue_on_error": True})
    body = direct_mcp(payload, strict, error=True)
    assert "MCP_DAEMON_REQUIRED" in body and "batch: 1 steps" in body and "private-test-marker" not in body
    assert "READ_ISOLATION_UNAVAILABLE" in direct_mcp(call("xyzlcu", {"args": ["find", "--role", "AXButton"]}),
                                                      dict(strict, XYZLCU_READ_ISOLATION_MS="300"), error=True)
    assert not os.path.lexists(path)
    for setting in (None, "0"):
        local = dict(base_env, XYZLCU_SOCKET=path)
        if setting is not None:
            local["XYZLCU_DAEMON"] = setting
        assert json.loads(direct_mcp(call("focus_status"), local, error=False))["active"] is False
    print("PASS missing strict MCP route, named and identity conflicts, isolated reads, private batch and local modes", flush=True)
    step = call("xyzlcu", {"args": ["sleep", "0"]})
    for response, delay, reason in [(frame(), 0, "remote-ok"), (mismatch, 0, "MCP_DAEMON_REQUIRED"),
                                    (frame() + b"x", 0, "TRANSPORT_OUTCOME_UNCERTAIN"),
                                    (frame(), 0.65, "TRANSPORT_OUTCOME_UNCERTAIN")]:
        result = fake(core, response, 0, delay=delay, required=True, restart=True, mcp_input=step)
        assert reason in mcp_text(result, reason != "remote-ok") and not os.path.lexists(path + ".restart")
    two_steps = call("batch", {"steps": ["sleep 0", "version"], "continue_on_error": True})
    for response, reason in [(mismatch, "MCP_DAEMON_REQUIRED"), (b"broken", "TRANSPORT_OUTCOME_UNCERTAIN")]:
        body = mcp_text(fake(core, response, 0, required=True, mcp_input=two_steps), True)
        assert reason in body and "batch: 1 steps" in body
    print("PASS strict MCP one connection per command, mismatch, corrupt and late replies without local fallback", flush=True)
    # Real isolated daemon: reject a syntactically valid already-expired request.
    daemon_env = dict(base_env, XYZLCU_SOCKET=path, XYZLCU_DAEMON="0")
    daemon = subprocess.Popen([str(core), "serve"], env=daemon_env, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
    try:
        until=time.monotonic()+5
        while not os.path.exists(path):
            assert daemon.poll() is None, daemon.stderr.read()
            assert time.monotonic()<until
            time.sleep(.025)
        assert direct_mcp(step, dict(strict, XYZLCU_SOCKET_TIMEOUT_MS="3000"), error=False).strip() == "ok"
        print("PASS strict MCP with a matching disposable daemon", flush=True)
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
        def daemon_call(argv, *, wire=None, overrides=None, extra=None):
            req={"v":version,"proto":2,"argv":argv,"env":overrides or {}}
            if wire is not None: req["deadlineMonotonicMs"]=wire
            if extra: req.update(extra)
            with socket.socket(socket.AF_UNIX) as conn:
                conn.settimeout(5);conn.connect(path)
                conn.sendall(json.dumps(req).encode())
                conn.shutdown(socket.SHUT_WR)
                return unpack(recv_all(conn))
        def now_ms(): return time.clock_gettime_ns(time.CLOCK_MONOTONIC)//1_000_000
        for bad in (None, [], [1], [0,1,2], [0,True], ["0",1], [0,2**31], {"x":0,"y":0}):
            code,out,err,_=daemon_call(["version"],wire=now_ms()+3000,extra={"previousSharedPointer":bad})
            assert code==6 and not out and b"INVALID_POINTER_CHECKPOINT" in err,(code,out,err)
        code,out,err,_=daemon_call(["version"],extra={"previousSharedPointer":[0,0]})
        assert code==6 and not out and b"INVALID_POINTER_CHECKPOINT" in err,(code,out,err)
        assert daemon_call(["sleep","0"])[0:2]==(0,b"ok\n")
        print("PASS 9 malformed pointer checkpoints refused, next isolated request clean",flush=True)
        code,out,err,_=daemon_call(["__stop"],wire=1)
        assert code==75 and b"REQUEST_DEADLINE_EXPIRED" in err and daemon.poll() is None,(code,out,err)
        print("PASS expired stop does not terminate isolated daemon",flush=True)
        start=time.monotonic()
        code,out,err,_=daemon_call(["sleep","3000"],wire=now_ms()+250)
        assert code==75 and b"COMMAND_DEADLINE_EXPIRED" in err and time.monotonic()-start<1.5,(code,out,err)
        assert daemon_call(["sleep","0"])[0:2]==(0,b"ok\n")
        print("PASS inherited wire deadline bounds explicit sleep and next request resets",flush=True)
        start=time.monotonic()
        code,out,err,_=daemon_call(["sleep","3000"],wire=now_ms()+3000,overrides={"XYZLCU_COMMAND_TIMEOUT_MS":"100"})
        assert code==75 and b"COMMAND_DEADLINE_EXPIRED" in err and time.monotonic()-start<1.5,(code,out,err)
        assert daemon_call(["sleep","200"])[0:2]==(0,b"ok\n")
        print("PASS per-request deadline and environment do not leak into subsequent request",flush=True)
        from daemon_peer_fixture_checks import check_daemon_peers
        check_daemon_peers(path,version,daemon,daemon_call,now_ms,recv_all,unpack)
    finally:
        if daemon.poll() is None: daemon.terminate()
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
    command_env=dict(base_env,XYZLCU_DAEMON="0",XYZLCU_COMMAND_TIMEOUT_MS="100")
    for argv in (["sleep","3000"],["wait","3000"],["run","--continue-on-error","sleep 3000; version"]):
        start=time.monotonic()
        r=subprocess.run([str(core),*argv],env=command_env,capture_output=True,timeout=5)
        assert r.returncode==75 and b"COMMAND_DEADLINE_EXPIRED" in r.stderr and time.monotonic()-start<1.5,r
        assert b"0.15.0" not in r.stdout,r
    print("PASS direct sleep/wait and batch stop on cooperative command expiry",flush=True)
    for val in ("nan","inf","-1","2147483648"):
        r=subprocess.run([str(core),"sleep",val],env=command_env,capture_output=True,timeout=5)
        assert r.returncode==4,r
    print("PASS malformed sleep durations refuse without crash",flush=True)
print(f"PASS transport, command and batch checks including {len(peers)} development mismatch cases")
