"""Owned local stream queue; uses only existing named native fixtures."""
import json
import os
from pathlib import Path
import select
import subprocess
import time
import uuid


def check_stream(core, env, work, names, second, command, state, refresh_second, row):
    local_env = {k:v for k,v in env.items() if not k.startswith("XYZLCU_")}
    local_env.update(XYZLCU_DAEMON="0", XYZLCU_AUTO_RESTART="0")
    prefix = "sq-"+uuid.uuid4().hex[:10]
    owned = set()
    root = Path.home()/".xyzlcu"/"scheduler-history"
    def plan(suffix, session, argv):
        batch_id=prefix+"-"+suffix
        path=root/(batch_id+".json")
        assert not path.exists(), path
        owned.add(path)
        return {"batch_id":batch_id,"slots":1,"timeout_ms":5000,
                "tasks":[{"id":"task","session":names[session],"argv":argv}]}
    def write(suffix, value):
        return plan(suffix,2,["set-text","--id","xyzlcu-fixture-text-0","--",value])
    class Stream:
        def __init__(self):
            self.proc=subprocess.Popen([str(core.with_name("xyzlcu")),"schedule-serve"],env=local_env,
                                       stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
            self.buffer=b""
            self.frames=[]
        def recv(self, timeout=5):
            end=time.monotonic()+timeout
            while b"\n" not in self.buffer:
                ready,_,_=select.select([self.proc.stdout],[],[],max(0,end-time.monotonic()))
                assert ready,("stream output timeout",self.frames)
                data=os.read(self.proc.stdout.fileno(),65536)
                assert data,("stream ended prematurely",self.frames)
                self.buffer+=data
            line,self.buffer=self.buffer.split(b"\n",1)
            result=json.loads(line)
            self.frames.append(result)
            return result
        def send(self, obj):
            self.proc.stdin.write(json.dumps(obj,separators=(",",":")).encode()+b"\n")
            self.proc.stdin.flush()
        def until(self, event, batch=None):
            while True:
                frame=self.recv()
                if frame["event"]==event and (batch is None or frame.get("batch_id")==batch): return frame
        def close(self):
            if self.proc.stdin and not self.proc.stdin.closed: self.proc.stdin.close()
        def finish(self, expected):
            self.close()
            result=self.until("stopped")
            assert result["exitCode"]==expected,result
            assert self.proc.wait(timeout=6)==expected,self.frames
        def cleanup(self):
            self.close()
            # The test owns only the stream supervisor. Release its provider
            # before calling this; never terminate a target or AX worker.
            if self.proc.poll() is None:
                try: self.proc.wait(timeout=7)
                except subprocess.TimeoutExpired:
                    self.proc.kill();self.proc.wait(timeout=3)
            self.proc.stdout.close();self.proc.stderr.close()
    def armed_read(suffix, failing=False):
        armed=command("pause-first-read")
        expected=armed["cardReadCount"]+1
        release=work/f"release-read-{expected}"
        argv=(["find","--role","AXGroup","--title","Absent stream group","--all"] if failing
              else ["wait-text","Missing stream fixture","--gone","--timeout","0"])
        return plan(suffix,0,argv),expected,release
    def wait_paused(expected):
        end=time.monotonic()+1.2
        while state()["cardReadCount"]!=expected:
            assert time.monotonic()<end,("provider not paused",state())
            time.sleep(.01)
    try:
        first,expected,release=armed_read("active")
        stream=Stream()
        try:
            assert stream.recv()["event"]=="ready"
            stream.send(first);stream.until("accepted",first["batch_id"]);stream.until("starting",first["batch_id"])
            wait_paused(expected)
            queued=[write(f"q{i}",f"stream value {i}") for i in range(8)]
            for i,p in enumerate(queued):
                stream.send(p)
                ack=stream.until("accepted",p["batch_id"])
                assert ack["queued"]==i+1 and ack["durable"] is False,ack
            stream.send(queued[0])
            assert stream.until("rejected",queued[0]["batch_id"])["reason"]=="duplicate_stream_id"
            overflow=write("overflow","must not write")
            stream.send(overflow)
            assert stream.until("rejected",overflow["batch_id"])["reason"]=="queue_full"
            stream.close()
            release.touch()
            stream.finish(0)
            order=[f["batch_id"] for f in stream.frames if f["event"]=="result"]
            assert order==[first["batch_id"]]+[p["batch_id"] for p in queued],order
            assert all(f["exitCode"]==0 for f in stream.frames if f["event"]=="result"),stream.frames
            assert refresh_second()["text"][0]=="stream value 7"
            assert not (root/(overflow["batch_id"]+".json")).exists()
            row("live stream queues eight batches, refuses duplicate and overflow, drains FIFO on EOF")
        finally:
            release.touch();stream.cleanup()
        # Rebind the queued target to the same window with a new focus UUID.
        # Binding identity, not just PID or geometry, must be checked.
        first,expected,release=armed_read("pinned")
        stream=Stream()
        try:
            stream.recv();stream.send(first);stream.until("starting",first["batch_id"])
            wait_paused(expected)
            stale=write("stale","must not write after rebind")
            later=write("later","must not write after failure")
            stream.send(stale);stream.until("accepted",stale["batch_id"])
            stream.send(later);stream.until("accepted",later["batch_id"])
            named=dict(local_env,XYZLCU_SESSION=names[2])
            for args in (["focus","stop"],["focus","start","--window-id",str(second["windowIDs"][0]),"--no-border"]):
                result=subprocess.run([str(core),*args],env=named,capture_output=True,text=True,timeout=3)
                assert result.returncode==0,result
            stream.close();release.touch()
            stream.finish(4)
            error=next(f for f in stream.frames if f["event"]=="batch_error")
            assert error["batch_id"]==stale["batch_id"] and error["retrySafe"] is False,error
            assert any(f["event"]=="not_started" and f["batch_id"]==later["batch_id"] for f in stream.frames)
            assert refresh_second()["text"][0]=="stream value 7"
            assert not any((root/(p["batch_id"]+".json")).exists() for p in (stale,later))
            row("queued rebind refuses stale identity and halts later batches before any write")
        finally:
            release.touch();stream.cleanup()
        # Protocol failure must not reinterpret an oversized suffix.
        for data,reason in [(b"{"*262145+b"\n","frame_too_large"),(b"{}",None)]:
            result=subprocess.run([str(core),"schedule-serve"],env=local_env,input=data,capture_output=True,timeout=6)
            frames=[json.loads(line) for line in result.stdout.splitlines()]
            assert result.returncode==6 and frames[-1]["event"]=="stopped",frames
            assert not any(f["event"]=="starting" for f in frames),frames
            if reason: assert any(f.get("reason")==reason for f in frames),frames
        row("oversized or unterminated stream frames fail closed without dispatch")
    finally:
        for p in owned:
            if p.exists(): p.unlink()
