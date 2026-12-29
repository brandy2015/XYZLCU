"""Focus acceptance checks for the disposable two-window identity fixture."""
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time


def check_diff_retry(core, env, fixture, fixture_command, row):
    from focus_perf import Client
    client = Client(core, env)
    try:
        window = fixture["windowIDs"][0]
        client.call("focus", {"action": "start", "pid": fixture["pid"], "window_id": window, "no_border": True})

        def capture(max_side=None):
            args = {"diff": True, "scale": 1}
            if max_side is not None:
                args["max_side"] = max_side
            result = client.call("screenshot", args)[0]
            assert result["windowId"] == window and result["pid"] == fixture["pid"]
            return result

        fixture_command("front-first")
        fixture_command("marker-red")
        time.sleep(0.15)
        assert capture()["diff"]["baseline"]
        assert capture(160)["diff"]["baseline"]
        sizes = [capture(limit).get("bytes", 0) for limit in (None, 160, None, 160)]
        row("alternating full and thumbnail diff requests reuse their baselines",
            "PASS" if sizes == [0, 0, 0, 0] else "FAIL", f"image bytes returned: {sizes}")

        # Establish the native baseline again, independently of thumbnail reuse.
        capture()
        fixture_command("marker-green")
        time.sleep(0.15)
        path = Path(env["XYZLCU_SOCKET"]).parent / "missing-directory" / "capture.png"
        reply = client.rpc("tools/call", {"name": "xyzlcu", "arguments": {
            "args": ["screenshot", "--diff", "--scale", "1", "--out", str(path)]}})[0]
        assert reply["isError"] and path.name in str(reply["content"]), reply
        retry = capture()
        assert not retry["diff"].get("baseline"), retry
        row("retry after a failed export returns the missed change",
            "PASS" if retry["diff"]["changed"] and retry["pixelWidth"] > 0 else "FAIL",
            f"changed={retry['diff']['changed']}, image bytes={retry.get('bytes', 0)}")
        assert not capture()["diff"]["changed"]
        assert not fixture_command("refresh")["everFrontmost"]
    finally:
        try:
            client.call("focus", {"action": "stop"})
        finally:
            client.close()


def check_border_fallback(core, env, pid, windows, row):
    from focus_perf import Client

    with tempfile.TemporaryDirectory(dir=Path(env["XYZLCU_SOCKET"]).parent) as tmp:
        directory = Path(tmp)
        private_core = directory / "xyzlcu-core"
        shutil.copy2(core, private_core)
        isolated = dict(env, XYZLCU_SOCKET=str(directory / "unused.sock"))
        client = Client(private_core, isolated)
        try:
            # The already-running MCP remains usable. Its private executable
            # cannot be launched a second time to draw a border.
            private_core.chmod(0o600)
            previous_session = None
            for window, action in ((windows[0], "start"), (windows[1], "switch")):
                report = client.call("focus", {"action": action, "window_id": window})[0]
                status = json.loads(subprocess.check_output([core, "focus", "status"], env=isolated))
                for result in (report, status):
                    assert result["active"] and result["available"] and result["pid"] == pid, result
                    assert result["windowId"] == window and result["session"] == report["session"], result
                    assert result["borderRequested"] and not result["borderRunning"], result
                    assert result["borderStatus"] == "unavailable" and "borderPID" not in result, result
                assert report["session"] != previous_session
                previous_session = report["session"]
            if client.call("check", {"permission": "accessibility"})[0]["accessibility"]:
                observation = client.call("observe", {"snapshot": True})[0]
                assert observation["pid"] == pid and observation["windowId"] == windows[1], observation
            row("start and switch retain a usable target when the border executable cannot launch")
            assert client.call("focus", {"action": "stop"})[0]["stopped"]
            # Only the test socket directory becomes read-only. The pre-existing
            # mutation lock still opens, but publishing a new binding must fail.
            directory.chmod(0o500)
            try:
                failure = client.rpc("tools/call", {"name": "focus", "arguments": {
                    "action": "start", "window_id": windows[0]}})[0]
                assert failure["isError"] and "Cannot persist window lock" in str(failure["content"]), failure
            finally:
                directory.chmod(0o700)
            assert not client.call("focus_status", {})[0]["active"]
            row("a window binding that cannot be saved still fails")
        finally:
            client.close()


