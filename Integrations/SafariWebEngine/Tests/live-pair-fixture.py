#!/usr/bin/env python3
"""Owned two-tab Safari fixture: evidence only; never authorizes or edits a page."""
import argparse
import html
import http.server
import json
from pathlib import Path
import tempfile
import threading
import time
import urllib.error
import urllib.request
import uuid

INITIAL = {"target": "Initial fixture note", "decoy": "Decoy stays unchanged"}
EXPECTED = "第一行\n\n  English 👨‍👩‍👧‍👦\n日本語\n"
FIELDS = {"instance", "seq", "initial", "exact", "input", "change", "trusted", "visibility"}
PAGE = """<!doctype html><html lang=en><meta charset=utf-8>
<meta name=xyzlcu-owned-lab content=v1><title>__TITLE__</title>
<h1>__TITLE__</h1>__LINK__
<p>Owned test page only. Bind the target before opening the decoy.</p>
<label for=notes>XYZLCU QA notes</label><textarea id=notes>__INITIAL__</textarea>
<pre id=report></pre><script>
const field=document.getElementById("notes");
const initial=__INIT_JSON__, expected=__EXPECTED_JSON__;
const instance=crypto.randomUUID();
const counts={input:0,change:0,trusted:0};
let seq=0;
function report(){
 const r={instance,seq:++seq,initial:field.value===initial,exact:field.value===expected,
 input:counts.input,change:counts.change,trusted:counts.trusted,visibility:document.visibilityState};
 document.getElementById("report").textContent=JSON.stringify(r);
 fetch(location.pathname.replace(/index\\.html$/,"evidence"),{method:"POST",
 headers:{"Content-Type":"application/json"},body:JSON.stringify(r),cache:"no-store"}).catch(()=>{});
}
for(const kind of ["input","change"])field.addEventListener(kind,e=>{
 counts[kind]++;if(e.isTrusted)counts.trusted++;report();
});
document.addEventListener("visibilitychange",report);report();
</script></html>"""


def valid_record(r):
    try:
        return (type(r) is dict and set(r) == FIELDS
                and isinstance(r["instance"], str) and str(uuid.UUID(r["instance"])) == r["instance"]
                and type(r["seq"]) is int and 1 <= r["seq"] <= 128
                and all(type(r[k]) is bool for k in ("initial", "exact"))
                and all(type(r[k]) is int and 0 <= r[k] <= 128 for k in ("input", "change", "trusted"))
                and r["visibility"] in ("visible", "hidden"))
    except (ValueError, TypeError, KeyError):
        return False


def require(condition, message):
    if not condition:
        raise ValueError(message)


def records(directory, role):
    rows = [json.loads(line) for line in (directory / (role + ".jsonl")).read_text().splitlines()]
    require(rows and all(valid_record(r) for r in rows), role + ": missing or malformed evidence")
    require(len({r["instance"] for r in rows}) == 1, role + ": document reloaded or mixed")
    rows.sort(key=lambda r: r["seq"])
    require([r["seq"] for r in rows] == list(range(1, len(rows)+1)), role + ": duplicate or missing event sequence")
    return rows


def clean_initial(r):
    return r["initial"] and not r["exact"] and r["input"] == r["change"] == r["trusted"] == 0


def check(directory, after):
    t, d = records(directory, "target"), records(directory, "decoy")
    require(t[0]["instance"] != d[0]["instance"], "Target and decoy must be separate documents")
    require(t[0]["visibility"] == "visible", "Target was not initially selected")
    require(all(clean_initial(r) and r["visibility"] == "visible" for r in d), "Decoy changed or was not visible")
    first_hidden = next((i for i, r in enumerate(t) if r["visibility"] == "hidden"), None)
    require(first_hidden is not None, "No hidden target observation; do not write")
    require(all(clean_initial(r) for r in t[:first_hidden+1]), "Target changed before hidden observation")
    require(all(r["visibility"] == "hidden" for r in t[first_hidden:]), "Target became visible again")
    if not after:
        require(all(clean_initial(r) for r in t), "Target no longer initial; do not write")
    else:
        changes = t[first_hidden+1:]
        require(len(changes) == 2, "Expected exactly two hidden mutation-event reports")
        require(all(r["exact"] and not r["initial"] and r["trusted"] == 0 for r in changes),
                "Exact synthetic value or untrusted event evidence missing")
        require([(r["input"], r["change"]) for r in changes] == [(1, 0), (1, 1)],
                "Unexpected input/change counts")
    return {"code": "PAIR_PAGE_EVIDENCE_AFTER" if after else "PAIR_PAGE_EVIDENCE_BEFORE",
            "target": t[-1], "decoy": d[-1],
            "scope": "Page evidence only. Independently verify native receipts and foreground state."}


