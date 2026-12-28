"""One owned background AppKit target, exercised over MCP and the C client."""
import json
import re
from contextlib import ExitStack

from focus_perf import Client
from observation_delta import apply_observation_delta


def check_observation(core, env, fixture, command, row, parsed, host, start_daemon, run):
    first, second = fixture["windowIDs"]
    start = parsed([host, "snapshot"])[1]
    pid = fixture["pid"]

    def reject(client, name, args, expected):
        result = client.rpc("tools/call", {"name": name, "arguments": args})[0]
        assert result.get("isError") is True and expected in str(result), (name, expected, result)
        assert '"dispatched":true' not in str(result).replace(" ", ""), result

    def unique(observation, role, title=None):
        matches = [item for item in observation["elements"] if item["role"] == role and
                   (title is None or item["title"] == title) and item["enabled"]]
        assert len(matches) == 1, matches
        item = matches[0]
        assert item["pid"] == pid and item["windowId"] == first
        assert re.fullmatch(r"#[1-9]\d*@[0-9a-f-]{36}", item["ref"])
        return item["ref"]

    def read(client, **extra):
        result = client.call("observe", dict(guard_refs=True, **extra))[0]
        assert result["guardedRefs"] and result["refsAvailable"] and not result["truncated"], result
        return result

    def counter(value):
        current = command("refresh")
        assert current["counter"] == value and not current["everFrontmost"], current
        if value:
            assert current["lastCounterWindowID"] == first
        return current

    with ExitStack() as stack:
        client, peer = Client(core, env), Client(core, env)
        stack.callback(client.close)
        stack.callback(peer.close)
        assert not client.call("focus_status", {})[0]["active"]
        reject(client, "observe", {"guard_refs": "true"}, "boolean")
        reject(client, "observe", {"guard_refs": True}, "REF_FOCUS_REQUIRED")
        reject(client, "observe", {"delta": True}, "REF_FOCUS_REQUIRED")
        reject(client, "observe", {"controls_only": True}, "REF_FOCUS_REQUIRED")
        reject(client, "observe", {"hints": True}, "REF_FOCUS_REQUIRED")
        for invalid in ({"delta": 1}, {"max": False}, {"delta": "true"}, {"pid": True},
                        {"app": "--snapshot"}, {"guard_refs": True, "max": 301},
                        {"controls_only": 1}, {"hints": "yes"}):
            reject(client, "observe", invalid, "observe")
        row("guarded and delta reads require real booleans, a valid scope and an active focus")
        if not client.call("check", {"permission": "accessibility"})[0]["accessibility"]:
            row("native observation checks", "SKIP", "no Accessibility grant for this host")
            return
        focus = client.call("focus", {"action": "start", "pid": pid, "window_id": first, "no_border": True})[0]

        def release():
            current = client.call("focus_status", {})[0]
            if current.get("session") == focus.get("session") and current.get("windowId") in (first, second):
                assert client.call("focus", {"action": "stop"})[0]["stopped"]

        stack.callback(release)
        assert focus["available"] and focus["windowId"] == first
        start_daemon()

        def cli(*args):
            reply = run([core.with_name("xyzlcu"), *args], env=dict(env, XYZLCU_DAEMON="1"))
            assert reply.returncode == 0, (args, reply.stderr, reply.stdout)
            return json.loads(reply.stdout)

        argv = ["observe", "--delta", "--guard-refs"]
        initial_cli = cli(*argv)
        assert initial_cli["delta"]["mode"] == "full" and initial_cli["windowId"] == first
        next_cli = cli(*argv, "--since", initial_cli["snapshot"])
        assert next_cli["delta"]["mode"] == "patch" and next_cli["unchanged"]
        view = apply_observation_delta(initial_cli, next_cli)
        cli_ref = unique(view, "AXButton", "Fixture counter")
        assert cli("dry-run", "--ref", cli_ref)["rechecked"]
        reject(client, "dry_run", {"ref": cli_ref}, "STALE_OBSERVATION")
        assert cli("dry-run", "--ref", cli_ref)["rechecked"]
        counter(0)
        row("C client and isolated daemon shared deltas and guarded previews, separate from MCP")
        command("install-value-probe")
        normal = read(client, delta=True)
        assert "Owned fixture text" in normal["summary"] and "Fixture nonce:" in normal["summary"]
        reads = counter(0)["valueReads"]
        assert reads > 0
        controls = read(client, delta=True, controls_only=True, since=normal["snapshot"])
        assert controls["controlsOnly"] is True and controls["delta"]["mode"] == "full"
        assert "Owned fixture text" not in str(controls) and "Fixture nonce:" not in str(controls)
        assert "Open fixture card" not in str(controls)
        assert client.call("dry_run", {"ref": unique(controls, "AXTextField")})[0]["rechecked"]
        assert counter(0)["valueReads"] == reads
        row("controls_only and guarded preview skipped live AXValue access on the instrumented field",
            reason=f"positive control {reads}, additional reads 0")
        assert command("change-value-only")["text"][0] == "Hidden field contents"
        invisible = read(client, delta=True, controls_only=True, since=controls["snapshot"])
        assert invisible["unchanged"] and invisible["delta"]["mode"] == "patch"
        assert "Hidden field contents" not in str(apply_observation_delta(controls, invisible))
        assert counter(0)["valueReads"] == reads
        command("delta-restore")
        row("hidden field changes did not alter the controls-only token or appear in the patch")
        command("duplicate-labels")
        options = {"delta": True, "controls_only": True, "hints": True}
        duplicates = read(client, since=controls["snapshot"], **options)
        assert duplicates["hintsAvailable"] and duplicates["delta"]["mode"] == "full"
        twins = [entry for entry in duplicates["elements"] if entry["title"] == "Fixture counter"]
        assert len(twins) == 2 and [item["hint"]["ordinal"] for item in twins] == [1, 2]
        assert all(item["hint"]["reason"] == "duplicate_title" and item["hint"]["matches"] == 2
                   and item["hint"]["region"] for item in twins)
        from_cli = cli(*argv, "--hints", "--controls-only")
        assert [item.get("hint") for item in from_cli["elements"]] == [
            item.get("hint") for item in duplicates["elements"]]
        command("restore-labels")
        changed = read(client, since=duplicates["snapshot"], **options)
        single = apply_observation_delta(duplicates, changed)
        assert not changed["unchanged"]
        assert all("hint" not in item for item in single["elements"] if item["title"] == "Fixture counter")
        assert counter(0)["valueReads"] == reads
        row("two identical button labels received hints and both lost them after one label changed")
        clipped = client.call("observe", {"max": 2, "hints": True, "controls_only": True})[0]
        assert clipped["truncated"] and not clipped["hintsAvailable"] and not clipped["refsAvailable"]
        assert all("ref" not in e and "hint" not in e for e in clipped["elements"])
        assert counter(0)["valueReads"] == reads
        row("incomplete controls-only observation withheld occurrence counts and all refs")
        command("replace-control")
        base, _, full_bytes = client.call("observe", {"delta": True})
        assert base["delta"] == {"mode": "full", "reason": "initial"}, base
        assert apply_observation_delta(None, base) == base
        stable, _, patch_bytes = client.call("observe", {"delta": True, "since": base["snapshot"]})
        assert stable["unchanged"] and stable["delta"]["mode"] == "patch", stable
        assert patch_bytes < full_bytes and "elements" not in stable and "summary" not in stable
        stable_view = apply_observation_delta(base, stable)
        assert stable_view["elements"] == base["elements"] and stable_view["summary"] == base["summary"]
        row("stable observation omitted both arrays", reason=f"wire bytes {full_bytes} -> {patch_bytes}")
        command("delta-edit")
        change, _, edit_bytes = client.call("observe", {"delta": True, "since": stable["snapshot"]})
        assert not change["unchanged"] and change["delta"]["mode"] == "patch", change
        assert "Owned fixture text" not in str(change) and "Fixture slow press" not in str(change), change
        rebuilt = apply_observation_delta(stable_view, change)
        direct = peer.call("observe", {"delta": True})[0]
        assert all(rebuilt[key] == direct[key] for key in ("snapshot", "summary", "elements")), (rebuilt, direct)
        assert "Delta 中文" in rebuilt["summary"] and "Delta label" in rebuilt["summary"]
        assert edit_bytes < full_bytes and len(change["delta"]["lines"]) >= 2, change
        row("two separated changes reconstructed exactly from a second process's full view",
            reason=f"edited wire bytes {edit_bytes}")
        for wrong in (None, direct):
            try:
                apply_observation_delta(wrong, change)
            except ValueError:
                pass
            else:
                raise AssertionError("reference patch consumer accepted wrong base")
        command("delta-restore")
        fallback = client.call("observe", {"delta": True, "since": base["snapshot"]})[0]
        assert fallback["delta"] == {"mode": "full", "reason": "baseline_unavailable"}
        assert not fallback["unchanged"] and "Delta label" not in fallback["summary"]
        resized = client.call("observe", {"max": 100, "delta": True, "since": fallback["snapshot"]})[0]
        assert resized["delta"]["mode"] == "full" and "summary" in resized
        row("old token and limit mismatch returned a full view")
        protected = read(client, delta=True)
        current = client.call("observe", {"guard_refs": True, "delta": True, "since": protected["snapshot"]})[0]
        assert current["unchanged"] and current["delta"]["mode"] == "patch"
        rebuilt = apply_observation_delta(protected, current)
        button_ref = unique(rebuilt, "AXButton", "Fixture counter")
        assert button_ref != unique(protected, "AXButton", "Fixture counter")
        assert client.call("dry_run", {"ref": button_ref})[0]["rechecked"]
        counter(0)
        row("guarded patch supplied fresh complete refs even for identical content")
        initial = read(client, snapshot=True)
        old = unique(initial, "AXButton", "Fixture counter")
        latest = read(client, since=initial["snapshot"])
        new = unique(latest, "AXButton", "Fixture counter")
        assert old != new and old.split("@")[0] == new.split("@")[0]
        for bad in (old, new.split("@")[0]):
            reject(client, "act", {"ref": bad}, "STALE_OBSERVATION")
        peer_ref = unique(read(peer), "AXButton", "Fixture counter")
        reject(peer, "act", {"ref": new}, "STALE_OBSERVATION")
        reject(client, "act", {"ref": peer_ref}, "STALE_OBSERVATION")
        counter(0)
        row("identical numbering, stripped suffixes and other MCP producers cannot reuse a guarded ref")
        for invalid in ({"action": None}, {"action": []}, {"action": "press", "text": "ignored"},
                        {"unknown": "refused"}, {"action": "set_text", "text": False}):
            reject(client, "act", dict(ref=new, **invalid), "act")
        reject(client, "xyzlcu", {"args": ["act", "--ref", new, "--action", "press", "--extra"]},
               "ARGUMENT_ERROR")
        reject(client, "xyzlcu", {"args": ["click-el", "--ref", new, "--title", "Unrelated"]},
               "GUARDED_REF_ROUTE")
        counter(0)
        row("malformed requests and mixed selectors never defaulted to a press")
        preview = client.call("dry_run", {"ref": new, "action": "press"})[0]
        assert preview["ref"] == new and preview["rechecked"] and not preview["dispatched"]
        counter(0)
        receipt = client.call("act", {"ref": new, "action": "press"})[0]
        assert receipt["ref"] == new and receipt["dispatched"], receipt
        counter(1)
        reject(client, "dry_run", {"ref": new}, "STALE_OBSERVATION")
        counter(1)
        row("preview preserved the ref, one guarded press reached the intended window and retired the set")

        command("counter-label-a")
        changed = read(client)
        long_ref = unique(changed, "AXButton", "a" * 60 + "…")
        command("counter-label-b")
        reject(client, "act", {"ref": long_ref}, "ELEMENT_LABEL_CHANGED")
        counter(1)
        reject(client, "dry_run", {"ref": long_ref}, "STALE_OBSERVATION")
        command("counter-label-reset")
        row("same-frame title change beyond the displayed prefix refused before dispatch")
        field = unique(read(client), "AXTextField")
        command("replace-control")
        reject(client, "act", {"action": "set_text", "ref": field, "text": "refused"}, "exit code")
        assert counter(1)["text"] == fixture["text"]
        row("replacing the live field at the same bounds did not redirect the write")

        field = unique(read(client), "AXTextField")
        marker = "Guarded 中文 🖇️ e\u0301"
        receipt = client.call("act", {"action": "set_text", "ref": field, "text": marker})[0]
        assert receipt["dispatched"] and receipt["verified"] and marker not in str(receipt), receipt
        assert counter(1)["text"] == [marker, fixture["text"][1]]
        reject(client, "dry_run", {"ref": field}, "STALE_OBSERVATION")
        row("guarded text reached only the intended field without copying its value into the receipt")

        field = unique(read(client), "AXTextField")
        limited = client.call("observe", {"guard_refs": True, "max": 2})[0]
        assert limited["truncated"] and not limited["refsAvailable"]
        cap = client.call("observe", {"delta": True, "max": 2, "since": protected["snapshot"]})[0]
        assert cap["delta"]["mode"] == "unavailable" and "snapshot" not in cap and not cap["unchanged"]
        assert all("ref" not in e for e in limited["elements"])
        reject(client, "dry_run", {"ref": field}, "STALE_OBSERVATION")
        row("output cap retired previous refs and exposed no usable token")
        pinned = read(client, delta=True)
        field = unique(pinned, "AXTextField")
        focus = client.call("focus", {"action": "switch", "window_id": second})[0]
        assert focus["available"] and focus["windowId"] == second
        switched = read(client, delta=True, since=pinned["snapshot"])
        assert switched["delta"]["mode"] == "full" and marker not in str(switched)
        reject(client, "dry_run", {"ref": field}, "STALE_OBSERVATION")
        reject(peer, "dry_run", {"ref": peer_ref}, "STALE_OBSERVATION")
        assert counter(1)["text"] == [marker, fixture["text"][1]]
        row("a focus switch invalidated both MCP processes' references")
        focus = client.call("focus", {"action": "switch", "window_id": first})[0]
        assert focus["available"] and focus["windowId"] == first
        command("populate-wide-observation")
        partial = client.call("observe", {"max": 300, "guard_refs": True, "snapshot": True})[0]
        assert partial["resourcePartial"] and not partial["refsAvailable"] and "snapshot" not in partial
        incomplete = client.call("observe", {"delta": True, "max": 300, "since": pinned["snapshot"]})[0]
        assert incomplete["delta"]["mode"] == "unavailable" and "snapshot" not in incomplete
        assert not incomplete["unchanged"] and not incomplete["refsAvailable"]
        assert all("ref" not in e for e in partial["elements"])
        assert counter(1)["text"] == [marker, fixture["text"][1]]
        row("wide child budget refusal supplied no guarded references or snapshot")
    end = parsed([host, "snapshot"])[1]
    keys = ["frontmostPID", "pointerX", "pointerY"]
    same = all(start[k] == end[k] for k in keys)
    row("frontmost app and pointer at start/end", "PASS" if same else "SKIP",
        "" if same else "external contention, fixture never frontmost")