def check_focus(core, host, fixture, parsed, fixture_command, state, row, env):
    # Production overlays are hidden from screen capture (sharingType = .none).
    # This suite verifies the focus border pixels, so let its helper processes
    # inherit the debug opt-in that keeps overlays visible to capture.
    env["XYZLCU_OVERLAY_IN_CAPTURE"] = "1"
    pid = fixture["pid"]
    window = fixture["windowIDs"][0]
    target = ["--pid", str(pid), "--window-id", str(window)]

    def cli(*args):
        return parsed([core, *args])[1]

    def switch_mcp(window_id):
        request = {"jsonrpc": "2.0", "id": 1, "method": "tools/call",
                   "params": {"name": "focus", "arguments": {"action": "switch", "window_id": window_id}}}
        reply = subprocess.run([core, "mcp"], input=json.dumps(request) + "\n", env=env,
                               capture_output=True, text=True, timeout=10, check=True)
        result = json.loads(reply.stdout)["result"]
        assert not result["isError"], result
        return json.loads(result["content"][0]["text"])

    def denied(*args):
        proc, result = parsed([core, *args], allow_failure=True)
        assert proc.returncode != 0 and result.get("ok") is False, (args, result)
        assert not result.get("globalEventsCreated") and not result.get("globalEventsPosted"), result
        return result

    fixture_command("front-first")
    before = parsed([host, "snapshot"])[1]
    assert cli("focus", "status")["active"] is False
    focused = cli("focus", "start", *target)
    try:
        assert focused["active"] and focused["windowId"] == window and focused["pid"] == pid, focused
        assert focused["borderRunning"] and focused["borderStatus"] == "running" and focused["borderPID"] > 0, focused
        row("focus binds one of two owned windows and starts its border")
        helper = focused["borderPID"]

        def attached():
            frames = parsed([host, "frames", str(pid), str(helper), str(window)])[1]["windows"]
            target_index = next((i for i, w in enumerate(frames) if w["id"] == window), None)
            return target_index is not None and any(
                w["pid"] == helper and w["bounds"] == frames[target_index]["bounds"]
                for w in frames[:target_index])

        def until(condition):
            deadline = time.monotonic() + 2.5
            while time.monotonic() < deadline:
                if condition():
                    return True
                time.sleep(0.1)
            return False

        if until(attached):
            frames = parsed([host, "frames", str(pid), str(helper), str(window)])[1]["windows"]
            panel = next(w["id"] for w in frames if w["pid"] == helper)
            pixels = parsed([host, "border-pixels", str(helper), str(panel)])[1]
            assert pixels["status"] in ("PASS", "SKIP"), pixels
            row("border pixels, transparent interior and motion setting", pixels["status"], str(pixels))
            fixture_command("move-first")
            if not until(attached):
                frames = parsed([host, "frames", str(pid), str(helper), str(window)])[1]
                raise AssertionError(f"border did not track the fixture after moving: {frames}, {cli('focus', 'status')}")
            fixture_command("resize-first")
            assert until(attached), "border did not resize with the fixture"
            fixture_command("hide-first")
            assert until(lambda: all(w["pid"] != helper for w in
                parsed([host, "frames", str(pid), str(helper), str(window)])[1]["windows"])), "border still visible"
            fixture_command("front-first")
            if not until(attached):
                frames = parsed([host, "frames", str(pid), str(helper), str(window)])[1]
                raise AssertionError(f"border did not resume: {frames}, {cli('focus', 'status')}")
            row("border follows window geometry, hides with it and returns above it")
        else:
            row("border geometry", "SKIP", "panel could not be observed on an unobscured fixture")

        # Incomplete move is harmless even if the new policy regresses.
        refusal = denied("move", "--allow-global")
        assert refusal.get("code") == "FOCUS_SCOPE_REFUSED", refusal
        denied("find", "--pid", str(pid), "--window", fixture["titles"][1])
        assert cli("focus", "status")["session"] == focused["session"]
        row("global override and conflicting window selection refuse without retargeting")

        if cli("check")["accessibility"]:
            labels = cli("find", "--role", "AXStaticText", "--all")["matches"]
            assert len(labels) >= 2, labels  # Nonce label and clickable card caption.
            second = cli("find", "--role", "AXStaticText", "--index", "2")
            assert all(second.get(k) == labels[1].get(k) for k in ("title", "frame", "enabled", "focused")), second
            assert all(k in second for k in ("enabled", "focused")), second
            captions = cli("press", "--role", "AXButton", "--title", "Fixture counter", "--list")
            assert captions["count"] == 1 and captions["candidates"][0]["index"] == 1, captions
            assert cli("wait-text", "Open fixture card", "--timeout", "0")["found"]
            row("AX lookup preserves match order, result metadata and descendant text")
            marker = "Focus " + fixture["runID"]
            cli("set-text", "--via", "ax", "--role", "AXTextField", marker)
            changed = fixture_command("refresh")
            assert changed["text"] == [marker, fixture["text"][1]], changed
            cli("press", "--role", "AXButton", "--title", "Fixture counter")
            assert until(lambda: state()["counter"] == fixture["counter"] + 1), "button press missed fixture"
            assert not changed["everFrontmost"], changed
            row("background AX edit and button press reach the selected window")
            from focus_perf import Client
            client = Client(core, env)
            try:
                for role, action in (("AXButton", "press"), ("AXTextField", "set_text")):
                    obs = client.call("observe", {})[0]
                    assert not obs["resourcePartial"] and not obs["truncated"]
                    matches = [e for e in obs["elements"] if e["role"] == role and e["enabled"]
                               and e["pid"] == pid and e["windowId"] == window
                               and (role != "AXButton" or e["title"] == "Fixture counter")]
                    assert len(matches) == 1, matches
                    args = {"ref": matches[0]["ref"], "action": action}
                    if action == "set_text":
                        args["text"] = marker + " compact"
                    preview = client.call("dry_run", args)[0]
                    assert not preview["dispatched"] and preview["target"]["windowId"] == window
                    receipt = client.call("act", args)[0]
                    assert receipt["dispatched"] and receipt["verified"], receipt
                    changed = fixture_command("refresh")
                    assert changed["counter"] == fixture["counter"] + 2 and not changed["everFrontmost"], changed
                    assert changed["text"] == [args.get("text", marker), fixture["text"][1]], changed
                    row("focused compact " + action + " ran once without reacquiring its own lock")
            finally:
                client.close()
            caption = ["click-el", "--role", "AXStaticText", "--title", "Open fixture card"]
            result = cli(*caption)
            assert result["route"] == "ax-ancestor-press" and result["windowId"] == window, result
            assert fixture_command("refresh")["cardPresses"] == [1, 0], "card press reached wrong window"
            denied(*caption, "--double")
            denied(*caption, "--click")
            assert fixture_command("refresh")["cardPresses"] == [1, 0], "unsupported click performed a partial press"
            row("clicking the card caption presses only its containing card in the selected window")
        else:
            row("background AX edit", "SKIP", "Accessibility preflight is false for this executor")

        fixture_command("replace-window")
        assert until(lambda: not cli("focus", "status")["available"]), "closed window still reported available"
        gone = cli("focus", "status")
        assert gone["active"] and not gone["available"], gone
        denied("observe")
        stale_click = denied("click-el", "--role", "AXStaticText", "--title", "Open fixture card")
        assert stale_click.get("code") == "FOCUS_TARGET_UNAVAILABLE", stale_click
        assert fixture_command("refresh")["cardPresses"] == [0, 0]
        assert cli("focus", "status")["windowId"] == window
        row("closed window stays bound and operations refuse")
        denied("focus", "switch", "--window-id", str(window))
        assert cli("focus", "status")["session"] == focused["session"]
        second = fixture["windowIDs"][1]
        switched = switch_mcp(second)
        assert switched["session"] != focused["session"] and switched["windowId"] == second, switched
        assert switched["available"] and switched["borderRunning"], switched
        same = cli("focus", "switch", "--window-id", str(second))
        assert (same["session"], same["borderPID"]) == (switched["session"], switched["borderPID"]), same
        denied("focus", "switch", "--window-id", str(window))
        assert cli("focus", "status")["session"] == switched["session"]
        row("switch recovers a closed target, preserves a live selection on error and reuses the border on retry")
        if cli("check")["accessibility"]:
            prior_text = fixture_command("refresh")["text"]
            marker = "Switched " + fixture["runID"]
            cli("set-text", "--via", "ax", "--role", "AXTextField", marker)
            assert fixture_command("refresh")["text"] == [prior_text[0], marker]
            row("background input after an MCP switch changes only the second window")
        new_first = state()["windowIDs"][0]
        rebound = cli("focus", "switch", "--window-id", str(new_first))
        assert rebound["windowId"] == new_first and rebound["borderRunning"], rebound
        old_helper = switched["borderPID"]
        assert until(lambda: all(w["pid"] != old_helper for w in
            parsed([host, "frames", str(pid), str(old_helper), str(second)])[1]["windows"]))
        row("switch between live windows removes the previous border")
        after = parsed([host, "snapshot"])[1]
        observed = fixture_command("refresh")
        helpers = {helper, old_helper, rebound["borderPID"]}
        assert not observed["everFrontmost"] and helpers.isdisjoint(observed["foregroundPIDs"]), observed
        assert after["frontmostPID"] not in helpers
        if all(before[k] == after[k] for k in ("pointerX", "pointerY", "frontmostPID")):
            row("pointer and foreground unchanged across focus operations")
        else:
            row("pointer and foreground comparison", "SKIP", "desktop changed externally during the fixture")
    finally:
        cli("focus", "stop")
    assert not cli("focus", "status")["active"]
    next_session = cli("focus", "start", "--no-border", "--window-id", str(fixture["windowIDs"][1]))
    try:
        assert next_session["active"] and not next_session["borderRunning"] and next_session["borderStatus"] == "disabled", next_session
        new_first = state()["windowIDs"][0]
        switched = cli("focus", "switch", "--window-id", str(new_first))
        assert switched["windowId"] == new_first and not switched["borderRequested"] and not switched["borderRunning"], switched
        row("switch between live windows inherits disabled border")
    finally:
        cli("focus", "stop")
    row("stop releases the session and another window can be selected without a border")
    check_border_fallback(core, env, pid, state()["windowIDs"], row)


