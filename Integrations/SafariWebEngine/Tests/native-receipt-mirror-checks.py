#!/usr/bin/env python3
"""Actual Swift native receipt store in disposable private directories only."""
import base64
import concurrent.futures
import copy
import fcntl
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time
import uuid

ROOT = Path(__file__).resolve().parents[1]
SNAPSHOT = "xyzlcu-receipt-mirror-v1.json"
LOCK = "xyzlcu-receipt-mirror-v1.lock"
STAGE = "xyzlcu-receipt-mirror-v1.stage"


def record(operation="replaceText", code="VERIFIED_DOM_VALUE"):
    ident = str(uuid.uuid4())
    write = operation == "replaceText"
    return dict(schema=1, contextId=str(uuid.uuid4()), requestId=ident,
                operation=operation, startedAt=123, completedAt=124,
                receipt=dict(version=1, requestId=ident, code=code,
                    verified=code in ("VERIFIED_DOM_VALUE", "UNCHANGED"),
                    changed=code=="VERIFIED_DOM_VALUE" and write,
                    dispatched=code=="VERIFIED_DOM_VALUE" and write))


def main():
    with tempfile.TemporaryDirectory(prefix="xyzlcu-receipt-native-") as tmp:
        base = Path(tmp)
        exe = base / "fixture"
        subprocess.run(["swiftc", "-swift-version", "6", "-parse-as-library",
                        str(ROOT/"Native/LabReceiptMirror.swift"),
                        str(ROOT/"Tests/LabReceiptMirrorFixture.swift"), "-o", str(exe)],
                       check=True, timeout=90)
        root = base/"store"
        root.mkdir(mode=0o700)
        count = 0

        def check(name, condition):
            nonlocal count
            assert condition, name
            count += 1
            print("PASS", name, flush=True)

        def invoke(op, value, directory=root):
            proc = subprocess.run([str(exe), str(directory), op, value],
                                  capture_output=True, text=True, check=True, timeout=12)
            return json.loads(proc.stdout)

        def publish(row, directory=root):
            return invoke("publish", base64.b64encode(json.dumps(row).encode()).decode(), directory)["code"]

        def lookup(ident, directory=root):
            return invoke("lookup", ident, directory)

        a = record()
        check("missing read creates no files", lookup(a["requestId"])["code"]=="NOT_FOUND" and not list(root.iterdir()))
        check("valid committed terminal receipt stored", publish(a)=="MIRROR_STORED")
        check("separate native process retrieves exact historical record", lookup(a["requestId"])=={"code":"FOUND","record":a})
        snapshot = root/SNAPSHOT
        original = snapshot.read_bytes()
        check("private file permissions and bounded snapshot", snapshot.stat().st_mode & 0o077==0 and len(original)<65536)
        check("identical publication is idempotent", publish(a)=="MIRROR_ALREADY_STORED" and snapshot.read_bytes()==original)
        conflict = copy.deepcopy(a)
        conflict["contextId"] = str(uuid.uuid4())
        check("same UUID conflicting terminal receipt refuses without overwrite",
              publish(conflict)=="CONFLICT" and snapshot.read_bytes()==original)

        malformed=[]
        for key,val in [("target",{"url":"never store"}),("expected","PRIVATE_TEXT"),("completedAt",None),
                        ("schema",True),("startedAt",1.5),("requestId",a["requestId"]+"\n")]:
            b=record();b[key]=val;malformed.append(b)
        b=record();b["receipt"]["extra"]="PRIVATE_TEXT";malformed.append(b)
        b=record();b["receipt"]["verified"]=1;malformed.append(b)
        b=record();b["receipt"]["requestId"]=str(uuid.uuid4());malformed.append(b)
        b=record("verifyText");b["receipt"]["dispatched"]=True;malformed.append(b)
        b=record();b["receipt"]["code"]="UNKNOWN";malformed.append(b)
        b=record();b["receipt"]["changed"]=False;malformed.append(b)
        check("invalid schema, pending rows, raw content and inconsistent receipts refused",
              all(publish(b)=="INVALID" for b in malformed) and snapshot.read_bytes()==original)

        v=record("verifyText")
        check("read-only DOM receipt retains non-mutating flags", publish(v)=="MIRROR_STORED" and lookup(v["requestId"])["record"]==v)
        u=record(code="OUTCOME_UNCERTAIN")
        u["receipt"]["dispatched"]=True
        check("uncertain mutation remains uncertain in native mirror", publish(u)=="MIRROR_STORED" and lookup(u["requestId"])["record"]==u)

        more=[record() for _ in range(29)]
        with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
            codes=list(pool.map(publish,more))
        check("29 concurrent cross-process publications do not lose records",
              all(c=="MIRROR_STORED" for c in codes) and all(lookup(r["requestId"])["record"]==r for r in [a,v,u,*more]))
        newest=record()
        check("bounded retention removes oldest accepted terminal only",
              publish(newest)=="MIRROR_STORED" and lookup(a["requestId"])["code"]=="NOT_FOUND"
              and len(json.loads(snapshot.read_bytes())["rows"])==32)
        before_read=snapshot.read_bytes()
        check("retained record lookup does not touch snapshot", lookup(newest["requestId"])["record"]==newest and snapshot.read_bytes()==before_read)
        with open(root/LOCK,"r+b") as lock:
            fcntl.flock(lock,fcntl.LOCK_EX)
            start=time.monotonic()
            denied=publish(record())
            elapsed=time.monotonic()-start
            fcntl.flock(lock,fcntl.LOCK_UN)
        check("writer contention fails closed within bounded wait", denied=="CONTENTION" and elapsed<3)
        (root/STAGE).write_bytes(b"interrupted old staging")
        (root/STAGE).chmod(0o600)
        recovered=record()
        check("owned interrupted stage reused under lock; complete snapshot replaced",
              publish(recovered)=="MIRROR_STORED" and lookup(recovered["requestId"])["record"]==recovered and not (root/STAGE).exists())
        snapshot.write_bytes(b'{"schema":1,"rows":[{"target":"corrupt"}]}')
        corrupt=snapshot.read_bytes()
        check("corrupt retained evidence refuses read and write; no destructive repair",
              lookup(recovered["requestId"])["code"]=="UNAVAILABLE" and publish(record())=="UNAVAILABLE" and snapshot.read_bytes()==corrupt)
        snapshot.write_bytes(b"x"*65537)
        check("oversized snapshot refuses before parse", lookup(recovered["requestId"])["code"]=="UNAVAILABLE")
        separate=base/"symlink-store";separate.mkdir(mode=0o700)
        foreign=base/"foreign";foreign.write_text("unchanged")
        (separate/SNAPSHOT).symlink_to(foreign)
        check("symlink snapshot refused without touching external file",
              lookup(a["requestId"],separate)["code"]=="UNAVAILABLE" and publish(a,separate)=="UNAVAILABLE" and foreign.read_text()=="unchanged")
        (separate/SNAPSHOT).unlink()
        (separate/STAGE).symlink_to(foreign)
        check("symlink staging refused without touching external file",
              publish(a,separate)=="UNAVAILABLE" and foreign.read_text()=="unchanged")
        assert count==18,count
        print(f"NATIVE_RECEIPT_MIRROR_RESULT {count}/{count}")


if __name__=="__main__":
    main()
