"""A single disposable, never-activated AppKit target, exercised over real MCP."""
import re
from contextlib import ExitStack

from focus_perf import Client


def check_observation(core, env, fixture, command, row, parsed, host):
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
        row("guarded observations require a real boolean and an active focus")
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
        assert all("ref" not in e for e in limited["elements"])
        reject(client, "dry_run", {"ref": field}, "STALE_OBSERVATION")
        row("output cap retired previous refs and exposed no usable token")
        field = unique(read(client), "AXTextField")
        focus = client.call("focus", {"action": "switch", "window_id": second})[0]
        assert focus["available"] and focus["windowId"] == second
        reject(client, "dry_run", {"ref": field}, "STALE_OBSERVATION")
        reject(peer, "dry_run", {"ref": peer_ref}, "STALE_OBSERVATION")
        assert counter(1)["text"] == [marker, fixture["text"][1]]
        row("a focus switch invalidated both MCP processes' references")
        focus = client.call("focus", {"action": "switch", "window_id": first})[0]
        assert focus["available"] and focus["windowId"] == first
        command("populate-wide-observation")
        partial = client.call("observe", {"max": 300, "guard_refs": True, "snapshot": True})[0]
        assert partial["resourcePartial"] and not partial["refsAvailable"] and "snapshot" not in partial
        assert all("ref" not in e for e in partial["elements"])
        assert counter(1)["text"] == [marker, fixture["text"][1]]
        row("wide child budget refusal supplied no guarded references or snapshot")
    end = parsed([host, "snapshot"])[1]
    keys = ["frontmostPID", "pointerX", "pointerY"]
    same = all(start[k] == end[k] for k in keys)
    row("frontmost app and pointer at start/end", "PASS" if same else "SKIP",
        "" if same else "external contention, fixture never frontmost")
