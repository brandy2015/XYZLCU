"""Paired benchmarks on the owned background window. Run via identity_integration_test.py."""
import base64
import contextlib
import ctypes
import hashlib
import json
import math
from pathlib import Path
import platform
import select
import statistics
import struct
import subprocess
import time


class Client:
    def __init__(self, core, env):
        self.proc = subprocess.Popen([core, "mcp"], env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE)
        self.seq = 0
        self.version = self.rpc("initialize", {"protocolVersion": "2025-06-18", "capabilities": {},
                                               "clientInfo": {"name": "paired-benchmark", "version": "1"}})[0]["serverInfo"]["version"]

    def close(self):
        self.proc.stdin.close()
        try:
            self.proc.wait(timeout=3)
        except subprocess.TimeoutExpired:
            self.proc.kill()
            self.proc.wait()
        self.proc.stdout.close()

    def rpc(self, method, params, *, timeout=20):
        self.seq += 1
        message = {"jsonrpc": "2.0", "id": self.seq, "method": method, "params": params}
        start = time.perf_counter_ns()
        self.proc.stdin.write(json.dumps(message).encode() + b"\n")
        self.proc.stdin.flush()
        if not select.select([self.proc.stdout], [], [], timeout)[0]:
            raise TimeoutError(method)
        line = self.proc.stdout.readline()
        elapsed = (time.perf_counter_ns() - start) / 1e6
        reply = json.loads(line)
        assert reply["id"] == self.seq, reply
        return reply["result"], elapsed, len(line)

    def parts(self, name, args):
        result, ms, size = self.rpc("tools/call", {"name": name, "arguments": args})
        assert not result["isError"], (name, result)
        return result["content"], ms, size

    def call(self, name, args):
        parts, ms, size = self.parts(name, args)
        raw = parts[-1]["text"].removeprefix("unchanged\n")
        value = json.loads(raw)
        if name == "screenshot" and "diff" in value:
            assert any(p["type"] == "image" for p in parts) == value["diff"]["changed"]
        return value, ms, size


def cpu_ns(pid):
    # Darwin's rusage_info_v0 starts with a UUID and two Mach absolute times.
    record = ctypes.create_string_buffer(1024)
    proc = ctypes.CDLL("/usr/lib/libproc.dylib", use_errno=True)
    if proc.proc_pid_rusage(pid, 0, ctypes.byref(record)):
        raise OSError(ctypes.get_errno(), "reading border helper CPU time")
    scale = (ctypes.c_uint32 * 2)()
    if ctypes.CDLL("/usr/lib/libSystem.B.dylib").mach_timebase_info(ctypes.byref(scale)) or not scale[1]:
        raise ValueError("Mach clock timebase unavailable")
    return sum(struct.unpack_from("=QQ", record, 16)) * scale[0] // scale[1]


def percentiles(values):
    return {"p50_ms": round(statistics.median(values), 3),
            "p90_ms": round(sorted(values)[math.ceil(0.90 * len(values)) - 1], 3), "n": len(values)}


