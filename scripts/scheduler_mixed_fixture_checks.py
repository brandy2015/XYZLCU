"""Mixed scheduler load against two owned native fixtures; optional launchd gate."""
import concurrent.futures
import hashlib
import json
import os
from pathlib import Path
import subprocess
import threading
import time
import uuid

from install_pair import scheduler_install_guard
from scheduler_launchagent import checked, launchctl, management_lock, register, probe_ready
from scheduler_launchagent_test import request, until
from scheduler_service_soak import sample


def check_mixed_service(core, env, names, command, refresh_second, row, launchd=False):
    root = Path.home() / ".xyzlcu"
    path = root / "scheduler.sock"
    assert not os.path.lexists(path), "existing service; refusing fixture interference"
    history = root / "scheduler-history"
    seconds = 0 if launchd else int(os.environ.get("XYZLCU_QA_MIXED_SECONDS", "60"))
    assert launchd or 10 <= seconds <= 3600, "mixed duration must be 10...3600 seconds"
    # The service reserves at most 128 IDs. Space batches by a deterministic
    # cadence so a single service can cover the requested interval.
    cadence = max(1.0, seconds / 100.0)
    prefix = "mx-" + uuid.uuid4().hex[:10]
    records = []
    local_env = {k:v for k,v in env.items() if not k.startswith("XYZLCU_")}
    local_env.update(XYZLCU_DAEMON="0", XYZLCU_AUTO_RESTART="0")
    proc = None
    pid = None
    target = None
    manifest = None
    service_id = None
    stopped = threading.Event()
    success = False
    def status():
        value = request(path, {"op":"status"})
        assert value["servicePID"] == pid and value["serviceID"] == service_id, value
        assert value["accessibilityAtStart"] and value["accessibilityNow"], value
        return value
    def owned_status():
        value = request(path, {"op":"status"})
        assert value["servicePID"] == pid and value["serviceID"] == service_id, value
        return value
    def task(id, index, argv):
        return {"id":id,"session":names[index],"argv":argv}
    def batch(number):
        id = prefix + "-" + str(number)
        record = history / (id + ".json")
        assert not os.path.lexists(record), record
        records.append(record)
        left = f"{prefix}-a-{number}"
        right = f"{prefix}-b-{number}"
        field = "xyzlcu-fixture-text-0"
        plan = {"batch_id":id,"slots":2,"timeout_ms":5000,
                "tasks":[task("write-a",0,["set-text","--id",field,"--",left]),
                         task("write-b",2,["set-text","--id",field,"--",right]),
                         task("read-a",0,["value","--id",field]),
                         task("read-b",2,["value","--id",field])]}
        start = time.monotonic()
        ack = request(path, {"op":"submit","plan":plan})
        assert ack.get("accepted") is True and ack.get("batch_id") == id, ack
        def finished():
            state = status()
            item = next((v for v in state["batches"] if v["batch_id"] == id), None)
            assert item is not None, state
            if item["state"] in ("queued","dequeued"):
                return False
            assert item["state"] == "completed", state
            return True
        try:
            until(finished, seconds=8)
        except Exception as exc:
            evidence = json.loads(record.read_text()) if record.exists() else {}
            states = [(t["id"],t["state"]) for t in evidence.get("tasks",[])]
            raise AssertionError(f"batch {id} failed: {type(exc).__name__}; journal states={states}") from exc
        # Independent AppKit provider readback, not merely supervisor success.
        a, b = command("refresh"), refresh_second()
        assert a["text"][0] == left and b["text"][0] == right, (a["text"],b["text"])
        assert not a["everFrontmost"] and not b["everFrontmost"], "fixture activated"
        journal = json.loads(record.read_text())
        assert journal["batchID"] == id and journal["supervisorPID"] == pid and journal["phase"] == "finished",journal
        assert [t["state"] for t in journal["tasks"]] == ["completed"] * 4, journal
        assert all(t["workerPID"] > 0 for t in journal["tasks"]),journal
        return (time.monotonic()-start)*1000
    def observer():
        count = 0
        while not stopped.is_set():
            status()
            count += 1
            stopped.wait(.1)
        return count
    try:
        # Refuse capacity contention rather than remove unrelated records.
        existing = list(history.glob("*.json")) if history.exists() else []
        assert len(existing) <= 27, "not enough journal capacity for independent soak"
        if launchd:
            qa = Path(os.environ["XYZLCU_QA_LAUNCHD_CORE"]).resolve()
            with qa.open("rb") as actual, core.open("rb") as expected:
                assert hashlib.file_digest(actual,"sha256").digest() == hashlib.file_digest(expected,"sha256").digest(), "launchd executable must match test core"
            subprocess.run(["/usr/bin/codesign","--verify","--strict",str(qa)],check=True,timeout=10)
            label = "com.xyztech.xyzlcu.scheduler.qa-" + uuid.uuid4().hex[:12]
            domain = "gui/" + str(os.getuid())
            target = domain + "/" + label
            manifest = root / (label + ".plist")
            with management_lock(root):
                register(root,qa,domain,label)
            pid = int(checked("kickstart","-p",target))
        else:
            proc = subprocess.Popen([str(core),"schedule-service"],env=local_env,
                                    stdout=subprocess.DEVNULL,stderr=subprocess.PIPE)
            pid = proc.pid
        ready = probe_ready(root,pid)
        service_id = ready["serviceID"]
        if not ready["accessibilityAtStart"] or not ready["accessibilityNow"]:
            # No request containing actual writes is sent in an untrusted process.
            row("launchd native AX mixed batch" if launchd else "mixed AX soak","SKIP",
                "Accessibility denied for this service identity; no task submitted")
            success = True
            return
        initial = sample(pid)
        if launchd:
            latency = batch(0)
            row("launchd actual native AX read/write with independent two-PID readback",reason=f"batchMs={latency:.2f}")
        else:
            started = time.monotonic()
            deadline = started + seconds
            latencies = []
            peak = initial["rssKiB"]
            with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
                futures = [pool.submit(observer) for _ in range(2)]
                try:
                    while time.monotonic() < deadline and len(latencies) < 100:
                        tick = time.monotonic()
                        latencies.append(batch(len(latencies)))
                        peak = max(peak,sample(pid)["rssKiB"])
                        for future in futures:
                            if future.done(): future.result()
                        stopped.wait(max(0,min(cadence-(time.monotonic()-tick),deadline-time.monotonic())))
                    # Keep status observers active for the entire interval.
                    stopped.wait(max(0,deadline-time.monotonic()))
                finally:
                    stopped.set()
                observations = sum(f.result() for f in futures)
            final = sample(pid)
            assert latencies and final["openFDs"] <= initial["openFDs"]+2,(initial,final)
            metrics = {"seconds":round(time.monotonic()-started,2),"batches":len(latencies),
                       "axTasks":len(latencies)*4,"writes":len(latencies)*2,"reads":len(latencies)*2,
                       "statusObserverRequests":observations,"initial":initial,"final":final,
                       "peakRSSKiB":max(peak,final["rssKiB"]),"maxBatchMs":round(max(latencies),2)}
            row("mixed native AX tasks with concurrent service status readers and independent readback",
                reason=json.dumps(metrics,sort_keys=True))
        success = True
    finally:
        stopped.set()
        # Stop only the verified owned service, never a running AX worker.
        if service_id is not None and path.exists():
            owned_status()
            request(path,{"op":"stop"})
            until(lambda: not path.exists(),seconds=12)
        if proc is not None:
            if service_id is None and proc.poll() is None:
                # Owned process with no submitted work; ordinary shutdown only.
                proc.terminate()
            exit_code = proc.wait(timeout=12)
            diagnostics = proc.stderr.read().decode(errors="replace")
            proc.stderr.close()
            if exit_code != 0:
                # Do not mask the original failure with a cleanup assertion.
                print(f"OWNED_SERVICE_EXIT code={exit_code}",flush=True)
                for line in diagnostics.splitlines():
                    if line.startswith("scheduler-service failure: "):
                        print(line,flush=True)
                if success:
                    raise AssertionError(f"service failed during cleanup: {exit_code}")
        with scheduler_install_guard(root):
            if target is not None and launchctl("print",target).returncode == 0:
                checked("bootout",target)
            if manifest is not None and manifest.exists():
                manifest.unlink()
            if success:
                for record in records:
                    if record.exists():
                        data = json.loads(record.read_text())
                        assert data["supervisorPID"] == pid and data["phase"] == "finished",data
                        record.unlink()
