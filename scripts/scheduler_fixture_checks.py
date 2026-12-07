"""Scheduler admission and real named native writes against owned fixtures."""
import json
import os
import subprocess
import time
from pathlib import Path


def check_scheduler(core, env, work, names, first, second, command, state, refresh_second, row):
    supervisor_env = {k:v for k,v in env.items() if not k.startswith("XYZLCU_")}
    supervisor_env.update(XYZLCU_DAEMON="0", XYZLCU_AUTO_RESTART="0")
    client = core.with_name("xyzlcu")
    def task(id, index, argv):
        return {"id":id, "session":names[index], "argv":argv}
    def write(id, index, field, text):
        return task(id,index,["set-text","--role","AXTextField","--id",f"xyzlcu-fixture-text-{field}","--",text])
    def run(tasks, timeout_ms=5000, slots=2, binary=core, resource_policy=None, batch_id=None):
        payload = {"tasks":tasks,"timeout_ms":timeout_ms,"slots":slots}
        if resource_policy is not None: payload["resource_policy"] = resource_policy
        if batch_id is not None: payload["batch_id"] = batch_id
        r = subprocess.run([str(binary),"schedule"],env=supervisor_env,input=json.dumps(payload),
                           capture_output=True,text=True,timeout=15)
        return r.returncode,json.loads(r.stdout)
    a = command("refresh")
    b = refresh_second()
    bad = [write("never",0,0,"must not write"), task("unbound",3,["value"])]
    code, result = run(bad)
    assert code != 0 and "no task launched" in result["error"], result
    assert command("refresh")["text"] == a["text"], result
    row("whole plan validation rejects unbound task before any earlier write")
    code,result = run([write("a1",0,0,"scheduler first"),
                       write("a2",1,1,"scheduler second"),
                       write("b1",2,0,"scheduler other"),
                       task("a3",0,["value","--id","xyzlcu-fixture-text-0"])],binary=client)
    assert code == 0 and result["peakWorkers"] == 2, result
    rows = {item["id"]:item for item in result["results"]}
    assert all(item["state"] == "completed" for item in rows.values()),rows
    assert rows["a2"]["startedMs"] >= rows["a1"]["finishedMs"],rows
    assert rows["a3"]["startedMs"] >= rows["a2"]["finishedMs"],rows
    assert rows["b1"]["startedMs"] < rows["a1"]["finishedMs"],rows
    assert rows["a3"]["result"]["value"] == "scheduler first", rows
    assert all(item["result"].get("globalEventsPosted",0)==0 for item in rows.values()), rows
    assert command("refresh")["text"] == ["scheduler first","scheduler second"]
    assert refresh_second()["text"][0] == "scheduler other"
    row("same-PID FIFO, cross-PID overlapping workers and exact AX write readback")
    # Failed operation conservatively blocks all subsequent same-PID tasks.
    code,result=run([task("missing",0,["find","--title","No such scheduler fixture"]),
                     write("blocked",1,1,"must not execute"),
                     write("other",2,0,"other continues")])
    rows={item["id"]:item for item in result["results"]}
    assert code != 0 and rows["missing"]["state"]=="failed_or_uncertain",rows
    assert rows["blocked"]["state"]=="not_started_predecessor_failed",rows
    assert rows["other"]["state"]=="completed",rows
    assert command("refresh")["text"][1]=="scheduler second"
    assert refresh_second()["text"][0]=="other continues"
    row("failed same-PID predecessor blocks its queue while other PID continues")
    armed=command("pause-first-read")
    expected=armed["cardReadCount"]+1
    try:
        began=time.monotonic()
        code,result=run([task("stalled",0,["wait-text","Missing stalled scheduler","--gone","--timeout","10"]),
                         write("queued",1,1,"must not execute"),
                         write("parallel",2,0,"parallel while stalled")],timeout_ms=800)
        elapsed=time.monotonic()-began
        rows={item["id"]:item for item in result["results"]}
        assert state()["cardReadCount"] == expected, (state(),expected)
        assert code == 75 and rows["stalled"]["state"]=="outcome_uncertain_deadline",rows
        assert rows["queued"]["state"]=="not_started_deadline",rows
        assert rows["parallel"]["state"]=="completed",rows
        assert elapsed<1.8,elapsed
        worker=rows["stalled"]["workerPID"]
        os.kill(worker,0) # liveness only; never signal the running worker
        blocked_code,blocked=run([task("next",2,["value","--id","xyzlcu-fixture-text-0"])])
        assert blocked_code==6 and blocked["code"]=="SCHEDULER_BUSY",blocked
        assert refresh_second()["text"][0]=="parallel while stalled"
        row("stalled PID does not block other PID; deadline preserves child lease and refuses new batch",
            reason=f"returnMs={elapsed*1000:.2f}")
    finally:
        (work/f"release-read-{expected}").touch()
    command("refresh")
    until=time.monotonic()+5
    while True:
        code,result=run([task("recovered",2,["value","--id","xyzlcu-fixture-text-0"])])
        if code==0: break
        assert result.get("code")=="SCHEDULER_BUSY" and time.monotonic()<until,result
        time.sleep(.05)
    assert result["results"][0]["result"]["value"]=="parallel while stalled",result
    assert command("refresh")["text"] == ["scheduler first","scheduler second"]
    assert not command("refresh")["everFrontmost"] and not refresh_second()["everFrontmost"]
    row("scheduler lease recovers after actual child exit; no queued write or foreground change")

    # Priority can select ready tasks across apps, but never reorder an
    # application's own queue. Old plans still use priority zero.
    low=write("low",0,0,"priority low")
    high=write("high",1,1,"priority high"); high["priority"]=9
    medium=write("medium",2,0,"priority medium"); medium["priority"]=5
    code,result=run([low,high,medium],slots=1)
    rows={item["id"]:item for item in result["results"]}
    assert code==0 and result["peakWorkers"]==1,rows
    assert rows["medium"]["finishedMs"]<=rows["low"]["startedMs"],rows
    assert rows["low"]["finishedMs"]<=rows["high"]["startedMs"],rows
    assert command("refresh")["text"]==["priority low","priority high"]
    row("ready-task priority wins across PIDs but cannot bypass same-PID FIFO")
    # Cross-PID forward reference is legal; the dependency is dispatched first.
    dependent=write("dependent",0,0,"after dependency"); dependent.update(priority=9,depends_on=["parent"])
    parent=write("parent",2,0,"dependency parent")
    code,result=run([dependent,parent])
    rows={item["id"]:item for item in result["results"]}
    assert code==0 and rows["parent"]["finishedMs"]<=rows["dependent"]["startedMs"],rows
    assert rows["dependent"]["depends_on"]==["parent"],rows
    assert command("refresh")["text"][0]=="after dependency"
    row("explicit cross-PID forward dependency waits for verified completion")
    # A graph with no explicit cycle may become cyclic once same-PID FIFO
    # is applied. Reject before any write. Also verify explicit cycles.
    a=write("cycle-a",0,0,"must not write"); a["depends_on"]=["cycle-b"]
    b=write("cycle-b",1,1,"must not write")
    before=command("refresh")["text"]
    code,result=run([a,b])
    assert code==4 and "cycle" in result["error"].lower(),result
    b["depends_on"]=["cycle-a"]
    code,result=run([a,b])
    assert code==4,result
    assert command("refresh")["text"]==before
    row("explicit and combined FIFO dependency cycles reject entire plan before dispatch")
    # A failed parent blocks dependent tasks across applications and
    # propagates through implicit same-PID edges. Unrelated ready work succeeds.
    independent=write("independent",2,0,"independent success")
    fail=task("fail",0,["find","--title","No such DAG fixture"])
    dependent=write("cross-blocked",2,0,"must not write");dependent["depends_on"]=["fail"]
    chained=write("chain-blocked",1,1,"must not write");chained["depends_on"]=["cross-blocked"]
    code,result=run([independent,fail,dependent,chained])
    rows={item["id"]:item for item in result["results"]}
    assert code!=0 and rows["independent"]["state"]=="completed",rows
    assert rows["fail"]["state"]=="failed_or_uncertain",rows
    assert rows["cross-blocked"]["state"]=="not_started_dependency_failed" and "fail" in rows["cross-blocked"]["blockedBy"],rows
    assert rows["chain-blocked"]["state"]=="not_started_dependency_failed" and "cross-blocked" in rows["chain-blocked"]["blockedBy"],rows
    assert command("refresh")["text"]==before
    assert refresh_second()["text"][0]=="independent success"
    row("cross-PID dependency failure propagates transitively without replay; independent work completes")

    # Real adaptive sampling with an owned temporarily paused provider.
    # Do not assert a specific CPU utilization or force OS memory pressure.
    import threading
    armed=command("pause-first-read")
    expected=armed["cardReadCount"]+1
    release=work/f"release-read-{expected}"
    timer=threading.Timer(1.35,release.touch)
    timer.start()
    try:
        read=task("adaptive-read",0,["wait-text","Missing adaptive fixture","--gone","--timeout","0"])
        later=write("adaptive-write",1,1,"adaptive FIFO")
        other=write("adaptive-other",2,0,"adaptive independent")
        code,result=run([read,later,other],timeout_ms=6000,slots=2,resource_policy="adaptive")
        rows={item["id"]:item for item in result["results"]}
        resource=result["resource"]
        assert code==0 and all(r["state"]=="completed" for r in rows.values()),result
        assert resource["mode"]=="adaptive" and resource["samples"]>=3,resource
        assert 0<=resource["minSlots"]<=resource["maxSlots"]<=2,resource
        assert resource["perPIDLimit"]==1 and resource["backpressureMs"]>0,resource
        assert 1<=result["peakWorkers"]<=2,result
        assert rows["adaptive-write"]["startedMs"]>=rows["adaptive-read"]["finishedMs"],rows
        assert state()["cardReadCount"]>=expected,state()
        assert command("refresh")["text"][1]=="adaptive FIFO"
        assert refresh_second()["text"][0]=="adaptive independent"
        assert not command("refresh")["everFrontmost"] and not refresh_second()["everFrontmost"]
        row("adaptive native sampling and backpressure preserve FIFO, exact writes and foreground",
            reason=json.dumps(resource,sort_keys=True)+f" peakWorkers={result['peakWorkers']}")
    finally:
        timer.cancel()
        release.touch()

    # Journal files belong only to this disposable fixture; never remove
    # or overwrite records from another batch.
    import uuid
    prefix="qa-"+uuid.uuid4().hex[:14]
    done_id=prefix+"-done"
    crash_id=prefix+"-crash"
    cancel_id=prefix+"-stop"
    root=Path.home()/".xyzlcu"/"scheduler-history"
    archive=Path.home()/".xyzlcu"/"scheduler-archive"
    owned=[root/(x+".json") for x in (done_id,crash_id,cancel_id)]+[archive/(done_id+".json")]
    assert not any(p.exists() for p in owned)
    def inspect(verb, id=None, binary=client):
        args=[str(binary),verb]+([id] if id else [])
        result=subprocess.run(args,env=supervisor_env,capture_output=True,text=True,timeout=5)
        return result.returncode,json.loads(result.stdout)
    try:
        marker="fixture-private-"+prefix
        code,result=run([write("journal-write",0,0,marker)],batch_id=done_id)
        assert code==0 and result["batch_id"]==done_id,result
        code,status=inspect("schedule-status",done_id)
        assert code==0 and status["record"]["phase"]=="finished" and status["record"]["tasks"][0]["state"]=="completed",status
        assert status["record"]["supervisorProcessStart"]
        assert status["observation"]["supervisor"] in ("notPresentAtProbe","identityChanged"),status
        assert status["observation"]["retrySafe"] is False and status["livenessVerified"] is False
        watched=subprocess.run([str(client),"schedule-watch",done_id,"--timeout-ms","1000"],env=supervisor_env,capture_output=True,text=True,timeout=5)
        frames=[json.loads(line) for line in watched.stdout.splitlines()]
        assert watched.returncode==0 and len(frames)==1 and frames[0]["stopReason"]=="record_terminal",watched
        row("completed journal watch emits terminal snapshot without retry permission")
        assert marker not in owned[0].read_text() and (owned[0].stat().st_mode & 0o777)==0o600
        code,history=inspect("schedule-history")
        assert code==0 and any(x["batchID"]==done_id for x in history["records"]),history
        code,result=run([write("duplicate",0,0,"must not write")],batch_id=done_id)
        assert code==6 and result["code"]=="SCHEDULER_BATCH_EXISTS",result
        assert command("refresh")["text"][0]==marker
        row("private metadata history, completed state and duplicate batch refusal without write")
        original=owned[0].read_bytes()
        code,archived=inspect("schedule-archive",done_id)
        assert code==0 and archived["archived"] and archived["batchIDReusable"] is False,archived
        assert not owned[0].exists() and owned[3].read_bytes()==original
        code,status=inspect("schedule-status",done_id)
        assert code==0 and status["archived"] and status["record"]["phase"]=="finished",status
        code,listed=inspect("schedule-archive-history")
        assert code==0 and any(x["batchID"]==done_id for x in listed["records"]),listed
        code,listed=inspect("schedule-history")
        assert code==0 and not any(x["batchID"]==done_id for x in listed["records"]),listed
        watched=subprocess.run([str(client),"schedule-watch",done_id,"--timeout-ms","1000"],env=supervisor_env,capture_output=True,text=True,timeout=5)
        assert watched.returncode==0 and json.loads(watched.stdout)["archived"],watched
        code,result=run([write("duplicate-archive",0,0,"must not write")],batch_id=done_id)
        assert code==6 and result["code"]=="SCHEDULER_BATCH_EXISTS",result
        assert command("refresh")["text"][0]==marker
        row("archive preserves original private record, releases history slot and retains batch deduplication")
        armed=command("pause-first-read")
        expected=armed["cardReadCount"]+1
        prior=armed["text"]
        payload={"batch_id":cancel_id,"slots":1,"timeout_ms":10000,
                 "tasks":[task("active-reader",0,["wait-text","Missing cancel fixture","--gone","--timeout","0"]),
                          write("pending-write",1,1,"must not dispatch"),
                          write("other-pending",2,0,"must not dispatch")]}
        other_prior=refresh_second()["text"]
        proc=subprocess.Popen([str(core),"schedule"],env=supervisor_env,stdin=subprocess.PIPE,
                              stdout=subprocess.PIPE,stderr=subprocess.PIPE)
        try:
            proc.stdin.write(json.dumps(payload).encode());proc.stdin.close();proc.stdin=None
            until=time.monotonic()+1.5
            while True:
                if owned[2].exists():
                    code,status=inspect("schedule-status",cancel_id)
                    if code==0 and status["record"]["tasks"][0]["state"]=="running" and state()["cardReadCount"]==expected: break
                assert proc.poll() is None and time.monotonic()<until,("cancel fixture not reached",state())
                time.sleep(.02)
            code,busy=inspect("schedule-archive",cancel_id)
            assert code==6 and busy["code"]=="SCHEDULER_BUSY",busy
            code,cancelled=inspect("schedule-cancel",cancel_id)
            assert code==0 and cancelled["cancelRequested"] and cancelled["runningTasksCancelled"] is False,cancelled
            assert cancelled["retrySafe"] is False
            code,repeated=inspect("schedule-cancel",cancel_id)
            assert code==0 and repeated["record"]["cancelRequestedAt"]==cancelled["record"]["cancelRequestedAt"],repeated
            until=time.monotonic()+1.0
            while True:
                code,status=inspect("schedule-status",cancel_id)
                states=[x["state"] for x in status["record"]["tasks"]]
                if states[1:]==["not_started_cancelled","not_started_cancelled"]: break
                assert proc.poll() is None and time.monotonic()<until,status
                time.sleep(.02)
            assert states[0]=="running",states
            row("real queued cancellation linearizes before dispatch and leaves active worker running")
        finally:
            (work/f"release-read-{expected}").touch()
            output,errors=proc.communicate(timeout=12)
        result=json.loads(output)
        assert proc.returncode==1 and [x["state"] for x in result["results"]]==["completed","not_started_cancelled","not_started_cancelled"],result
        assert command("refresh")["text"]==prior and refresh_second()["text"]==other_prior
        code,late=inspect("schedule-cancel",cancel_id)
        assert code==4,late
        row("cancelled batch preserves running result and never performs either queued write")
        armed=command("pause-first-read")
        expected=armed["cardReadCount"]+1
        payload={"batch_id":crash_id,"slots":1,"timeout_ms":10000,
                 "tasks":[task("crash-reader",0,["wait-text","No such crash fixture","--gone","--timeout","10"]),
                          write("crash-queued",1,1,"must never dispatch")]}
        previous=armed["text"]
        proc=subprocess.Popen([str(core),"schedule"],env=supervisor_env,stdin=subprocess.PIPE,
                              stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
        try:
            proc.stdin.write(json.dumps(payload).encode()); proc.stdin.close()
            until=time.monotonic()+1.5
            while True:
                if owned[1].exists():
                    code,status=inspect("schedule-status",crash_id)
                    record=status.get("record",{})
                    if code==0 and record["tasks"][0]["state"]=="running" and state()["cardReadCount"]==expected: break
                assert proc.poll() is None and time.monotonic()<until,("did not reach paused provider",state())
                time.sleep(.02)
            assert record["phase"]=="active" and record["tasks"][1]["state"]=="queued",record
            assert status["observation"]["supervisor"]=="identityMatches",status
            assert status["observation"]["workers"][0]["identity"]=="identityMatches",status
            watch=subprocess.run([str(client),"schedule-watch",crash_id,"--timeout-ms","100"],env=supervisor_env,capture_output=True,text=True,timeout=5)
            frames=[json.loads(line) for line in watch.stdout.splitlines()]
            assert watch.returncode==75 and frames[-1]["stopReason"]=="watch_deadline",watch
            assert frames[0]["record"]["phase"]=="active" and frames[0]["observation"]["identityOnly"],frames
            row("active watch observes supervisor and worker birth, then exits on bounded deadline")
            code,busy=inspect("schedule-recover",crash_id)
            assert code==6 and busy["code"]=="SCHEDULER_BUSY",busy
            # Simulate a supervisor crash; NEVER terminate its AX child or target.
            proc.kill(); proc.wait(timeout=3)
            code,observed=inspect("schedule-status",crash_id)
            assert code==0 and observed["observation"]["supervisor"] in ("notPresentAtProbe","identityChanged"),observed
            assert observed["observation"]["workers"][0]["identity"]=="identityMatches",observed
            row("crashed supervisor distinguished from still-live worker; record stays uncertain")
            code,busy=inspect("schedule-recover",crash_id)
            assert code==6 and busy["code"]=="SCHEDULER_BUSY",busy
            row("live journal state and recovery refusal while supervisor or inherited child holds lease")
        finally:
            if proc.poll() is None: proc.kill(); proc.wait(timeout=3)
            (work/f"release-read-{expected}").touch()
        command("refresh")
        until=time.monotonic()+5
        while True:
            code,result=inspect("schedule-recover",crash_id)
            if code==0: break
            assert result.get("code")=="SCHEDULER_BUSY" and time.monotonic()<until,result
            time.sleep(.05)
        record=result["record"]
        assert result["replayed"] is False and record["phase"]=="interrupted",result
        assert [x["state"] for x in record["tasks"]]==["outcome_uncertain_interrupted","not_started_interrupted"],record
        assert command("refresh")["text"]==previous
        code,again=inspect("schedule-recover",crash_id)
        assert code==0 and again["record"]==record,again
        row("real supervisor crash recovered conservatively after child exit; no replay, idempotent record")
    finally:
        for path in owned:
            if path.exists(): path.unlink()

    from scheduler_stream_fixture_checks import check_stream
    check_stream(core, env, work, names, second, command, state, refresh_second, row)

    from scheduler_service_fixture_checks import check_service
    check_service(core, env, work, names, command, state, refresh_second, row)
