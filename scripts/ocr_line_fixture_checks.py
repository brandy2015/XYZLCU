"""Read-only OCR acceptance. Capture only the nonce-checked owned window."""
from contextlib import closing
import fcntl
import json
import os
from pathlib import Path
import subprocess
import time

from focus_perf import Client


def check_one_shot_scope(core, env, client, target, row, run):
    pid = target["pid"]
    window = target["window_id"]
    arguments = dict(target, query="private-ocr-nonce", fast=True)

    def deny(candidate, expected, **overrides):
        result = candidate.rpc("tools/call", {"name": "ocr", "arguments": dict(arguments, **overrides)})[0]
        assert result["isError"] and expected in str(result), (expected, result.get("isError"))
        assert not any(token in str(result) for token in ("private-ocr-nonce", "blocks", "Save As"))

    # Use the owned window but supply this test's PID. No other window can
    # be selected by title or app name and no capture should be attempted.
    deny(client, "OCR_ONE_SHOT_TARGET_CHANGED", pid=os.getpid())
    deny(client, "OCR_INVALID_REGION", region="0,0,999999,999999")
    invalid = run([core, "__ocr-one-shot-v1"])
    assert invalid.returncode == 6 and not invalid.stdout
    row("private entry refused a non-core parent and a mismatched window owner was rejected")
    with closing(Client(core, dict(env, XYZLCU_LANE="other"))) as lane:
        deny(lane, "OCR_ONE_SHOT_SCOPE")
    auto = dict(env)
    del auto["XYZLCU_DAEMON"]
    with closing(Client(core, auto)) as automatic:
        deny(automatic, "OCR_ONE_SHOT_SCOPE")
    named = dict(env, XYZLCU_SESSION="ocr-fixture")
    del named["XYZLCU_SOCKET"]
    with closing(Client(core, named)) as agent:
        assert "ocr" not in {tool["name"] for tool in agent.rpc("tools/list", {})[0]["tools"]}
        deny(agent, "OCR_ONE_SHOT_SCOPE")
    row("one-shot reads refused a named session, non-default lane and implicit routing")

    if not client.call("check", {"permission": "accessibility"})[0]["accessibility"]:
        row("existing focus prevents one-shot capture", "SKIP", "no Accessibility grant")
        return
    assert not client.call("focus_status", {})[0]["active"]
    binding = client.call("focus", {"action": "start", "pid": pid, "window_id": window, "no_border": True})[0]
    try:
        assert binding["available"] and binding["session"] and binding["windowId"] == window
        deny(client, "OCR_ONE_SHOT_SCOPE")
    finally:
        current = client.call("focus_status", {})[0]
        if (current.get("session") == binding.get("session") and current.get("pid") == pid
                and current.get("windowId") == window and binding.get("session")):
            assert client.call("focus", {"action": "stop"})[0]["stopped"]
        else:
            raise AssertionError("the owned focus changed, leaving it untouched")
    row("active focus refused one-shot capture, exact original binding retained until explicit stop")


def check_one_shot_gates(env, client, target, row):
    home = Path(env["HOME"]).resolve(strict=True)
    assert home.name == "home" and home.parent.name.startswith("xyzlcu-identity-")
    assert Path(env["XYZLCU_SOCKET"]).parent.resolve() == home.parent
    gates = [(home.parent / "lock.json.mutation", "SESSION_TRANSACTION_BUSY"),
             (home / ".xyzlcu" / "transactions" / f"pid-{target['pid']}.lock", "APP_TRANSACTION_BUSY")]
    for path, expected in gates:
        assert path.is_file() and path.resolve() == path
        with path.open("r+") as held:
            fcntl.flock(held, fcntl.LOCK_EX | fcntl.LOCK_NB)
            arguments = dict(target, query="private-ocr-nonce", fast=True)
            denied = client.rpc("tools/call", {"name": "ocr", "arguments": arguments})[0]
            assert denied["isError"] and expected in str(denied)
            assert "private-ocr-nonce" not in str(denied) and "blocks" not in str(denied)
    row("one-shot reads retained distinct session and application contention denials")


def await_read_exit(client):
    # Observe only the disposable MCP server's own children. Never signal one.
    deadline = time.monotonic() + 8
    while time.monotonic() < deadline:
        assert client.proc.poll() is None
        check = subprocess.run(["/usr/bin/pgrep", "-P", str(client.proc.pid), "-x", "xyzlcu-core"],
                               capture_output=True, timeout=3)
        if check.returncode == 1 and not check.stderr:
            return
        assert check.returncode == 0
        time.sleep(0.05)
    raise AssertionError("one-shot child still observable at the end of the read fixture")