def compare(baseline, candidate, env, fixture, command, host, report_path):
    def desktop():
        s = json.loads(subprocess.check_output([host, "snapshot"], env=env))
        return tuple(s[k] for k in ("frontmostPID", "pointerX", "pointerY"))

    command("front-first")
    before = desktop()
    work = Path(env["XYZLCU_SOCKET"]).parent
    selection = {"action": "start", "pid": fixture["pid"], "window_id": fixture["windowIDs"][0]}
    report = {"macOS": platform.mac_ver()[0], "arch": platform.machine(), "method": "persistent stdio MCP, alternating order, two warmups per build",
              "latency": {}, "border": {}, "samples_per_operation": 16}
    with contextlib.ExitStack() as stack:
        clients = []
        for index, core in enumerate((baseline, candidate)):
            directory = work / str(index)
            directory.mkdir(mode=0o700)
            client = Client(core, dict(env, XYZLCU_SOCKET=str(directory / "unused.sock")))
            stack.callback(client.close)
            clients.append(client)
        report["versions"] = [c.version for c in clients]
        for c in clients:
            c.call("focus", dict(selection, no_border=True))

        def sample(name, tool, arguments, project):
            times = [[], []]
            sizes = [[], []]
            for run in range(18):
                outputs = []
                for idx in ((0, 1) if run % 2 == 0 else (1, 0)):
                    value, ms, size = clients[idx].call(tool, arguments)
                    outputs.append(project(value))
                    if run >= 2:
                        times[idx].append(ms)
                        sizes[idx].append(size)
                if outputs[0] != outputs[1]:
                    raise AssertionError(f"{name} round {run}: {str(outputs[0])[:2300]} != {str(outputs[1])[:2300]}")
            report["latency"][name] = [{**percentiles(t), "median_reply_bytes": statistics.median(s)} for t, s in zip(times, sizes)]

        def summary(r):
            return r["summary"], r["truncated"], r["visited"], r["route"], r["pid"], r["window"]

        def wait_for_stable_window():
            # AppKit animates the title-bar coordinates while a window opens.
            # Only time comparisons against the same, settled AX state.
            previous = None
            confirmations = 0
            deadline = time.monotonic() + 5
            while time.monotonic() < deadline:
                old, new = [summary(c.call("observe", {"max": 200})[0]) for c in clients]
                confirmations = confirmations + 1 if old == new == previous else 0
                if confirmations == 3:
                    return
                previous = new
                time.sleep(0.1)
            raise ValueError("The fixture AX tree did not settle for both clients")

        wait_for_stable_window()
        sample("small_observe", "observe", {"max": 80}, summary)
        command("populate-list")
        wait_for_stable_window()
        sample("large_observe", "observe", {"max": 200}, summary)
        sample("wait_near_start", "wait_text", {"text": "Fixture counter", "timeout": 2}, lambda r: (r["found"], r["text"]))
        def buttons(r):
            assert len(r["matches"]) == 100, len(r["matches"])
            return r["matches"]
        sample("find_100_buttons", "xyzlcu", {"args": ["find", "--role", "AXButton", "--all", "--limit", "100"]}, buttons)
        initial_count = command("refresh")["counter"]
        sample("press_first_button", "press", {"role": "AXButton", "title": "Fixture counter"},
               lambda r: (r["windowId"], r["route"]))
        assert command("refresh")["counter"] == initial_count + 36
        if clients[0].call("check", {})[0]["screenRecording"] and clients[1].call("check", {})[0]["screenRecording"]:
            for c in clients:
                c.call("screenshot", {"diff": True, "scale": 1})
            def unchanged_frame(r):
                assert r["diff"]["changed"] is False and r["pixelWidth"] == r["pixelHeight"] == 0
                return r["windowId"]
            sample("static_window_screenshot_diff", "screenshot", {"diff": True, "scale": 1}, unchanged_frame)

        new = clients[1]
        full, _, full_bytes = new.call("observe", {"snapshot": True, "max": 200})
        same, _, same_bytes = new.call("observe", {"since": full["snapshot"], "max": 200})
        assert same["unchanged"] and "summary" not in same
        limited = new.call("observe", {"since": full["snapshot"], "max": 5})[0]
        assert not limited["unchanged"] and "summary" in limited
        new.call("set_text", {"role": "AXTextField", "text": "fresh fixture marker", "via": "ax"})
        changed = new.call("observe", {"since": full["snapshot"], "max": 200})[0]
        assert not changed["unchanged"] and "fresh fixture marker" in changed["summary"]
        report["conditional_observe"] = {"full_bytes": full_bytes, "unchanged_bytes": same_bytes, "changed_text_verified": True}
        for c in clients:
            c.call("focus", {"action": "stop"})
        for window in reversed(fixture["windowIDs"]):
            new.call("focus", dict(selection, window_id=window, no_border=True))
            fresh = new.call("observe", {"since": changed["snapshot"], "max": 200})[0]
            assert not fresh["unchanged"] and "summary" in fresh and fresh["windowId"] == window
            new.call("focus", {"action": "stop"})
        for c in clients:
            report["border"][c.version] = {"visible_cpu_ms_per_s": [], "hidden_cpu_ms_per_s": []}
        for round_index in range(4):
            for c in (clients if round_index % 2 == 0 else reversed(clients)):
                command("front-first")
                status = c.call("focus", selection)[0]
                border = status["borderPID"]
                try:
                    for state, key in (("front-first", "visible_cpu_ms_per_s"), ("hide-first", "hidden_cpu_ms_per_s")):
                        command(state)
                        time.sleep(1)
                        frames = json.loads(subprocess.check_output([host, "frames", str(fixture["pid"]),
                                           str(border), str(selection["window_id"])], env=env))["windows"]
                        assert any(f["pid"] == border for f in frames) == (state == "front-first"), state
                        start = cpu_ns(border)
                        wall = time.monotonic()
                        time.sleep(2.5)
                        report["border"][c.version][key].append((cpu_ns(border) - start) / 1e6 / (time.monotonic() - wall))
                finally:
                    c.call("focus", {"action": "stop"})
        command("front-first")
        report["pointer_and_frontmost_unchanged"] = desktop() == before
        assert not command("refresh")["everFrontmost"]
    report_path.write_text(json.dumps(report, indent=2) + "\n")
    print(report_path, flush=True)


