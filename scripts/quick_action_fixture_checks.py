"""CLI and persistent MCP acceptance against the two private AppKit windows.

Only XYZLCU_TEST_CODEX=1 adds two live planning requests. Its mutually
exclusive rehearsal, XYZLCU_TEST_SAMPLE_PLAN=1, links the fixed local
planner instead. Both run the same owned controls, with a separate
confirmation for two presses and for stopping after one of three.
"""
import json
import os
import plistlib
import shutil
import subprocess
import time
from pathlib import Path
from focus_perf import Client, percentiles
from quick_action_mcp_contract_tests import check_contract
from quick_action_scope_checks import check_scope


def check_window_ocr(core, parsed, row, preview, env, fixture, command, state, wait_for):
    _, permission = parsed([core, "check", "--permission", "screen-recording"])
    if permission.get("screenRecording") is not True:
        row("owned window OCR", "SKIP", "screen recording unavailable")
        raise RuntimeError("BLOCKED: Quick Actions OCR acceptance needs existing Screen Recording access")
    # An AX miss allows OCR only on this owned window. Observe the provider
    # read before closing the panel pipe. This does not establish which phase
    # was running at close or that Vision stopped immediately.
    observed = command("watch-first-read")["cardReadCount"] + 1
    lookup = [core, "locate", "--background", "--pid", str(fixture["pid"]), "--window-id",
              str(fixture["windowIDs"][0]), "--exact", "--text", "absent-" + fixture["runID"]]
    with subprocess.Popen(lookup, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                          text=True, env=dict(env, XYZLCU_QUICK_PIPE="1", XYZLCU_COMMAND_TIMEOUT_MS="75000")) as child:
        try:
            wait_for(lambda: state().get("cardReadCount") == observed, "lookup never inspected owner")
            time.sleep(0.35)
        finally:
            closed = time.monotonic()
            child.stdin.close()
            child.stdin = None
        output, _ = child.communicate(timeout=90)
        receipt = json.loads(output)
        assert not {"blocks", "match", "clicked", "pointed"}.intersection(receipt)
        if child.returncode == 4 and receipt.get("code") == "LOCATE_NOT_FOUND":
            row("stop OCR-enabled lookup", "SKIP", "lookup completed before stop")
        else:
            assert child.returncode == 6 and receipt.get("code") == "QUICK_ACTION_STOPPED", receipt
            row("OCR-enabled lookup returns no results after stop",
                reason=json.dumps({"ms_after_pipe_close": round((time.monotonic() - closed) * 1000)}))
    args = [core, "ocr", "--private", "--pid", str(preview["pid"]), "--window-id", str(preview["windowId"]),
            "--lang", "en-US"]
    origin = [preview["global"][k] - preview["window"]["c" + k] for k in ("x", "y")]
    region = ",".join(str(int(preview["window"][k])) for k in ("x", "y", "w", "h"))
    for name, flags in (("full", []), ("region", ["--region", region])):
        started = time.monotonic()
        _, receipt = parsed([*args, *flags], timeout=135)
        elapsed = round(1000 * (time.monotonic() - started))
        assert receipt["private"] and receipt["windowId"] == preview["windowId"]
        assert receipt["pid"] == preview["pid"] and receipt["engine"] == "VNRecognizeTextRequest"
        hits = [b for b in receipt["blocks"] if "fixture counter" in b["text"].lower()]
        assert len(hits) == 1, (name, "unexpected button count", len(hits))
        hit = hits[0]
        delta = [round(hit["global"][k] - hit["window"][k] - expected, 2)
                 for k, expected in zip(("x", "y"), origin)]
        assert all(abs(v) < 1 for v in delta), (name, "window-coordinate offset", delta)
        for k in ("x", "y"):
            assert abs(hit["global"]["c" + k] - preview["global"][k]) <= 12, (name, "miss", k)
        phases = receipt["timingMs"]
        assert set(phases) == {"capture", "preparation", "recognition"} and min(phases.values()) >= 0
        row("private SCK and Vision " + name + " match the independently located button",
            reason=json.dumps(dict(phases, cli=elapsed)))
    refused, receipt = parsed([*args, "--region", "9999,9999,42,42"], allow_failure=True)
    assert refused.returncode == 4 and receipt["code"] == "OCR_INVALID_REGION" and "blocks" not in receipt
    row("out-of-window private region returns no OCR blocks")