def check_focus_reads(core, host, fixture, parsed, fixture_command, state, row, env, wait_for):
    """A resident MCP reader and a separate CLI share the same focus binding."""
    from concurrent.futures import ThreadPoolExecutor
    from focus_perf import Client
    first, second = fixture["windowIDs"]
    pid = str(fixture["pid"])

    def cli(*args):
        return parsed([core, *args])[1]

    def switch(window):
        return cli("focus", "switch", "--window-id", str(window))

    client = Client(core, env)
    def raw(*args):
        result = client.rpc("tools/call", {"name": "xyzlcu", "arguments": {"args": args}})[0]
        return result["isError"], result["content"][0]["text"]

    def field_ref():
        error, tree = raw("ax", "--compact", "--focus", "window")
        assert not error, tree
        return re.search(r"^\[(\d+)\] TextField\b", tree, re.MULTILINE)[1]

    def expect_refused(name, ref):
        error, body = raw("value", "--pid", pid, "--ref", ref)
        row(name, "PASS" if error and "ref" in body.lower() else "FAIL", body[:150] if not error else "")

    before = parsed([host, "snapshot"])[1]
    try:
        cli("focus", "start", "--window-id", str(first), "--no-border")
        original = field_ref()
        assert not raw("value", "--pid", pid, "--ref", original)[0]
        switch(second)
        switch(first)
        expect_refused("old compact reference rejected after external switch away and back", original)
        fresh = field_ref()
        assert not raw("value", "--pid", pid, "--ref", fresh)[0]
        cli("focus", "stop")
        expect_refused("focused reference rejected after external stop", fresh)
        cli("focus", "start", "--window-id", str(first), "--no-border")
        watched = fixture_command("watch-first-read")["cardReadCount"]
        # The app acknowledges the first search before the other process changes
        # the binding. Only then is the requested button added to the old window.
        with subprocess.Popen([core, "wait", "--role", "AXButton", "--title", "Item 1",
                               "--timeout", "8"], env=env, stdout=subprocess.PIPE,
                              stderr=subprocess.PIPE, text=True) as waiting:
            wait_for(lambda: state().get("cardReadCount", 0) > watched, "wait did not read the first window")
            switch(second)
            fixture_command("populate-list")
            output, _ = waiting.communicate(timeout=10)
            result = json.loads(output)
        refused = waiting.returncode != 0 and result.get("code") == "FOCUS_TARGET_UNAVAILABLE"
        row("pending wait discards a match added to its old window after switching",
            "PASS" if refused else "FAIL", "" if refused else output[:170])
        assert cli("focus", "status")["windowId"] == second
        switch(first)
        options = dict(delta=True, guard_refs=True)
        baseline = client.call("observe", options)[0]
        assert baseline["windowId"] == first and baseline["refsAvailable"]
        watched = fixture_command("watch-first-read")["cardReadCount"]
        args = dict(options, since=baseline["snapshot"], wait_change_ms=2_000)
        with ThreadPoolExecutor(max_workers=1) as pool:
            pending = pool.submit(client.rpc, "tools/call", {"name": "observe", "arguments": args})
            wait_for(lambda: state().get("cardReadCount", 0) > watched, "delta wait did not read the first window")
            assert switch(second)["windowId"] == second
            reply = pending.result(timeout=8)[0]
        text = reply["content"][0]["text"]
        assert reply["isError"] and "FOCUS_TARGET_UNAVAILABLE" in text, text[:130]
        assert all(s not in text for s in [fixture["runID"], "Owned fixture text", baseline["snapshot"],
                                            baseline["elements"][0]["ref"], '"elements"', '"summary"'])
        assert cli("focus", "status")["windowId"] == second
        row("MCP delta wait suppressed all intermediate views when another client switched the binding")
        for args in [("observe",), ("ax", "--depth", "12")]:
            switch(first)
            watched = fixture_command("pause-first-read")["cardReadCount"]
            with subprocess.Popen([core, *args], env=env, stdout=subprocess.PIPE,
                                  stderr=subprocess.PIPE, text=True) as reading:
                try:
                    wait_for(lambda: state().get("cardReadCount", 0) > watched, "read did not reach fixture card")
                    switch(second)
                finally:
                    (Path(env["XYZLCU_SOCKET"]).parent / f"release-read-{watched+1}").touch()
                output, _ = reading.communicate(timeout=8)
            refused = (reading.returncode != 0 and "FOCUS_TARGET_UNAVAILABLE" in output and
                       fixture["runID"] not in output and "Owned fixture text" not in output)
            row(f"{args[0]} suppresses the old window's output when switched mid-read",
                "PASS" if refused else "FAIL", "" if refused else output[:100])
    finally:
        client.close()
        cli("focus", "stop")
    after = parsed([host, "snapshot"])[1]
    assert not fixture_command("refresh")["everFrontmost"]
    still = all(before[k] == after[k] for k in ("pointerX", "pointerY", "frontmostPID"))
    row("focused read checks preserve foreground and pointer", "PASS" if still else "SKIP",
        "" if still else "desktop changed externally while the fixture was open")