def compare_text_wait(baseline, candidate, env, fixture, command, host, report_path):
    work = Path(env["XYZLCU_SOCKET"]).parent
    window = fixture["windowIDs"][0]

    def desktop():
        snapshot = json.loads(subprocess.check_output([host, "snapshot"], env=env))
        return tuple(snapshot[k] for k in ("pointerX", "pointerY", "frontmostPID"))

    before = desktop()
    command("populate-list")
    with contextlib.ExitStack() as stack:
        clients = []
        for index, core in enumerate((baseline, candidate)):
            directory = work / str(index)
            directory.mkdir(mode=0o700)
            client = Client(core, dict(env, XYZLCU_SOCKET=str(directory / "unused.sock")))
            stack.callback(client.close)
            clients.append(client)
            selected = client.call("focus", {"action": "start", "pid": fixture["pid"],
                                              "window_id": window, "no_border": True})[0]
            assert selected["windowId"] == window
        report = {"versions": [c.version for c in clients], "macOS": platform.mac_ver()[0],
                  "arch": platform.machine(), "list_buttons": 144, "warmups": 2, "latency": {},
                  "method": "persistent MCP, alternating order, request to complete reply"}
        for case, text, gone in (("early", "Fixture counter", False), ("late", "Item 137", False),
                                 ("gone", "missing-" + fixture["runID"], True)):
            times = [[], []]
            for run in range(18):
                for index in ((0, 1) if run % 2 == 0 else (1, 0)):
                    result, elapsed, _ = clients[index].call("wait_text", {"text": text, "gone": gone, "timeout": 0})
                    assert result["found"] != gone and result["gone"] == gone and result["text"] == text
                    assert result["route"] == "ax-text" and result["pid"] == fixture["pid"]
                    if run >= 2:
                        times[index].append(elapsed)
            report["latency"][case] = [percentiles(t) for t in times]
        # Re-read after a real mutation even on the same persistent connection.
        for c in clients:
            assert c.call("wait_text", {"text": "OPEN fixture CARD", "timeout": 0})[0]["found"]
        for index, c in enumerate(clients):
            text = "changed-" + fixture["runID"] + str(index)
            assert c.call("set_text", {"via": "ax", "role": "AXTextField", "text": text})[0]["verified"]
            for reader in clients:
                assert reader.call("wait_text", {"text": text, "timeout": 0})[0]["found"]
            assert command("refresh")["text"] == [text, fixture["text"][1]]
        for c in clients:
            c.call("focus", {"action": "stop"})
    assert not command("refresh")["everFrontmost"] and desktop() == before
    report["checks"] = {"matching_results": True, "nested_label_and_live_edit": True,
                        "sibling_field_unchanged": True, "pointer_and_frontmost_unchanged": True}
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text(json.dumps(report, indent=2) + "\n")
    print(report_path, flush=True)


