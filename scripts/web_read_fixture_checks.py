"""Local WebKit only. Independent DOM counters check all dispatched operations."""
import fcntl
import json
from pathlib import Path
from focus_perf import Client


def check_web_read(core, env, fixture, command, state, row, wait_for):
    if not __debug__:
        raise RuntimeError("Run the fixture without -O")
    client = Client(core, env)
    wid = fixture["windowIDs"][0]
    session = None

    def call(tool, **params):
        return client.call(tool, params)[0]

    def error(tool, code, **params):
        result = client.rpc("tools/call", {"name": tool, "arguments": params})[0]
        assert result["isError"], tool
        payload = result["content"][0]["text"]
        assert code in payload, (code, payload[:250])
        return payload

    def counter():
        initial = state()["webRefreshSerial"]
        command("refresh-web")
        sample = wait_for(lambda: (s if (s := state())["webRefreshSerial"] > initial else None),
                          "independent web count")
        assert not sample["everFrontmost"]
        return sample["webSelectionCount"], sample["webToggleCount"]

    def current(title, marker):
        view = call("observe", wait_for=marker, stable_ms=200, timeout_ms=4500, snapshot=True, max=200)
        assert view["windowId"] == wid and not view["resourcePartial"] and not view["truncated"]
        web = view["web"]
        assert web["samples"] >= 3 and web["ready"] and "Below fold" in web["texts"], web
        matches = [e for e in view["elements"] if e["title"] == title and e["role"] == "AXButton"]
        assert len(matches) == 1 and matches[0]["windowId"] == wid
        return matches[0]["ref"]

    try:
        assert not call("focus_status")["active"] and not call("lock", status=True)["locked"]
        error("check", "FOCUS_SCOPE_REFUSED", permission="screen-recording", probe_window=True)
        command("populate-web-read")
        focus = call("focus", action="start", pid=fixture["pid"], window_id=wid, no_border=True)
        session = focus["session"]
        assert focus["available"] and focus["windowId"] == wid
        ref = current("Load totals", "Ready to test")
        assert counter() == (0, 0)
        row("stable focused WebKit observation includes below-fold static text")
        tree = client.parts("ax", dict(text=True, focus="web", max=250, depth=32))[0][0]["text"]
        assert "Load totals" in tree and "Fixture counter" not in tree, tree[:250]
        full = client.parts("ax", dict(focus="web", depth=32))[0][0]["text"]
        assert "Below fold" in full and "Fixture counter" not in full
        alias = client.parts("xyzlcu", dict(args=["dump", "--focus", "web", "--depth", "32"]))[0][0]["text"]
        assert "Below fold" in alias and "Fixture counter" not in alias
        row("AX web scope accepts text and max without a positional target, full tree stays scoped")
        info = call("check", permission="screen-recording")
        assert info["windowCapture"]["status"] in ["notTested", "preflightDenied", "previouslyDenied"]
        assert not info["windowCapture"]["attempted"] and not info["windowCapture"]["verified"]
        probe = call("check", permission="screen-recording", probe_window=True)
        capture = probe["windowCapture"]
        assert capture["windowId"] == wid and not any(k in probe for k in ["image", "path", "png", "data"])
        assert capture["verified"] == (capture["status"] == "verified")
        if capture["status"] == "denied":
            assert not probe["screenRecording"]
        row("focused memory-only capture probe", "PASS" if capture["verified"] else "SKIP", capture["status"])
        ref = current("Load totals", "Ready to test")
        args = dict(ref=ref, action="press", expected_title="Load totals", wait_for="Monthly downloads")
        error("act", "Invalid act", **dict(args, waitFor="misspelled"))
        error("act", "WEB_ACTION_TARGET_REQUIRED", **dict(args, expected_title="wrong"))
        error("act", "WEB_BASELINE_UNAVAILABLE", **dict(args, wait_for="Ready to test"))
        error("act", "ARGUMENT_ERROR", **dict(args, stable_ms=2000, timeout_ms=500))
        error("act", "Invalid stable_ms", **dict(args, stable_ms=True))
        assert counter() == (0, 0)
        row("wrong label, existing marker and invalid options refuse before dispatch")
        work = Path(fixture["bundlePath"]).parent
        assert work.name.startswith("xyzlcu-identity-") and Path(env["HOME"]) == work / "home"
        assert Path(env["XYZLCU_SOCKET"]).parent == work
        gates = [(work / "lock.json.mutation", "SESSION_TRANSACTION_BUSY"),
                 (work / "home/.xyzlcu/transactions" / f"pid-{fixture['pid']}.lock", "APP_TRANSACTION_BUSY")]
        for path, code in gates:
            assert path.resolve(strict=True) == path
            with path.open("r+") as gate:
                fcntl.flock(gate, fcntl.LOCK_EX | fcntl.LOCK_NB)
                error("act", code, **args)
            assert counter() == (0, 0) and call("focus_status")["session"] == session
            ref = current("Load totals", "Ready to test")
            args["ref"] = ref
        row("real competing session and app gates deny before dispatch, fresh observation after each")
        check = call("dry_run", ref=ref, action="press")
        assert check["target"]["title"] == "Load totals" and not check["dispatched"]
        result = call("act", **args, min_texts=3, stable_ms=450)
        assert result["dispatched"] and result["verified"] and not result["businessVerified"]
        assert result["web"]["windowId"] == wid and result["web"]["samples"] >= 3
        assert "42 downloads" in result["web"]["texts"] and "0 pending" not in result["web"]["texts"]
        assert counter() == (1, 0)
        row("single reviewed press waits through placeholder, independent DOM count one")
        ref = current("No report", "42 downloads")
        err = error("act", "WEB_RESULT_UNCERTAIN", ref=ref, action="press", expected_title="No report",
                    wait_for="never published", stable_ms=150, timeout_ms=650)
        receipt, _ = json.JSONDecoder().raw_decode(err)
        assert receipt["dispatched"] and not receipt["verified"] and not receipt["retrySafe"]
        assert receipt["cause"] == "WEB_READ_TIMEOUT" and counter() == (1, 1)
        error("observe", "WEB_READ_TIMEOUT", wait_for="never published", stable_ms=150, timeout_ms=450)
        error("act", "No compact ref", ref=ref)
        assert counter() == (1, 1)
        row("post-dispatch timeout retains uncertainty, no replay and no later false match")
    finally:
        try:
            status = call("focus_status")
            if session and status.get("session") == session and status.get("windowId") == wid:
                assert call("focus", action="stop")["stopped"]
        finally:
            client.close()
