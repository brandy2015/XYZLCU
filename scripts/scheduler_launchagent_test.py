#!/usr/bin/env python3
"""Disposable real GUI-domain launchd job. No login item or TCC changes."""
import json
import os
from pathlib import Path
import socket
import sys
import time
import uuid

from install_pair import scheduler_install_guard
from scheduler_launchagent import checked, configuration, launchctl, management_lock, register, probe_ready


def request(path, payload):
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as connection:
        connection.settimeout(4)
        connection.connect(str(path))
        connection.sendall(json.dumps(payload).encode())
        connection.shutdown(socket.SHUT_WR)
        response = bytearray()
        while True:
            data = connection.recv(8192)
            if not data:
                break
            response.extend(data)
            assert len(response) <= 65536
    return json.loads(response)


def until(predicate, seconds=8):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        result = predicate()
        if result:
            return result
        time.sleep(.05)
    raise AssertionError("condition not reached within test deadline")


def main(core):
    root = Path.home() / ".xyzlcu"
    socket_path = root / "scheduler.sock"
    label = "com.xyztech.xyzlcu.scheduler.qa-" + uuid.uuid4().hex[:12]
    domain = "gui/" + str(os.getuid())
    target = domain + "/" + label
    manifest = root / (label + ".plist")
    assert not socket_path.exists(), "existing service; fixture refused"
    assert not manifest.exists()
    assert launchctl("print", target).returncode != 0
    assert configuration(core, label)["RunAtLoad"] is False
    assert configuration(core, label)["KeepAlive"] is False
    assert configuration(core, label)["AbandonProcessGroup"] is True
    started = None
    try:
        with management_lock(root):
            register(root, core, domain, label)
        # Verify no speculative startup.
        loaded = checked("print", target)
        print("REGISTERED_JOB", loaded[:1800], flush=True)
        assert not socket_path.exists(), "registration launched service unexpectedly"
        started = int(checked("kickstart", "-p", target))
        try:
            until(lambda: socket_path.exists())
        except AssertionError:
            print("STARTUP_DIAGNOSTIC", checked("print", target), flush=True)
            raise
        status = probe_ready(root, started)
        assert status["servicePID"] == started, status
        try:
            probe_ready(root, started + 1, timeout=1)
        except ValueError as error:
            assert "does not identify" in str(error),error
        else:
            raise AssertionError("wrong PID accepted")

        assert status["active"] is None and status["queued"] == []
        print("SERVICE_STARTUP", json.dumps(status,sort_keys=True), flush=True)
        plan = {"batch_id":"qa-no-binding","tasks":[{"id":"probe","session":"qa-no-such-binding","argv":["value","--id","no-target"]}]}
        refusal = request(socket_path, {"op":"submit","plan":plan})
        permitted = status["accessibilityAtStart"] and status["accessibilityNow"]
        expected = "BINDING_UNAVAILABLE" if permitted else "ACCESSIBILITY_NOT_GRANTED"
        assert refusal["code"] == expected, refusal
        assert request(socket_path, {"op":"pause"})["paused"]
        resumed = request(socket_path, {"op":"resume"})
        if permitted:
            assert resumed["paused"] is False,resumed
        else:
            assert resumed["code"] == "ACCESSIBILITY_NOT_GRANTED" and resumed["paused"],resumed
            assert not request(socket_path, {"op":"status"})["accepting"]
        assert request(socket_path, {"op":"stop"})["stopping"]
        until(lambda: not socket_path.exists())
        # Both service and batch lease must be free before bootout.
        with scheduler_install_guard(root):
            checked("bootout", target)
        assert launchctl("print", target).returncode != 0
        manifest.unlink()
        print("PASS: real GUI-domain bootstrap, explicit kickstart, PID and AX status, invalid submission refusal, graceful stop and bootout",flush=True)
    finally:
        # Only the uniquely named disposable job is eligible for cleanup.
        # Never bootout while the scheduler or a worker holds its lease.
        if not launchctl("print", target).returncode:
            if started is not None and socket_path.exists():
                status = request(socket_path, {"op":"status"})
                if status["servicePID"] == started:
                    request(socket_path, {"op":"stop"})
                    until(lambda: not socket_path.exists())
            with scheduler_install_guard(root):
                checked("bootout", target)
        if manifest.exists() and launchctl("print", target).returncode:
            manifest.unlink()


if __name__ == "__main__":
    main(Path(sys.argv[1]).resolve())