def check_interrupted_press(core, env, fixture, command, state, wait_for, parsed, row, check_count):
    # The fixture blocks in the middle of AX traversal. This proves the
    # request passed its initial pipe check before we close the writer.
    pid, first = fixture["pid"], fixture["windowIDs"][0]
    args = ["--background", "--pid", str(pid), "--window-id", str(first),
            "--text", "Fixture counter", "--exact", "--ax-only"]
    _, preview = parsed([core, "locate", *args])
    assert preview["pid"] == pid and preview["windowId"] == first and preview["canPress"]
    count = command("pause-first-read")["cardReadCount"] + 1
    release = Path(fixture["bundlePath"]).parent / f"release-read-{count}"
    with subprocess.Popen([core, "locate-click", *args, "--expect-match", preview["match"]],
                          stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                          env=dict(env, XYZLCU_QUICK_PIPE="1", XYZLCU_COMMAND_TIMEOUT_MS="6000"),
                          text=True) as child:
        try:
            wait_for(lambda: state().get("cardReadCount") == count, "no in-flight AX read", seconds=1.5)
            assert child.poll() is None and state()["counter"] == fixture["counter"] + 2
        finally:
            child.stdin.close()
            child.stdin = None
            release.touch(exist_ok=False)
        output, _ = child.communicate(timeout=12)
        receipt = json.loads(output)
        assert child.returncode == 6 and receipt.get("code") == "QUICK_ACTION_STOPPED", receipt
        assert receipt.get("globalEventsPosted") == 0 and not receipt.get("clicked")
    check_count(2)
    row("closing the panel pipe during an observed AX read prevents the reviewed press")


def check_expiring_press(core, env, fixture, command, state, wait_for, parsed, row, check_count):
    # Pin a valid review with 450 ms remaining, then keep the helper inside
    # the owned fixture's AX read across that exact deadline. No pipe closure.
    first = fixture["windowIDs"][0]
    args = ["--background", "--pid", str(fixture["pid"]), "--window-id", str(first),
            "--text", "Fixture counter", "--exact", "--ax-only"]
    _, preview = parsed([core, "locate", *args])
    assert preview["pid"] == fixture["pid"] and preview["windowId"] == first and preview["canPress"]
    count = command("pause-first-read")["cardReadCount"] + 1
    release = Path(fixture["bundlePath"]).parent / f"release-read-{count}"

    def tick():
        return time.clock_gettime(time.CLOCK_MONOTONIC)

    read_end, write_end = os.pipe()
    with os.fdopen(read_end, "rb") as reader, os.fdopen(write_end, "wb"):
        start = tick() - 19.55
        child_env = dict(env, XYZLCU_QUICK_PIPE="1", XYZLCU_QUICK_REVIEW_START=str(start),
                         XYZLCU_COMMAND_TIMEOUT_MS="6000")
        with subprocess.Popen([core, "locate-click", *args, "--expect-match", preview["match"]],
                              stdin=reader, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                              env=child_env, text=True) as child:
            try:
                wait_for(lambda: state().get("cardReadCount") == count, "no in-flight review read", seconds=1.5)
                observed = tick() - start
                assert child.poll() is None and 0 <= observed < 20
                assert state()["counter"] == fixture["counter"] + 2
                time.sleep(max(0, start + 20.03 - tick()))
                released = tick() - start
                assert released >= 20 and child.poll() is None
            finally:
                release.touch(exist_ok=False)
            output, _ = child.communicate(timeout=10)
            receipt = json.loads(output)
            assert child.returncode == 6 and receipt.get("code") == "QUICK_ACTION_EXPIRED", receipt
            assert receipt.get("globalEventsPosted") == 0 and not receipt.get("clicked")
    check_count(2)
    row("review expires during an observed AX read with an open pipe and no press",
        reason=json.dumps({"observed_ms": round(1000 * observed), "released_ms": round(1000 * released)}))


