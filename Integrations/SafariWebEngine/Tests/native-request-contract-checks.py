#!/usr/bin/env python3
"""Cross-runtime synthetic request validation; never dispatch a browser command."""
import base64
import copy
import json
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RID = "11111111-1111-4111-8111-111111111111"
TOKEN = "22222222-2222-4222-8222-222222222222"
URL = "http://127.0.0.1:18790/xyzlcu-lab/" + "a" * 32 + "/index.html"
BASE = dict(version=1, requestId=RID, operation="replaceText",
            target=dict(tabId=1, windowId=2, url=URL, documentToken=TOKEN),
            fieldId="notes", expected="Before", value="第一行\n\nEnglish 👨‍👩‍👧‍👦\n")
CASES = []


def case(name, valid, changes=None, target=None, remove=None, raw=None):
    obj = copy.deepcopy(BASE)
    if changes:
        obj.update(changes)
    if target:
        obj["target"].update(target)
    for key in remove or []:
        obj.pop(key)
    text = raw if raw is not None else json.dumps(obj, ensure_ascii=True, separators=(",", ":"))
    CASES.append((name, valid, text))


case("valid multiline Unicode", True)
case("valid read-only verification", True, {"operation": "verifyText"}, remove=["value"])
case("valid empty replacement", True, {"value": ""})
case("valid exact 4000 UTF-16 units", True, raw=json.dumps(dict(BASE,value="😀" * 2000),ensure_ascii=False,separators=(",",":")))
case("oversized escaped envelope even with 4000 units", False, {"value": "😀" * 2000})
case("valid canonical decomposed Unicode", True, {"value": "e\u0301"})
case("valid highest safe identifier", True, target={"tabId": 9007199254740991})
case("valid upper-case UUID", True, {"requestId": "ABCDEFAB-ABCD-ABCD-ABCD-ABCDEFABCDEF"})
case("version boolean", False, {"version": True})
case("version string", False, {"version": "1"})
case("version mismatch", False, {"version": 2})
case("unknown operation", False, {"operation": "click"})
case("unexpected request key", False, {"selector": "#notes"})
case("verify carries mutation value", False, {"operation": "verifyText"})
case("replace missing value", False, remove=["value"])
case("replace null value", False, {"value": None})
case("oversized UTF-16", False, raw=json.dumps(dict(BASE,value="😀" * 2001),ensure_ascii=False,separators=(",",":")))
case("embedded NUL", False, {"value": "a\0b"})
case("unpaired high surrogate", False, {"value": "\ud800"})
case("unpaired low surrogate", False, {"expected": "\udc00"})
case("bad field ID", False, {"fieldId": "#notes"})
case("field ID trailing newline", False, {"fieldId": "notes\n"})
case("oversized field ID", False, {"fieldId": "a" * 65})
case("malformed UUID", False, {"requestId": "not-a-uuid"})
case("UUID trailing newline", False, {"requestId": RID + "\n"})
case("bad document token", False, target={"documentToken": ""})
case("wrong target keys", False, target={"frameId": 0})
case("boolean tab ID", False, target={"tabId": True})
case("fractional window ID", False, target={"windowId": 0.5})
case("negative tab ID", False, target={"tabId": -1})
case("unsafe tab ID", False, target={"tabId": 9007199254740992})
case("wrong host", False, target={"url": URL.replace("127.0.0.1", "example.com")})
case("host alias", False, target={"url": URL.replace("127.0.0.1", "localhost")})
case("wrong scheme", False, target={"url": URL.replace("http:", "https:")})
case("wrong port", False, target={"url": URL.replace("18790", "999")})
case("leading-zero port", False, target={"url": URL.replace("18790", "018790")})
case("query", False, target={"url": URL + "?x=1"})
case("fragment", False, target={"url": URL + "#x"})
case("credential component", False, target={"url": URL.replace("127.0.0.1", "u@127.0.0.1")})
case("nonfixture path", False, target={"url": URL.replace("/xyzlcu-lab/", "/other/")})
case("malformed JSON", False, raw="{broken")
case("array request", False, raw="[]")
# These bounds apply to the native transport and the background's requestJSON envelope.
case("native envelope oversized", False, raw=json.dumps(BASE) + " " * 24001)

NODE = """
const fs=require('fs'), vm=require('vm');
const c=vm.createContext({URL});
vm.runInContext(fs.readFileSync(process.argv[1],'utf8'),c);
const texts=JSON.parse(fs.readFileSync(0,'utf8'));
process.stdout.write(JSON.stringify(texts.map(s=>{
 if(Buffer.byteLength(s,'utf8')>24000) return false;
 try{return c.XYZLCULab.validRequest(JSON.parse(s));}catch(_){return false;}
})));
"""


def main():
    with tempfile.TemporaryDirectory(prefix="xyzlcu-native-contract-") as folder:
        exe = Path(folder) / "fixture"
        subprocess.run(["swiftc", "-swift-version", "6", "-parse-as-library",
                        str(ROOT/"Native/LabNativeRequest.swift"),
                        str(ROOT/"Tests/LabNativeRequestFixture.swift"), "-o", str(exe)], check=True, timeout=90)
        encoded = "\n".join(base64.b64encode(raw.encode()).decode() for _,_,raw in CASES) + "\n"
        native = [json.loads(line) for line in subprocess.run([str(exe)], input=encoded,
                  capture_output=True, text=True, check=True, timeout=30).stdout.splitlines()]
        browser = json.loads(subprocess.run(["node", "-e", NODE, str(ROOT/"Extension/protocol.js")],
                  input=json.dumps([raw for _,_,raw in CASES]), capture_output=True,
                  text=True, check=True, timeout=30).stdout)
        assert len(native)==len(browser)==len(CASES)
        count=0
        for (name, valid, raw), n, b in zip(CASES,native,browser):
            assert n["accepted"] == b == valid, (name,n["accepted"],b,valid)
            if valid:
                obj=json.loads(raw)
                assert json.loads(n["normalized"])==obj, name
                assert n["messageName"] == ("xyzlcu.lab.replace.v1" if obj["operation"]=="replaceText" else "xyzlcu.lab.verify.v1")
                receipts=n["receipts"]
                assert len(receipts)==6
                assert [x["dispatchAttempted"] for x in receipts]==[False,False,False,True,True,True]
                assert [x["callbackReceived"] for x in receipts]==[False,False,False,True,True,False]
                assert [x["code"] for x in receipts]==["REQUEST_VALIDATED","EXTENSION_DISABLED_OR_UNAVAILABLE","DISCOVERY_TIMEOUT","DELIVERY_CALLBACK_ONLY","DELIVERY_OUTCOME_UNCERTAIN","DELIVERY_OUTCOME_UNCERTAIN"]
                for r in receipts:
                    assert set(r)=={"code","version","requestId","operation","stage","dispatchAttempted","callbackReceived","verified","bindingVerified","automaticRetry"}
                    assert r["requestId"]==obj["requestId"] and r["operation"]==obj["operation"]
                    assert not r["verified"] and not r["bindingVerified"] and not r["automaticRetry"]
            count+=1
            print("PASS",name)
        print(f"NATIVE_BROWSER_CONTRACT_RESULT {count}/{len(CASES)}")


if __name__=="__main__":
    main()
