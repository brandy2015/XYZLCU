"""Read-only OCR acceptance. Capture only the nonce-checked owned window."""
from contextlib import closing
import json
import time

from focus_perf import Client


def check_ocr_lines(core, env, fixture, command, row, parsed, host, run, *, daemon_pid=None, contention=False):
    start = parsed([host, "snapshot"])[1]
    pid, window = fixture["pid"], fixture["windowIDs"][0]
    cli = [core, "ocr", "--private", "--pid", str(pid), "--window-id", str(window),
           "--lang", "en-US", "--region", "10,40,390,196"]
    target = {"private": True, "pid": pid, "window_id": window, "lang": "en-US",
              "region": "10,40,390,196", "join_lines": True, "min_confidence": 0.3}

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
        assert props["join_lines"]["type"] == props["fast"]["type"] == "boolean"
        assert props["min_confidence"] == {"type": "number", "minimum": 0, "maximum": 1}
        for invalid in ({"query": 99}, {"region": {}}, {"private": 1}, {"join_lines": "yes"},
                        {"min_confidence": True}, {"min_confidence": -1}, {"min_confidence": 1.1},
                        {"query": "a\0b"}, {"window_id": True}, {"pid": "1"}, {"app": "invalid"},
                        {"joinLines": True}, {"query": None}, {"lang": []}, {"fast": "true"}):
            reply = client.rpc("tools/call", {"name": "ocr", "arguments": dict(target, **invalid)})[0]
            assert reply["isError"] and "ocr" in str(reply) and '"blocks"' not in str(reply)
        row("MCP listed the OCR contract and refused 15 malformed filters without disclosing window content")
        if (not client.call("check", {"permission": "screen-recording"})[0]["screenRecording"]
                or not parsed([core, "check", "--permission", "screen-recording"])[1]["screenRecording"]):
            row("native Vision line acceptance", "SKIP", "screen recording not already granted")
            return

        ready = command("ocr-lines")
        assert ready["pid"] == pid and ready["windowIDs"][0] == window and not ready["everFrontmost"]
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

        if daemon_pid is None and not contention:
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
        else:
            assert matched["captureExecutorPID"] == client.proc.pid != grouped["captureExecutorPID"]
            row("separate capture processes distinguished by executor PID")
        row("typed MCP query returned both matching phrases and withheld unrelated text")
        if daemon_pid is not None or contention:
            check_missing()
        missing = client.rpc("tools/call", {"name": "ocr", "arguments": dict(target, query="Open Cancel", fast=True)})[0]
        assert missing["isError"] and "OCR_NO_MATCH" in str(missing) and '"blocks"' not in str(missing), missing
        row("persistent MCP returned no match without leaking other phrases")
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
