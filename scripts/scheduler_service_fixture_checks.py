"""Exercise real same-account service and pacing on disposable named fixtures."""
import json
import fcntl
import os
import socket
import subprocess
import time
import uuid
from pathlib import Path


def check_service(core, env, work, names, command, state, refresh_second, row):
    local_env={k:v for k,v in env.items() if not k.startswith("XYZLCU_")}
    local_env.update(XYZLCU_DAEMON="0",XYZLCU_AUTO_RESTART="0")
    root=Path.home()/".xyzlcu"
    path=root/"scheduler.sock"
    assert not path.exists(), "Existing scheduler service; refusing fixture interference"
    prefix="sv-"+uuid.uuid4().hex[:10]
    records=[]
    def plan(suffix, entries, **kw):
        id=prefix+"-"+suffix
        record=root/"scheduler-history"/(id+".json")
        assert not record.exists()
        records.append(record)
        return {"batch_id":id,"slots":1,"timeout_ms":5000,
                "tasks":[{"id":f"t{i}","session":names[s],"argv":a} for i,(s,a) in enumerate(entries)],**kw}
    def write(suffix,value):
        return plan(suffix,[(2,["set-text","--id","xyzlcu-fixture-text-0","--",value])])
    def request(op, p=None, batch_id=None):
        data={"op":op}
        if p is not None:data["plan"]=p
        if batch_id is not None:data["batch_id"]=batch_id
        with socket.socket(socket.AF_UNIX,socket.SOCK_STREAM) as c:
            c.settimeout(4)
            c.connect(str(path))
            c.sendall(json.dumps(data).encode());c.shutdown(socket.SHUT_WR)
            response=b""
            while True:
                b=c.recv(65536)
                if not b:break
                response+=b
                assert len(response)<=65536
        assert response, ("empty service reply",op, data.get("plan",{}).get("batch_id"))
        return json.loads(response)
    def until(pred,timeout=4):
        end=time.monotonic()+timeout
        while True:
            if pred():return
            assert time.monotonic()<end, "service fixture timeout"
            time.sleep(.02)
    def start(checkpoint=None):
        argv=[str(core.with_name("xyzlcu")),"schedule-service"]
        if checkpoint: argv += ["--checkpoint",checkpoint]
        p=subprocess.Popen(argv,env=local_env,
                           stdout=subprocess.DEVNULL,stderr=subprocess.PIPE)
        def ready():
            if p.poll() is not None: raise AssertionError(("service exited",p.returncode,p.stderr.read()))
            try:return path.exists() and request("status").get("servicePID")==p.pid
            except (OSError,ValueError,AssertionError):return False
        until(ready)
        assert request("status")["ok"]
        helper=Path(__file__).with_name("scheduler_client.py")
        status=subprocess.run(["python3",str(helper),"status"],env=local_env,
                              capture_output=True,text=True,timeout=6)
        assert status.returncode==0 and json.loads(status.stdout)["ok"],status
        return p
    def cleanup(p):
        if p.poll() is None:
            try:request("stop")
            except (OSError,ValueError):pass
            try:p.wait(timeout=8)
            except subprocess.TimeoutExpired:
                p.terminate();p.wait(timeout=8)
        p.stderr.close()
    def paused(suffix):
        armed=command("pause-first-read")
        expected=armed["cardReadCount"]+1
        p=plan(suffix,[(0,["wait-text","Missing service fixture","--gone","--timeout","0"])])
        return p,expected,work/f"release-read-{expected}"
    try:
        # Exact AX replacements followed by independent readback. The next
        # same-PID task is deliberately delayed after verified completion.
        p=plan("pace",[(2,["set-text","--id","xyzlcu-fixture-text-0","--","paced first"]),
                       (2,["set-text","--id","xyzlcu-fixture-text-0","--","paced second"])],
               interaction_interval_ms=250)
        r=subprocess.run([str(core),"schedule"],env=local_env,input=json.dumps(p),text=True,capture_output=True,timeout=8)
        result=json.loads(r.stdout)
        assert r.returncode==0,result
        a,b=result["results"]
        assert b["startedMs"]-a["finishedMs"]>=250,result
        assert refresh_second()["text"][0]=="paced second"
        row("verified AX writes enforce deterministic post-completion interval")
        service=start()
        try:
            duplicate=subprocess.run([str(core),"schedule-service"],env=local_env,capture_output=True,text=True,timeout=3)
            assert duplicate.returncode!=0
            # A partial client cannot hold admission indefinitely.
            with socket.socket(socket.AF_UNIX,socket.SOCK_STREAM) as stalled:
                stalled.settimeout(4);stalled.connect(str(path));stalled.sendall(b"{")
                begin=time.monotonic()
                status=request("status")
                assert status["active"] is None,status
                assert time.monotonic()-begin<2.5
        except Exception:
            cleanup(service);raise
        first,expected,release=paused("active")
        try:
            assert request("submit",first)["accepted"]
            until(lambda:state()["cardReadCount"]==expected,1.5)
            batches=[write(f"q{i}",f"service {i}") for i in range(8)]
            for item in batches:
                assert request("submit",item)["accepted"]
            assert request("submit",batches[0])["code"]=="DUPLICATE_ID"
            overflow=write("overflow","must not write")
            assert request("submit",overflow)["code"]=="QUEUE_FULL"
            assert request("status")["queued"]==[p["batch_id"] for p in batches]
            release.touch()
            until(lambda:request("status")["active"] is None and not request("status")["queued"],6)
            assert refresh_second()["text"][0]=="service 7"
            assert request("stop")["accepting"] is False
            assert service.wait(timeout=5)==0
            assert not path.exists()
            row("independent same-account clients share bounded FIFO; singleton, slow-input and overload protection")
        finally:
            release.touch();cleanup(service)
        # Pause and selective cancellation linearize with dequeue. Do not
        # pause the already-running AX worker or grant permission to replay.
        service=start()
        first,expected,release=paused("pause")
        try:
            assert request("submit",first)["accepted"]
            until(lambda:state()["cardReadCount"]==expected,1.5)
            keep=write("keep","resumed write")
            remove=write("remove","must not execute")
            assert request("submit",keep)["accepted"]
            assert request("submit",remove)["accepted"]
            assert request("pause")["paused"]
            assert request("pause")["accepting"] is False
            assert request("cancel-queued",batch_id=first["batch_id"])["code"]=="NOT_QUEUED"
            helper=Path(__file__).with_name("scheduler_client.py")
            cancelled=subprocess.run(["python3",str(helper),"cancel-queued",remove["batch_id"]],
                                     env=local_env,capture_output=True,text=True,timeout=6)
            assert cancelled.returncode==0,cancelled
            assert json.loads(cancelled.stdout)["state"]=="not_started_cancelled"
            assert request("cancel-queued",batch_id=remove["batch_id"])["ok"]
            assert request("submit",write("paused","must not execute"))["code"]=="SERVICE_PAUSED"
            release.touch()
            until(lambda:request("status")["active"] is None,4)
            status=request("status")
            assert status["queued"]==[keep["batch_id"]] and status["paused"],status
            phases={item["batch_id"]:item["state"] for item in status["batches"]}
            assert phases[first["batch_id"]]=="completed" and phases[remove["batch_id"]]=="not_started_cancelled" and phases[keep["batch_id"]]=="queued",status
            assert refresh_second()["text"][0]=="service 7"
            assert not (root/"scheduler-history"/(remove["batch_id"]+".json")).exists()
            assert request("resume")["accepting"]
            assert request("submit",remove)["code"]=="DUPLICATE_ID"
            until(lambda:request("status")["active"] is None and not request("status")["queued"],5)
            assert refresh_second()["text"][0]=="resumed write"
            phases={item["batch_id"]:item["state"] for item in request("status")["batches"]}
            assert phases[keep["batch_id"]]=="completed" and phases[remove["batch_id"]]=="not_started_cancelled",phases
            assert request("stop")["ok"] and service.wait(timeout=5)==0
            row("pause and resume gate batch admission; selective queued cancellation preserves active worker and deduplication")
        finally:
            release.touch();cleanup(service)
        service=start()
        first,expected,release=paused("stop")
        try:
            assert request("submit",first)["accepted"]
            until(lambda:state()["cardReadCount"]==expected,1.5)
            queued=write("discard","must not write")
            assert request("submit",queued)["accepted"]
            response=request("stop")
            assert response["active"]==first["batch_id"] and response["discarded"]==[queued["batch_id"]],response
            assert service.poll() is None
            release.touch()
            assert service.wait(timeout=6)==0
            assert not records[-1].exists() and refresh_second()["text"][0]=="resumed write"
            row("explicit stop discards queued work without terminating active batch")
        finally:
            release.touch();cleanup(service)
        # Explicit checkpoint suspend preserves waiting work on a clean
        # service exit. Volatile service cannot promise that preservation.
        service=start()
        try:
            assert request("suspend")["code"]=="CHECKPOINT_REQUIRED"
            assert request("stop")["ok"] and service.wait(timeout=5)==0
        finally:cleanup(service)
        checkpoint=prefix+"-suspend"
        checkpoint_file=root/("scheduler-queue-"+checkpoint+".json")
        assert not checkpoint_file.exists()
        first,expected,release=paused("susp-read")
        pending=write("susp-write","must remain queued on suspend")
        service=start(checkpoint)
        try:
            assert request("submit",first)["checkpointed"]
            until(lambda:state()["cardReadCount"]==expected,1.5)
            assert request("submit",pending)["checkpointed"]
            response=request("suspend")
            assert response["stopping"] and response["preservingWaiting"] and response["queued"]==[pending["batch_id"]],response
            release.touch()
            assert service.wait(timeout=6)==0
            saved=json.loads(checkpoint_file.read_text())
            assert [x["state"] for x in saved["rows"]]==["completed","queued"],saved
            assert refresh_second()["text"][0]=="resumed write"
            service.stderr.close()
            service=start(checkpoint)
            status=request("status")
            assert status["paused"] and status["awaitingPayload"]==[pending["batch_id"]],status
            assert request("cancel-queued",batch_id=pending["batch_id"])["ok"]
            assert request("stop")["ok"] and service.wait(timeout=5)==0
            assert refresh_second()["text"][0]=="resumed write"
            row("explicit checkpoint suspend preserves waiting work on clean exit; restart requires explicit recovery")
        finally:
            release.touch();cleanup(service)
            if checkpoint_file.exists():checkpoint_file.unlink()
        # Normal lifecycle signals preserve checkpointed waiting metadata.
        checkpoint=prefix+"-signal"
        checkpoint_file=root/("scheduler-queue-"+checkpoint+".json")
        assert not checkpoint_file.exists()
        first,expected,release=paused("sig-read")
        pending=write("sig-write","must remain queued after signal")
        service=start(checkpoint)
        try:
            assert request("submit",first)["checkpointed"]
            until(lambda:state()["cardReadCount"]==expected,1.5)
            assert request("submit",pending)["checkpointed"]
            assert request("pause")["paused"]
            release.touch()
            until(lambda:request("status")["active"] is None,5)
            assert request("status")["queued"]==[pending["batch_id"]]
            service.terminate()
            assert service.wait(timeout=6)==0
            saved=json.loads(checkpoint_file.read_text())
            assert [x["state"] for x in saved["rows"]]==["completed","queued"],saved
            assert refresh_second()["text"][0]=="resumed write"
            service.stderr.close()
            service=start(checkpoint)
            assert request("status")["awaitingPayload"]==[pending["batch_id"]]
            assert request("cancel-queued",batch_id=pending["batch_id"])["ok"]
            assert request("stop")["ok"] and service.wait(timeout=5)==0
            row("SIGTERM preserves checkpointed waiting metadata; no queued action executes")
        finally:
            release.touch();cleanup(service)
            if checkpoint_file.exists():checkpoint_file.unlink()
        # Kill only the disposable service supervisor, not its AX child.
        # A checkpoint must preserve intent uncertainty and pending order.
        checkpoint=prefix+"-recover"
        checkpoint_file=root/("scheduler-queue-"+checkpoint+".json")
        assert not checkpoint_file.exists()
        first,expected,release=paused("crash")
        service=start(checkpoint)
        marker="checkpoint-private-"+prefix
        p1=write("restore1",marker)
        p2=write("restore2","restored final")
        try:
            assert request("submit",first)["checkpointed"]
            until(lambda:state()["cardReadCount"]==expected,1.5)
            assert request("submit",p1)["checkpointed"]
            assert request("submit",p2)["checkpointed"]
            service.kill();service.wait(timeout=3)
            original=json.loads(checkpoint_file.read_text())
            assert [x["state"] for x in original["rows"]]==["dequeued","queued","queued"],original
            assert marker not in checkpoint_file.read_text() and checkpoint_file.stat().st_mode & 0o777 == 0o600
            release.touch()
            def lease_free():
                fd=os.open(root/"scheduler.lock",os.O_RDWR)
                try:
                    fcntl.flock(fd,fcntl.LOCK_EX|fcntl.LOCK_NB)
                    return True
                except BlockingIOError:return False
                finally:os.close(fd)
            until(lease_free,5)
            service.stderr.close()
            service=start(checkpoint)
            status=request("status")
            assert status["paused"] and status["awaitingPayload"]==[p1["batch_id"],p2["batch_id"]],status
            phases={r["batch_id"]:r["state"] for r in status["batches"]}
            assert phases[first["batch_id"]]=="outcome_uncertain_interrupted",status
            assert request("resume")["code"]=="PAYLOADS_REQUIRED"
            assert request("reattach",first)["code"]=="RECOVERY_PLAN_MISMATCH"
            altered=json.loads(json.dumps(p1));altered["tasks"][0]["argv"][-1]="not the same plan"
            assert request("reattach",altered)["code"]=="RECOVERY_PLAN_MISMATCH"
            assert request("reattach",p2)["reattached"]
            assert request("reattach",p1)["reattached"]
            assert request("status")["queued"]==[p1["batch_id"],p2["batch_id"]]
            assert refresh_second()["text"][0]=="resumed write"
            assert request("resume")["accepting"]
            until(lambda:request("status")["active"] is None and not request("status")["queued"],5)
            assert refresh_second()["text"][0]=="restored final"
            assert request("submit",p1)["code"]=="DUPLICATE_ID"
            assert request("stop")["ok"] and service.wait(timeout=5)==0
            row("checkpoint survives actual supervisor crash, preserves uncertain intent, requires exact payload reattachment and explicit FIFO resume")
        finally:
            release.touch()
            cleanup(service)
            if checkpoint_file.exists():checkpoint_file.unlink()
        # A corrupt or unsupported file must be refused, not silently reset.
        for bad in (b'{"schema":99,"rows":[]}',b'{"schema":1,"rows":',b'{"schema":1,"rows":[{"id":"bad","digest":"x","state":"queued"}]}'):
            assert not checkpoint_file.exists()
            fd=os.open(checkpoint_file,os.O_CREAT|os.O_EXCL|os.O_WRONLY,0o600)
            with os.fdopen(fd,"wb") as f: f.write(bad)
            try:
                r=subprocess.run([str(core),"schedule-service","--checkpoint",checkpoint],
                                 env=local_env,capture_output=True,timeout=5)
                assert r.returncode==6 and checkpoint_file.read_bytes()==bad and not path.exists(),r
            finally:checkpoint_file.unlink()
        row("invalid checkpoint schema, incomplete JSON and invalid digest refuse startup without replacing the original")
    finally:
        for p in records:
            if p.exists():p.unlink()