def create_server(directory):
    directory.mkdir(mode=0o700, exist_ok=False)
    routes = {role: f"/xyzlcu-lab/{uuid.uuid4().hex}/index.html" for role in INITIAL}
    titles = {role: f"XYZLCU QA {role} {uuid.uuid4().hex[:10]}" for role in INITIAL}
    pages = {}
    for role, route in routes.items():
        link = ('<p><a id=decoy-link target="_blank" rel="noopener" href="' +
                html.escape(routes["decoy"], quote=True) + '">Open decoy tab</a></p>') if role == "target" else ""
        pages[route] = (PAGE.replace("__TITLE__", html.escape(titles[role]))
                        .replace("__LINK__", link).replace("__INITIAL__", html.escape(INITIAL[role]))
                        .replace("__INIT_JSON__", json.dumps(INITIAL[role], ensure_ascii=False))
                        .replace("__EXPECTED_JSON__", json.dumps(EXPECTED, ensure_ascii=False)).encode())
    evidence_routes = {route.removesuffix("index.html") + "evidence": role for role, route in routes.items()}

    class Handler(http.server.BaseHTTPRequestHandler):
        def setup(self):
            super().setup()
            self.connection.settimeout(2)

        def do_GET(self):
            data = pages.get(self.path)
            if data is None:
                self.send_error(404)
                return
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Security-Policy", "default-src 'none'; script-src 'unsafe-inline'; connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

        def do_POST(self):
            role = evidence_routes.get(self.path)
            try:
                n = int(self.headers.get("Content-Length", "0"))
                require(role and self.headers.get("Origin") == f"http://127.0.0.1:{self.server.server_port}"
                        and self.headers.get("Content-Type") == "application/json" and 0 < n <= 2048,
                        "Invalid evidence endpoint, origin or size")
                r = json.loads(self.rfile.read(n))
                require(valid_record(r), "Invalid evidence")
            except (ValueError, TypeError, OSError):
                self.send_error(400)
                return
            with (directory / (role + ".jsonl")).open("a") as stream:
                stream.write(json.dumps(r, sort_keys=True) + "\n")
            self.send_response(204)
            self.end_headers()

        def log_message(self, *args):
            pass

    server = http.server.HTTPServer(("127.0.0.1", 0), Handler)
    server.timeout = 0.3
    manifest = {role: {"url": f"http://127.0.0.1:{server.server_port}{route}", "title": titles[role],
                       "initial": INITIAL[role]} for role, route in routes.items()}
    manifest["expected"] = EXPECTED
    (directory / "fixture.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n")
    return server, manifest


def selftest():
    # Synthetic HTTP records test the evidence gate, NOT live Safari.
    with tempfile.TemporaryDirectory(prefix="xyzlcu-pair-gate-") as tmp:
        directory = Path(tmp) / "evidence"
        server, m = create_server(directory)
        thread = threading.Thread(target=server.serve_forever)
        thread.start()
        try:
            ids = {role: str(uuid.uuid4()) for role in INITIAL}
            origin = f"http://127.0.0.1:{server.server_port}"
            def send(role, seq, visibility, exact=False, input_count=0, change_count=0, **overrides):
                body = dict(instance=ids[role], seq=seq, initial=not exact, exact=exact,
                            input=input_count, change=change_count, trusted=0, visibility=visibility)
                body.update(overrides)
                req = urllib.request.Request(m[role]["url"].removesuffix("index.html")+"evidence",
                    data=json.dumps(body).encode(), headers={"Content-Type":"application/json","Origin":origin})
                with urllib.request.urlopen(req, timeout=3) as r:
                    require(r.status == 204, "HTTP evidence failed")
            def rejected(after):
                try:
                    check(directory, after)
                except (ValueError, FileNotFoundError):
                    return
                raise AssertionError("Invalid evidence unexpectedly accepted")
            with urllib.request.urlopen(m["target"]["url"], timeout=3) as response:
                require(b"Open decoy tab" in response.read(), "Missing explicit decoy link")
            send("target",1,"visible")
            send("decoy",1,"visible")
            rejected(False)
            send("target",2,"hidden")
            require(check(directory,False)["code"] == "PAIR_PAGE_EVIDENCE_BEFORE","Before gate")
            rejected(True)
            send("target",3,"hidden",True,1,0)
            send("target",4,"hidden",True,1,1)
            require(check(directory,True)["code"] == "PAIR_PAGE_EVIDENCE_AFTER","After gate")
            rejected(False)
            try:
                send("decoy",2,"visible",unexpected="not permitted")
                raise AssertionError("Invalid body accepted")
            except urllib.error.HTTPError as error:
                require(error.code == 400, "Expected invalid record refusal")
            send("decoy",2,"visible",True,1,0)
            rejected(True)
            print("PAIR_FIXTURE_SELFTEST_PASSED (synthetic HTTP evidence only)")
        finally:
            server.shutdown()
            thread.join()
            server.server_close()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_mutually_exclusive_group(required=True)
    modes.add_argument("--serve", type=Path, metavar="NEW_DIRECTORY")
    modes.add_argument("--check-before", type=Path, metavar="EVIDENCE_DIRECTORY")
    modes.add_argument("--check-after", type=Path, metavar="EVIDENCE_DIRECTORY")
    modes.add_argument("--selftest", action="store_true")
    args = parser.parse_args()
    if args.selftest:
        selftest()
    elif args.serve:
        server, manifest = create_server(args.serve)
        with server:
            print(json.dumps(manifest, ensure_ascii=False, indent=2), flush=True)
            print("Open target, explicitly bind, then use Open decoy tab. Local server stops after 480 seconds.", flush=True)
            end = time.monotonic()+480
            try:
                while time.monotonic() < end and not (args.serve/"stop").exists():
                    server.handle_request()
            except KeyboardInterrupt:
                pass
        print("FIXTURE_SERVER_STOPPED", flush=True)
    else:
        print(json.dumps(check(args.check_after or args.check_before, args.check_after is not None), ensure_ascii=False, indent=2))


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError) as exc:
        raise SystemExit("PAIR_FIXTURE_REFUSED: " + str(exc)) from exc