def paired_reads(core, baseline, env, fixture, row):
    """Compare identical positive reads, including exact window and button identity."""
    samples = [[], []]
    clients = []
    try:
        for path in (baseline, core):
            clients.append(Client(path, env))
        arguments = {"pid": fixture["pid"], "window_title": fixture["titles"][0], "background": True,
                     "role": "AXButton", "id": "xyzlcu-fixture-counter-0", "text": "Fixture counter"}
        for i in range(42):
            for j in ((0, 1) if i % 2 == 0 else (1, 0)):
                hit, ms, _ = clients[j].call("locate", arguments)
                assert hit["pid"] == arguments["pid"] and hit["windowId"] == fixture["windowIDs"][0]
                assert hit["source"] == "ax" and all(hit[k] == arguments[k] for k in ("role", "id", "text"))
                if i >= 2:
                    samples[j].append(ms)
        row("paired warm MCP locate, alternating order", reason=json.dumps(
            [{"version": c.version, **percentiles(values)} for c, values in zip(clients, samples)]))
    finally:
        for client in clients:
            client.close()


def exercise_panel(core, env, fixture, window, command):
    root = Path(__file__).resolve().parent.parent
    agent = root / "Integrations/AgentControlCenter"
    app = Path(fixture["bundlePath"]).parent / "QuickActionPanelFixture.app"
    out = app / "Contents/MacOS/QuickActionPanelFixture"
    out.parent.mkdir(parents=True)
    (app / "Contents/Info.plist").write_bytes(plistlib.dumps({
        "CFBundleIdentifier": "com.xyztech.xyzlcu.quick.panel-fixture",
        "CFBundleExecutable": out.name, "CFBundlePackageType": "APPL", "CFBundleVersion": "1",
        "LSUIElement": True, "NSHighResolutionCapable": True,
    }))
    shutil.copytree(agent / "Resources", app / "Contents/Resources")
    live_codex = env.get("XYZLCU_TEST_CODEX") == "1"
    sample_plan = env.get("XYZLCU_TEST_SAMPLE_PLAN") == "1"
    paired = live_codex or sample_plan
    sources = [agent / f"{name}.swift" for name in (
        "L10n", "QuickActionDock", "QuickActionView", "QuickActionTaskView", "QuickActionCompact",
        "QuickActionWindowSearch", "QuickActionController", "QuickActionClient",
        "QuickActionTextImport", "QuickActionTextEntry", "QuickActionWritingStyle", "QuickActionExcerptReview", "QuickActionCollection")]
    flags = []
    if live_codex:
        sources.extend(agent / f"{name}.swift" for name in ("QuickActionCodexRunner", "QuickActionCodexHost"))
    else:
        flags = ["-D", "XYZLCU_SAMPLE_PLAN" if sample_plan else "XYZLCU_OFFLINE_PANEL"]
    sources.extend(root / "Sources/IdentityProof" / f"{name}.swift" for name in (
        "QuickActionPolicy", "QuickCodexPlan", "QuickCodexDraft", "QuickTextSource", "QuickCodexEvents", "StrictJSON",
        "CommandDeadline", "OCRRecognitionBudget", "VisionOCRPolicy", "VisionTextRecognition", "QuickImageSource"))
    sources.append(root / "scripts/fixtures/QuickActionPanelFixture.swift")

    def run(argv, timeout=120):
        result = subprocess.run(argv, stdin=subprocess.DEVNULL, capture_output=True, env=env, timeout=timeout, text=True)
        assert result.returncode == 0, (argv[0], result.returncode, result.stderr[-1500:])
        return result
    run(["swiftc", "-swift-version", "6", "-parse-as-library", *flags, *sources, "-framework", "Security", "-o", out])
    run(["codesign", "--force", "--sign", "-", app])
    armed = command("pause-first-read")
    assert fixture["counter"] == 0 and armed["counter"] == 3
    result = run([out, core, str(fixture["pid"]), str(window), fixture["bundlePath"], fixture["runID"],
                  str(armed["counter"]), str(armed["cardReadCount"] + 1)], timeout=420 if live_codex else 120)
    assert "PASS: owned panel selected, stopped, reviewed and dispatched once" in result.stdout.splitlines()
    assert result.stdout.splitlines().count("PASS: workspace interrupted voice, pending review and hidden plan at 1/3") == int(not paired)
    controls = "PASS: old panel controls rejected on reopen and replacement, count remained 4 until fresh approval"
    assert result.stdout.splitlines().count(controls) == int(not paired)
    steps = "PASS: external target refused a step phrase and manual submission with no request"
    assert result.stdout.splitlines().count(steps) == int(not paired)
    automatic = "PASS: automatic progress never hides an external approval"
    assert result.stdout.splitlines().count(automatic) == int(not paired)
    blank = "PASS: blank external Codex input never inserted or planned an example"
    assert result.stdout.splitlines().count(blank) == int(not paired)
    draft_keys = "PASS: draft keys stayed local to writing, external target and proposal unchanged"
    assert result.stdout.splitlines().count(draft_keys) == int(not paired)
    for preview in (
        "PASS: external preview survived preference change, first press after at least 1550 ms, second interrupted",
        "PASS: replacing the displayed plan during an approved external preview prevented the first press",
        "PASS: real 19-second approval wait plus extended preview expired before external dispatch",
    ):
        assert result.stdout.splitlines().count(preview) == int(not paired)
    image = "PASS: image intake unavailable on external target and during review"
    assert result.stdout.splitlines().count(image) == int(not paired)
    one_phrase = "PASS: one phrase unavailable at empty external input and at review"
    assert result.stdout.splitlines().count(one_phrase) == int(not paired)
    search = "PASS: window search cancelled the decoy, refused movement and selected the refreshed original"
    assert result.stdout.splitlines().count(search) == int(not paired)
    compact = "PASS: compact panel kept approval and dispatch uncertainty separate"
    assert result.stdout.splitlines().count(compact) == int(not paired)
    restore_review = "PASS: restoring a review never confirmed it, revoked progress could not reopen after expiration"
    restore_execution = "PASS: restored execution kept its original timing and task with one receipt after stop"
    assert result.stdout.splitlines().count(restore_review) == int(not paired)
    assert result.stdout.splitlines().count(restore_execution) == int(not paired)
    hidden_phrase = "PASS: external target hid the panel phrase button and refused its previous action"
    assert result.stdout.splitlines().count(hidden_phrase) == int(not paired)
    summon = "PASS: summon leaves an empty external window and pending approval untouched"
    assert result.stdout.splitlines().count(summon) == int(not paired)
    follow = "PASS: one highlight, local reference, new approval, exactly one press on original window"
    assert result.stdout.splitlines().count(follow) == int(not paired)
    receipt = "PASS: owned Codex plan confirmed once, hidden counter 4 -> 5 -> 6, receipt restored"
    assert result.stdout.splitlines().count(receipt) == int(live_codex)
    sample_receipt = "PASS: owned sample plan confirmed once, hidden counter 4 -> 5 -> 6, receipt restored"
    assert result.stdout.splitlines().count(sample_receipt) == int(sample_plan)
    numbered = "PASS: numbered review row matched the owned window before progress approval"
    assert result.stdout.splitlines().count(numbered) == 1
    for message in ("changed window numbers refused before approval and during preview, counter 6",
                    "the checkbox never approved a plan and reopening reset the detached choice",
                    "explicit approval opened progress before any click and kept Stop available",
                    "synchronous Stop during progress publication prevented all dispatch, counter 6"):
        assert result.stdout.splitlines().count("PASS: " + message) == int(not paired), message
    for message in ("one external cue kept the full review visible, checkbox waited for confirmation and the strip showed a dispatch receipt",
                    "floating Stop at the second step retained one dispatch and removed step markers",
                    "stopped after one of three, retained 1/3 receipt, counter stayed 7"):
        assert result.stdout.splitlines().count("PASS: " + message) == int(paired), message
    return live_codex