def check_ocr_lines(core, env, fixture, command, row, parsed, host, run, *,
                    daemon_pid=None, contention=False, one_shot=False):
    start = parsed([host, "snapshot"])[1]
    pid, window = fixture["pid"], fixture["windowIDs"][0]
    cli = [core, "ocr", "--private", "--pid", str(pid), "--window-id", str(window),
           "--lang", "en-US", "--region", "10,40,390,196"]
    target = {"private": True, "pid": pid, "window_id": window, "lang": "en-US",
              "region": "10,40,390,196", "join_lines": True, "min_confidence": 0.3}
    if one_shot:
        assert not contention and daemon_pid is None and env["XYZLCU_DAEMON"] == "0"
        target["one_shot"] = True

    def check_missing():
        missing, denied = parsed([*cli, "--fast", "--join-lines", "--query", "Open Cancel"],
                                 allow_failure=True, timeout=135)
        assert missing.returncode == 4 and denied["code"] == "OCR_NO_MATCH" and "blocks" not in denied, (
            missing.returncode, denied.get("code"), denied.get("error"), sorted(denied), denied.get("count"))
        row("cross-column CLI phrase query returned no match")

    for invalid in (["--contains"], ["--query", "line\nbreak"], ["--query", "x" * 4097]):
        result = run([*cli, "--join-lines", *invalid])
        reply = json.loads(result.stdout)
        assert result.returncode == 4 and reply["code"] == "OCR_LINES_INVALID_QUERY", reply.get("code")
        assert "blocks" not in reply
    row("CLI rejected malformed line queries before capture")
    for options, code in ((["--fast"], "OCR_FAST_LANGUAGE_REQUIRED"),
                          (["--fast", "--lang", "en-US,,fr-FR"], "OCR_INVALID_LANGUAGE"),
                          (["--fast", "--lang", "en-US", "--contains"], "OCR_LINES_INVALID_QUERY"),
                          (["--fast", "--lang", "en-US,zz-QQ"], "OCR_FAST_LANGUAGE_UNSUPPORTED")):
        rejected = run([core, "ocr", *options])
        error = json.loads(rejected.stdout)
        assert rejected.returncode == 4 and error["code"] == code and "blocks" not in error, error.get("code")
    row("fast mode requires explicit languages and refuses partial support before selecting a window")
    with closing(Client(core, env)) as client:
        tools = client.rpc("tools/list", {})[0]["tools"]
        tool, = [s for s in tools if s["name"] == "ocr"]
        assert tool["annotations"]["readOnlyHint"] and not tool["inputSchema"]["additionalProperties"]
        props = tool["inputSchema"]["properties"]
        assert props["join_lines"]["type"] == props["fast"]["type"] == props["one_shot"]["type"] == "boolean"
        assert props["min_confidence"] == {"type": "number", "minimum": 0, "maximum": 1}
        for invalid in ({"query": 99}, {"region": {}}, {"private": 1}, {"join_lines": "yes"},
                        {"min_confidence": True}, {"min_confidence": -1}, {"min_confidence": 1.1},
                        {"query": "a\0b"}, {"window_id": True}, {"pid": "1"}, {"app": "invalid"},
                        {"joinLines": True}, {"query": None}, {"lang": []}, {"fast": "true"}):
            reply = client.rpc("tools/call", {"name": "ocr", "arguments": dict(target, **invalid)})[0]
            assert reply["isError"] and "ocr" in str(reply) and '"blocks"' not in str(reply)
        row("MCP listed the OCR contract and refused 15 malformed filters without disclosing window content")
        if one_shot or daemon_pid is not None:
            private = dict(target, query="private-ocr-nonce", one_shot=True, fast=True)
            invalid = ([dict(private, **extra) for extra in (
                {"private": False}, {"join_lines": False}, {"one_shot": 1}, {"lane": "test"},
                {"allow_global": True}, {"allow_foreground": True}, {"query": "--app"},
                {"region": "10,40,1,-1"}, {"lang": "en-US,,fr-FR"})]
                       + [{k: v for k, v in private.items() if k != omit} for omit in ("pid", "window_id")])
            if daemon_pid is not None:
                invalid.append(private)
            for arguments in invalid:
                denied = client.rpc("tools/call", {"name": "ocr", "arguments": arguments})[0]
                assert denied["isError"] and "ocr" in str(denied) and "private-ocr-nonce" not in str(denied)
                assert "blocks" not in str(denied) and "sourceCount" not in str(denied)
            row("one-shot OCR refused incomplete, conflicting or non-private arguments without echoing filters")
        if (not client.call("check", {"permission": "screen-recording"})[0]["screenRecording"]
                or not parsed([core, "check", "--permission", "screen-recording"])[1]["screenRecording"]):
            row("native Vision line acceptance", "SKIP", "screen recording not already granted")
            return

        ready = command("ocr-lines")
        assert ready["pid"] == pid and ready["windowIDs"][0] == window and not ready["everFrontmost"]
        if one_shot:
            check_one_shot_scope(core, env, client, target, row, run)
        time.sleep(0.25)
        raw = parsed([*cli, "--fast"], timeout=135)[1]
        assert raw["schema"] == "xyzlcu-vision-ocr-v1" and "joinLines" not in raw
        assert raw["recognitionLevel"] == "fast"
        assert raw["pid"] == pid and raw["windowId"] == window and raw["private"]
        assert all("sourceIndices" not in b for b in raw["blocks"])
        row("ordinary private OCR kept its per-block contract",
            reason=f'{raw["count"]} blocks, {raw.get("timingMs", {})}')
        grouped = parsed([*cli, "--join-lines", "--fast"], timeout=135)[1]
        assert grouped["schema"] == "xyzlcu-vision-lines-v1" and grouped["readOnly"] and grouped["joinLines"]
        assert grouped["recognitionLevel"] == "fast"
        assert grouped["pid"] == pid and grouped["windowId"] == window
        assert grouped["private"] and not grouped["screenshotSentToLLM"]
        assert grouped["region"] == {"x": 10, "y": 40, "w": 390, "h": 196}
        lines = grouped["blocks"]
        indices = [i for b in lines for i in b["sourceIndices"]]
        assert len(indices) == len(set(indices)) and all(0 <= i < grouped["sourceCount"] for i in indices)
        assert all(b["confidence"] >= 0.3 and b["window"]["x"] >= 10 and b["window"]["y"] >= 40 for b in lines)
        phrases = [b for b in lines if b["text"].lower() == "save as"]
        diagnostic = [(b["text"], [round(b["window"][k], 1) for k in ("x", "y", "w", "h")],
                       b["sourceIndices"]) for b in lines]
        assert len(phrases) == 2, diagnostic
        assert {"open", "cancel"}.issubset({b["text"].lower() for b in lines}), diagnostic
        left, top, width, height = ready["windowFrames"][0]
        for line in lines:
            local, screen = line["window"], line["global"]
            assert abs(screen["x"] - local["x"] - left) < 0.001
            assert abs(screen["y"] - local["y"] - top) < 0.001
            assert local["x"] + local["w"] <= width and local["y"] + local["h"] <= height
        for word, start_x in (("open", 24), ("cancel", 266)):
            box, = [b["window"] for b in lines if b["text"].lower() == word]
            assert abs(box["x"] - start_x) < 10 and abs(box["cy"] - (height - 110)) < 12, diagnostic
        row("OCR word positions and window-to-global transforms agreed with AppKit")
        row("Vision preserved duplicate phrases and separated the wide column gap",
            reason=f'{grouped["sourceCount"]} sources, {len(lines)} rows')
        parts = sum(len(b["sourceIndices"]) > 1 for b in phrases)
        row("Vision produced and grouped separate word boxes", "PASS" if parts else "SKIP",
            f"{parts} split phrases" if parts else "Vision returned both phrases intact")

        if daemon_pid is None and not contention and not one_shot:
            # Isolated clients each own their capture context. Exercise CLI
            # first, then the persistent MCP client. Mixed modes test M → C.
            check_missing()
        matched = client.call("ocr", dict(target, query="save as", fast=True))[0]
        assert matched["recognitionLevel"] == "fast"
        assert matched["count"] == 2 and matched["query"] == "save as" and not matched["contains"]
        assert matched["minConfidence"] == 0.3 and matched["readOnly"] and "app" not in matched
        assert all(b["text"].lower() == "save as" for b in matched["blocks"])
        assert "Cancel" not in str(matched)
        if daemon_pid is not None:
            assert matched["captureExecutorPID"] == grouped["captureExecutorPID"] == daemon_pid
            row("CLI and MCP both reported the verified fixture daemon PID")
        elif one_shot:
            assert matched["oneShot"] and matched["captureProcessExited"]
            assert matched["captureExecutorPID"] not in (pid, client.proc.pid)
            assert client.proc.poll() is None
            assert not {"frontmostBefore", "frontmostAfter", "pointerBefore", "pointerAfter"}.intersection(matched)
            await_read_exit(client)
            row("the one-shot capture process exited while the original MCP channel stayed alive")
            check_one_shot_gates(env, client, target, row)
        else:
            assert matched["captureExecutorPID"] == client.proc.pid != grouped["captureExecutorPID"]
            row("separate capture processes distinguished by executor PID")
        row("typed MCP query returned both matching phrases and withheld unrelated text")
        if daemon_pid is not None or contention or one_shot:
            check_missing()
        missing = client.rpc("tools/call", {"name": "ocr", "arguments": dict(target, query="Open Cancel", fast=True)})[0]
        assert missing["isError"] and "OCR_NO_MATCH" in str(missing) and '"blocks"' not in str(missing), missing
        row("persistent MCP returned no match without leaking other phrases")
        if one_shot:
            for _ in range(2):
                current = command("refresh")
                assert current["runID"] == fixture["runID"] and current["windowIDs"][0] == window
                assert current["pid"] == pid and not current["everFrontmost"]
                result = client.call("ocr", dict(target, query="save as", fast=True))[0]
                assert result["count"] == 2 and result["private"] and result["captureProcessExited"]
                assert result["windowId"] == window and result["pid"] == pid
                assert result["captureExecutorPID"] not in (pid, client.proc.pid)
                independent = parsed([*cli, "--join-lines", "--fast", "--query", "save as"], timeout=20)[1]
                assert independent["windowId"] == window and independent["pid"] == pid
                assert independent["count"] == 2 and "oneShot" not in independent
                assert client.proc.poll() is None
            row("two further alternating MCP and CLI pairs independently matched both exact phrases")
            # The core keeps its own 120 s deadline. As for the CLI above,
            # let the test read its terminal reply even on a cold Vision start.
            args = dict(target, pid=float(pid), window_id=float(window))
            response, elapsed, _ = client.rpc("tools/call", {"name": "ocr", "arguments": args}, timeout=135)
            assert not response["isError"], "accurate OCR failed after %.1f ms" % elapsed
            accurate = json.loads(response["content"][-1]["text"])
            assert accurate["captureProcessExited"] and accurate["private"] and accurate["oneShot"]
            assert accurate["pid"] == pid and accurate["windowId"] == window and accurate["count"] >= 2
            assert "recognitionLevel" not in accurate and "query" not in accurate
            await_read_exit(client)
            row("independent accurate-mode read accepted exact integral identifiers and exited", reason=f"{elapsed:.1f} ms")
            # This is the last read. A timed-out operation must never be replayed.
            with closing(Client(core, dict(env, XYZLCU_COMMAND_TIMEOUT_MS="100"))) as limited:
                request = dict(target, query="Save As", fast=True)
                result, elapsed, _ = limited.rpc("tools/call", {"name": "ocr", "arguments": request})
                if result["isError"]:
                    assert "OCR_ONE_SHOT_TIMEOUT" in str(result) and "Save As" not in str(result)
                    assert "blocks" not in str(result)
                    assert limited.rpc("ping", {})[0] == {}
                    await_read_exit(limited)
                    row("100 ms budget withheld all results and preserved the parent channel",
                        reason=f"caller observed {elapsed:.1f} ms")
                else:
                    assert json.loads(result["content"][0]["text"])["captureProcessExited"]
                    row("one-shot timeout", "SKIP", "capture completed within the configured budget")
        if daemon_pid is not None:
            status = parsed([core, "serve", "--status"])[1]
            assert status["pid"] == daemon_pid and status["liveStreams"] == [] and status["diffBaselines"] == []
            row("same daemon reported no live streams or retained diff baselines")
    end = parsed([host, "snapshot"])[1]
    state = command("refresh")
    assert state["counter"] == 0 and not state["everFrontmost"] and state["text"] == fixture["text"]
    same = all(start[k] == end[k] for k in ("frontmostPID", "pointerX", "pointerY"))
    row("read-only fixture had no writes or foreground activation")
    row("OCR preserved external focus and pointer at endpoints", "PASS" if same else "SKIP",
        "" if same else "external desktop changed")
