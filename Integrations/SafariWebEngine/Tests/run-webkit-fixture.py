#!/usr/bin/env python3
"""Build and run the owned WebKit fixture on a private loopback listener."""
import argparse
import http.server
import json
import subprocess
import tempfile
import threading
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
NONCE = uuid.uuid4().hex
ROUTE = f"/xyzlcu-lab/{NONCE}/index.html"
HTML = """<!doctype html><html lang=en><meta charset=utf-8><meta name=xyzlcu-owned-lab content=v1>
<title>XYZLCU WebKit lab</title><body>
<textarea id=notes>Initial fixture note</textarea>
<textarea id=readonly readonly>Preserve</textarea>
<input id=password type=password value=secret><input id=file type=file>
<input id=single value=Before><textarea id="exact-lines">Before</textarea><textarea id=sync-replaced>Before</textarea>
<input id=duplicate value=A><input id=duplicate value=B><input id=reset value=Before>
<textarea id="delayed-reset">Before</textarea><textarea id="replaced">Before</textarea>
<pre id="fixture-report" aria-live="polite"></pre>
<script>
window.eventCounts={input:0,change:0,trusted:0};
window.extraEvents={single:0,lines:0,detachedChange:0};
document.getElementById("single").addEventListener("input",()=>extraEvents.single++);
document.getElementById("exact-lines").addEventListener("input",()=>extraEvents.lines++);
document.getElementById("sync-replaced").addEventListener("change",()=>extraEvents.detachedChange++);
document.getElementById("sync-replaced").addEventListener("input",e=>{
 const old=e.target;const replacement=old.cloneNode(true);replacement.value=old.value;old.replaceWith(replacement);
});
for(const name of ["input","change"]){document.getElementById("notes").addEventListener(name,e=>{
eventCounts[name]++; if(e.isTrusted) eventCounts.trusted++;});}
document.getElementById("reset").addEventListener("input",e=>{e.target.value="Before";});
document.getElementById("delayed-reset").addEventListener("input",e=>{
  const field=e.target; setTimeout(()=>{field.value="Before";},65);
});
document.getElementById("replaced").addEventListener("input",e=>{
  const field=e.target, replacement=field.cloneNode(true); replacement.value=field.value;
  field.replaceWith(replacement);
});
const updateReport=()=>{
  document.getElementById("fixture-report").textContent=JSON.stringify({
    notes:document.getElementById("notes").value,
    eventCounts:{...window.eventCounts},
    visibility:document.visibilityState
  });
};
document.getElementById("notes").addEventListener("input",updateReport);
document.getElementById("notes").addEventListener("change",updateReport);
document.addEventListener("visibilitychange",updateReport);
updateReport();
</script></body></html>""".encode()

class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != ROUTE:
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(HTML)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(HTML)
    def log_message(self, *args):
        pass

def main():
    with tempfile.TemporaryDirectory(prefix="xyzlcu-weblab-") as tmp:
        binary = Path(tmp) / "web-fixture"
        subprocess.run(["swiftc", "-parse-as-library", str(ROOT/"Tests/WebEngineFixture.swift"),
                        "-framework", "AppKit", "-framework", "WebKit", "-o", str(binary)],
                       check=True, timeout=90)
        with http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler) as server:
            thread = threading.Thread(target=server.serve_forever, daemon=True)
            thread.start()
            try:
                url = f"http://127.0.0.1:{server.server_port}{ROUTE}"
                result = subprocess.run([str(binary), url, str(ROOT/"Extension/protocol.js")],
                                        capture_output=True, text=True, timeout=35)
                print(result.stdout, end="")
                if result.returncode:
                    print(result.stderr, end="")
                    raise SystemExit(result.returncode)
                report = json.loads(result.stdout.splitlines()[0])
                assert len(report["checks"]) == 34 and all(x["ok"] for x in report["checks"])
                assert report["actualNotes"] == "Line one\n第二行 🌐\nLine three"
                print("INDEPENDENT_WEBKIT_REPORT_VERIFIED")
            finally:
                server.shutdown()
                thread.join(timeout=5)

def serve_only():
    # Explicit foreground-owned local fixture. Never expose a LAN listener.
    with http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler) as server:
        print(f"http://127.0.0.1:{server.server_port}{ROUTE}", flush=True)
        print("Owned local fixture only. Ctrl-C stops this server.", flush=True)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--serve-only", action="store_true", help="Serve a new disposable lab page for manual Safari acceptance")
    args = parser.parse_args()
    if args.serve_only:
        serve_only()
    else:
        main()
