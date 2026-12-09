#!/usr/bin/env python3
"""Actual IndexedDB transactions and reload in a disposable owned WebKit store."""
import http.server
from pathlib import Path
import subprocess
import tempfile
import threading
import uuid

ROOT = Path(__file__).resolve().parents[1]
ROUTE = "/xyzlcu-lab/" + uuid.uuid4().hex + "/index.html"
BODY = b"<!doctype html><meta charset=utf-8><meta name=xyzlcu-owned-lab content=v1><title>Receipt journal fixture</title>"


class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != ROUTE:
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(BODY)))
        self.end_headers()
        self.wfile.write(BODY)

    def log_message(self, *args):
        pass


def main():
    with tempfile.TemporaryDirectory(prefix="xyzlcu-receipt-fixture-") as temp:
        binary = Path(temp) / "journal-fixture"
        subprocess.run(["swiftc", "-parse-as-library", str(ROOT / "Tests/ReceiptJournalFixture.swift"),
                        "-framework", "AppKit", "-framework", "WebKit", "-o", str(binary)],
                       check=True, timeout=90)
        with http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler) as server:
            worker = threading.Thread(target=server.serve_forever, daemon=True)
            worker.start()
            try:
                url = f"http://127.0.0.1:{server.server_port}{ROUTE}"
                run = subprocess.run([str(binary), url, str(ROOT / "Extension/protocol.js"),
                                      str(ROOT / "Extension/receipt-journal.js")],
                                     capture_output=True, text=True, timeout=55)
                print(run.stdout, end="")
                if run.returncode:
                    print(run.stderr, end="")
                    raise SystemExit(run.returncode)
                assert "RECEIPT_JOURNAL_WEBKIT_RESULT 15/15" in run.stdout
            finally:
                server.shutdown()
                worker.join(timeout=5)


if __name__ == "__main__":
    main()
