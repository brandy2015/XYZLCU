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
    def run(tasks, timeout_ms=5000, slots=2, binary=core):
        payload = {"tasks":tasks,"timeout_ms":timeout_ms,"slots":slots}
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