def compare_capture(baseline, candidate, env, fixture, command, host, report_path):
    """Time complete MCP image replies, then decode and verify them outside the clock."""
    work = Path(env["XYZLCU_SOCKET"]).parent
    decoder = work / "fixture-pixels"
    subprocess.run(["swiftc", Path(__file__).parent / "fixtures/FixturePixels.swift", "-O", "-o", decoder],
                   env=env, check=True, timeout=120)
    window = fixture["windowIDs"][0]

    def desktop():
        state = json.loads(subprocess.check_output([host, "snapshot"], env=env))
        return tuple(state[k] for k in ("frontmostPID", "pointerX", "pointerY"))

    before = desktop()
    report = {"macOS": platform.mac_ver()[0], "arch": platform.machine(), "latency": {},
              "method": "persistent stdio MCP request to last reply byte; alternating builds, two warmup pairs per case",
              "samples_per_build_per_case": 16}
    decoded = {}

    def capture(client, arguments, marker):
        parts, ms, size = client.parts("screenshot", arguments)
        value = json.loads(parts[-1]["text"].removeprefix("unchanged\n"))
        assert value["windowId"] == window and value["pid"] == fixture["pid"]
        assert value["route"] == "sck-window" and value["coords"] == "window" and value["locked"]
        images = [p for p in parts if p["type"] == "image"]
        if arguments.get("diff"):
            assert not images and not value["diff"]["changed"] and value["pixelWidth"] == value["pixelHeight"] == 0
            return None, ms, size
        assert len(images) == 1 and images[0]["mimeType"] == "image/jpeg"
        data = base64.b64decode(images[0]["data"], validate=True)
        key = hashlib.sha256(data).digest()
        if key not in decoded:
            path = work / "current-fixture.jpeg"
            path.write_bytes(data)
            decoded[key] = json.loads(subprocess.check_output([decoder, path], env=env))
        pixel = decoded[key]
        assert (pixel["width"], pixel["height"]) == (value["pixelWidth"], value["pixelHeight"])
        if marker is not None:
            red, green, blue, _ = pixel["sampleRGBA"]
            channels = (red, green) if marker == "red" else (green, red)
            assert channels[0] > 180 and channels[1] < 75 and blue < 75, (marker, pixel["sampleRGBA"])
        geometry = tuple(value[k] for k in ("originX", "originY", "pointWidth", "pointHeight",
                                             "pixelWidth", "pixelHeight", "pixelsPerPoint", "windowFrame"))
        return (pixel["sha256"], geometry), ms, size

    command("front-first")
    with contextlib.ExitStack() as stack:
        clients = []
        for index, core in enumerate((baseline, candidate)):
            directory = work / str(index)
            directory.mkdir(mode=0o700)
            client = Client(core, dict(env, XYZLCU_SOCKET=str(directory / "unused.sock")))
            stack.callback(client.close)
            clients.append(client)
            assert client.call("check", {})[0]["screenRecording"], "pre-existing Screen Recording access required"
            client.call("focus", {"action": "start", "pid": fixture["pid"], "window_id": window, "no_border": True})
        report["versions"] = [c.version for c in clients]
        for name, arguments in (("default_half", {}), ("native", {"scale": 1}),
                                ("static_diff", {"diff": True, "scale": 1}), ("changing_default", {})):
            if arguments.get("diff"):
                for c in clients:
                    baseline_frame = c.call("screenshot", arguments)[0]
                    assert baseline_frame["diff"]["baseline"] and baseline_frame["diff"]["changed"]
            times, sizes = [[], []], [[], []]
            previous_digest = None
            for run in range(18):
                marker = None
                if name == "changing_default":
                    marker = "red" if run % 2 == 0 else "green"
                    command("marker-" + marker)
                    time.sleep(0.05)  # Allow the fixture's AppKit redraw outside the timed call.
                outputs = []
                for index in ((0, 1) if run % 2 == 0 else (1, 0)):
                    value, ms, size = capture(clients[index], arguments, marker)
                    outputs.append(value)
                    if run >= 2:
                        times[index].append(ms)
                        sizes[index].append(size)
                assert outputs[0] == outputs[1], (name, run, outputs)
                if marker:
                    digest = outputs[0][0]
                    assert digest != previous_digest, ("stale fixture pixels", name, run)
                    previous_digest = digest
            report["latency"][name] = [
                {**percentiles(t), "samples_ms": [round(v, 3) for v in t], "median_reply_bytes": statistics.median(s)}
                for t, s in zip(times, sizes)]
        for c in clients:
            c.call("focus", {"action": "stop"})
        assert not command("refresh")["everFrontmost"]
    report["checks"] = {"paired_raw_pixel_sha256_and_geometry_equal": True, "verified_marker_pairs": 18,
                        "static_diff_no_image": True, "fixture_ever_frontmost": False,
                        "pointer_and_frontmost_unchanged": desktop() == before}
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text(json.dumps(report, indent=2) + "\n")
    print(report_path, flush=True)