def check_quick_actions(core, env, fixture, command, state, row, parsed, wait_for, baseline=None):
    if env.get("XYZLCU_TEST_CODEX") == "1" and env.get("XYZLCU_TEST_SAMPLE_PLAN") == "1":
        raise ValueError("Select one planner for the owned window fixture")
    pid = fixture["pid"]
    first, decoy = fixture["windowIDs"]
    label = "Fixture counter"
    common = {"pid": pid, "window_id": first, "background": True}
    query = dict(common, text=label, exact=True, ax_only=True)
    initial = fixture["counter"]

    def check_count(expected):
        snapshot = command("refresh")
        assert snapshot["counter"] == initial + expected and not snapshot["everFrontmost"]
        assert snapshot["lastCounterWindowID"] == [0, first, first, decoy, first, first, first, first][expected]
        assert snapshot["windowIDs"] == [first, decoy]
        assert snapshot["text"] == fixture["text"]

    def refusal(client, name, args, code):
        result, _, _ = client.rpc("tools/call", {"name": name, "arguments": args})
        assert result["isError"] and code in str(result["content"]), result

    _, check = parsed([core, "check", "--permission", "accessibility"])
    if check.get("accessibility") is not True:
        row("AX preflight for owned quick actions", "SKIP", "accessibility unavailable")
        raise RuntimeError("BLOCKED: Quick Actions acceptance needs existing Accessibility access")
    client = Client(core, env)
    session = None
    try:
        assert not client.call("focus_status", {})[0]["active"]
        assert not client.call("lock", {"status": True})[0]["locked"]
        windows = client.call("windows", {"pid": pid})[0]
        assert {first, decoy}.issubset({w["id"] for w in windows})
        binding = client.call("focus", {"action": "start", "pid": pid, "window_id": first, "no_border": True})[0]
        session = binding["session"]
        assert binding["available"] and binding["windowId"] == first
        observed = client.parts("observe", {})[0]
        assert label in str(observed) and '"resourcePartial":true' not in str(observed).replace(" ", "")
        row("isolated MCP bound to the exact observed fixture window")
        check_contract(client, common, label, row, check_count)
        options, _, _ = client.call("locate", dict(common, buttons=True))
        assert label in options["buttonLabels"] and len(options["buttonLabels"]) <= 8
        assert options["source"] == "ax" and "match" not in options and "clicked" not in options
        assert "Owned fixture text" not in json.dumps(options)
        refusal(client, "locate", dict(query, buttons=True), "ARGUMENT_ERROR")
        refusal(client, "locate", dict(common, buttons=1), "Invalid locate boolean")
        refusal(client, "locate_click", dict(query, buttons=True), "Unknown locate argument")
        check_count(0)
        row("button suggestions are read-only and exclude text fields")
        sample, _, _ = client.call("locate", dict(query, point=True))
        assert sample["source"] == "ax" and sample["id"] == "xyzlcu-fixture-counter-0"
        assert sample["canPress"] and sample["pointed"] and len(sample["match"]) == 64
        check_count(0)
        row("MCP shows the input-transparent point helper without mutation")
        refusal(client, "locate_click", dict(query, text="Absent", role="button"), "LOCATE_NOT_FOUND")
        refusal(client, "locate_click", dict(query, text="Fixture"), "LOCATE_NOT_FOUND")
        refusal(client, "locate_click", dict(query, window_id=decoy), "conflicts")
        refusal(client, "locate_click", dict(query, expect_match="a" * 64), "LOCATE_TARGET_CHANGED")
        check_count(0)
        row("wrong label, substring, second window and wrong match all refuse")
        command("move-first")
        refusal(client, "locate_click", dict(query, expect_match=sample["match"]), "LOCATE_TARGET_CHANGED")
        check_count(0)
        row("changed window position invalidates the previous review")
        fresh, _, _ = client.call("locate", query)
        receipt, _, _ = client.call("locate_click", dict(query, expect_match=fresh["match"]))
        assert receipt["matchChecked"] and receipt["route"] == "ax-press"
        assert receipt["windowBox"] == fresh["window"] and isinstance(receipt["window"], str)
        assert not receipt["effectVerified"] and receipt["globalEventsPosted"] == 0
        wait_for(lambda: state()["counter"] == initial + 1, "reviewed press not observed")
        check_count(1)
        row("one reviewed press independently observed with no global events")
        box = fresh["window"]
        receipt, _, _ = client.call("checked_click", dict(common, target=label, x=box["cx"], y=box["cy"]))
        assert receipt["route"] == "ax-hit" and receipt["clickRoute"] == "ax-press"
        assert receipt["coords"] == "global" and receipt["actualPoint"] == receipt["requestedPoint"] == fresh["global"]
        wait_for(lambda: state()["counter"] == initial + 2, "checked hit not observed")
        check_count(2)
        row("checked click takes the exact AX hit path")
        times = [client.call("locate", query)[1] for _ in range(20)]
        row("20 warm MCP lookups on the fixture", reason=json.dumps(percentiles(times)))
    finally:
        try:
            status = client.call("focus_status", {})[0]
            if session and status.get("session") == session:
                client.call("focus", {"action": "stop"})
        finally:
            client.close()
    args = ["--pid", str(pid), "--window-id", str(decoy), "--text", label, "--exact", "--ax-only"]
    _, preview = parsed([core, "locate", *args])
    assert preview["id"] == "xyzlcu-fixture-counter-1"
    check_scope(core, env, fixture, preview, row, check_count)
    for invalid in ("abc", "4294967296", "0"):
        bad, error = parsed([core, "ocr", "--private", "--pid", str(pid), "--window-id", invalid], allow_failure=True)
        assert bad.returncode == 4 and error["code"] == "ARGUMENT_ERROR" and "blocks" not in error
    for argv in ([core, "locate", *args], [core, "ocr", "--pid", str(pid)]):
        bad, error = parsed([*argv, "--unminimize-restore"], allow_failure=True)
        assert bad.returncode == 4 and error["code"] == "ARGUMENT_ERROR"
    row("invalid OCR IDs and window restore through read-only routes refuse")
    stopped = subprocess.run([core, "locate-click", *args, "--expect-match", preview["match"]],
                             input="", capture_output=True, text=True, timeout=10, env=dict(env, XYZLCU_QUICK_PIPE="1"))
    assert stopped.returncode == 6 and "QUICK_ACTION_STOPPED" in stopped.stdout + stopped.stderr, stopped
    check_count(2)
    row("closed panel pipe refuses before dispatch")
    check_interrupted_press(core, env, fixture, command, state, wait_for, parsed, row, check_count)
    # Keep the writer open. Expiry of a panel approval must be independent
    # of the parent closing its pipe, even if the window still matches.
    now = time.clock_gettime(time.CLOCK_MONOTONIC)
    for started in (str(now - 21), None, "nan", str(now + 120)):
        child_env = dict(env, XYZLCU_QUICK_PIPE="1")
        child_env.pop("XYZLCU_QUICK_REVIEW_START", None)
        if started is not None:
            child_env["XYZLCU_QUICK_REVIEW_START"] = started
        read_end, write_end = os.pipe()
        with os.fdopen(read_end, "rb") as reader, os.fdopen(write_end, "wb"):
            expired = subprocess.run([core, "locate-click", *args, "--expect-match", preview["match"]],
                                     stdin=reader, capture_output=True, text=True, timeout=10, env=child_env)
        receipt = json.loads(expired.stdout)
        observed = command("refresh")
        assert expired.returncode == 6 and receipt.get("code") == "QUICK_ACTION_EXPIRED", (
            "unexpected review receipt", expired.returncode, receipt.get("code"),
            receipt.get("clicked"), observed["counter"] - initial)
        assert receipt.get("globalEventsPosted") == 0 and not receipt.get("clicked")
        check_count(2)
    row("expired, missing, malformed and future panel review stamps refuse with the pipe still open")
    check_expiring_press(core, env, fixture, command, state, wait_for, parsed, row, check_count)
    _, click = parsed([core, "locate-click", *args, "--expect-match", preview["match"]])
    assert click["route"] == "ax-press" and click["matchChecked"]
    wait_for(lambda: state()["counter"] == initial + 3, "CLI press missing")
    check_count(3)
    row("standalone CLI review and press target the second window exactly")
    live_codex = exercise_panel(core, env, fixture, first, command)
    paired = live_codex or env.get("XYZLCU_TEST_SAMPLE_PLAN") == "1"
    panel_count = 7 if paired else 6
    wait_for(lambda: state()["counter"] == initial + panel_count, "panel press count mismatch")
    check_count(panel_count)
    row("visible panel stops an in-flight read, previews a suggestion and sends one confirmed AXPress")
    row("the visible review number matched the owned window before selecting progress")
    if paired:
        planner = "live Codex" if live_codex else "isolated sample"
        row(planner + " cue leaves the plan visible and the checkbox sends no click",
            reason="the counter remained 4 with both steps displayed until explicit confirmation")
        row(planner + " plan shows two exact counter presses before one approval",
            reason="panel hidden during 4 -> 5 -> 6 on first window, receipt retained on reopen, "
                   "no fixture activation observed")
        row("separate three-step " + planner + " plan stopped after first acknowledged AXPress",
            reason="1/3 retained, no second press or stale confirmation, count stayed 7 for two seconds")
        row(planner + " floating Stop at step 2/3 removed controls and step markers",
            reason="both strips non-key, no approval carried to the next plan, first window remained in background")
    else:
        row("the decoy number refused approval and blocked an approved preview before dispatch, counter 6")
        row("checking the progress option never approves or carries to a reopened review")
        row("approval opened the strip with Stop before dispatch, unchecked follow-up stayed expanded")
        row("Stop at progress publication prevented any new AXPress, owned counter remained 6")
        row("search shortcut picks the decoy number and cancels without changing the task",
            reason="no AX read or planner request, no activation, exact UTF-8 command preserved")
        row("window search refuses a moved window then accepts the restored target after explicit refresh",
            reason="no target action on selection, original command preserved, owned counter stayed at 3")
        row("Command-N, Command-S and Command-O did not open document or file UI on an external target",
            reason="same window selected before and during explicit approval, request count unchanged and counter still 4")
        row("image file intake refused with an empty external target and during approval",
            reason="no image sheet, the pending proposal remained visible, owned counter stayed at 4")
        row("one phrase unavailable at both empty external input and the subsequent proposal",
            reason="separate explicit phrase arming was required, counter still 4 before approval")
        row("blank external Codex submission leaves input blank and sends no request",
            reason="no example affordance, no planner call and owned counter remained 4")
        row("automatic floating progress leaves an external proposal visible for approval",
            reason="empty editor explicitly armed, one phrase plan, counter still 4 and enabled full confirmation")
        row("armed writing prefix and manual submission both refused on the owned external target",
            reason="no pending approval or request during 2150 ms and explicit submission, owned counter stayed at 4")
        row("external window cannot inherit a built-in panel phrase action",
            reason="button hidden and disabled, old action refused, no request or owned counter change at 4")
        row("explicit summon does not arm an external window or approve a pending proposal",
            reason="owned counter stayed at 4, zero requests on empty summon, one after separate phrase arming")
        row("floating progress cannot approve a hidden plan, retains the first press notice on stop",
            reason="no activation, no click at proposed step, one observed AXPress after full approval, no later step")
        row("restoring a hidden review cannot approve an external plan",
            reason="unchanged counter at 4, no new request, expired restore token refused")
        row("restored execution keeps the same job, preview interval and uncertainty after stop",
            reason="no activation, first dispatch after the original preview interval, retained 1/3 and no replay")
        row("detached Stop and Confirm refused after reopen and on a replacement proposal",
            reason="new full-panel controls, unchanged owned counter at 4 and current approval still available")
        row("synthetic sleep cancels armed text before submission in a native field editor")
        row("synthetic session change invalidates a hidden proposed plan before approval")
        row("synthetic display sleep stops a hidden approved plan at one of three",
            reason="offline planner, real AX on the owned counter, 4 -> 5, retained 1/3, two-second observation")
        row("one highlighted control requires a fresh approved follow-up on the original window",
            reason="offline plan, real AX, no new model call, 5 before confirmation, 6 after, duplicate refused")
        row("changing the next button preference did not shorten an already submitted external plan",
            reason="first counter increase observed at least 1550 ms after confirmation, interrupted at preview 2/3")
        row("changed displayed steps after approval refused before external dispatch",
            reason="separate proposal, replacement during preview, independent counter stayed at 6")
        row("late approval plus an extended preview kept the original 20-second limit",
            reason="waited 19 seconds before confirming the owned proposal, first preview expired and count stayed at 6")
    if baseline:
        paired_reads(core, baseline, env, fixture, row)
        check_count(panel_count)
    check_window_ocr(core, parsed, row, preview, env, fixture, command, state, wait_for)
    check_count(panel_count)
    # A plausible match from the same unchanged window must not bypass
    # ambiguity introduced after the user reviewed the original control.
    selector = ["--pid", str(pid), "--window-id", str(first), "--background"]
    trial = [*selector, "--text", label, "--exact", "--ax-only"]
    _, reviewed = parsed([core, "locate", *trial])
    assert reviewed["canPress"] and reviewed["id"] == "xyzlcu-fixture-counter-0"
    command("duplicate-counter")
    bad, receipt = parsed([core, "locate-click", *trial, "--expect-match", reviewed["match"]], allow_failure=True)
    assert bad.returncode == 4 and receipt["code"] == "LOCATE_AMBIGUOUS" and receipt["globalEventsPosted"] == 0
    check_count(panel_count)
    row("a second same-window button added after review invalidates the press")
    command("populate-press-capability")
    disabled = "Fixture disabled action"
    bad, receipt = parsed([core, "locate", *selector, "--text", disabled, "--exact"], allow_failure=True)
    assert bad.returncode == 4 and receipt["code"] == "LOCATE_DISABLED" and "match" not in receipt
    _, suggestions = parsed([core, "locate", *selector, "--buttons"])
    assert "Fixture slow press" in suggestions["buttonLabels"]
    assert not {label, disabled}.intersection(suggestions["buttonLabels"])
    check_count(panel_count)
    row("duplicates and disabled buttons are excluded from suggestions")
    command("populate-list")
    _, page = parsed([core, "locate", *selector, "--buttons"])
    assert page["resultLimitMayTruncate"] and len(page["buttonLabels"]) == len(set(page["buttonLabels"])) == 8
    check_count(panel_count)
    row("larger native list marks its eight unique suggestions as partial")
