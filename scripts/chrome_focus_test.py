#!/usr/bin/env python3
"""Exercise focus against a disposable Chrome profile and a local HTML form."""
import argparse
import json
import os
from pathlib import Path
import signal
import subprocess
import tempfile
import time
import uuid


def check_browser(core, rows):
    root = Path(__file__).resolve().parents[1]
    marker = "XYZLCU-" + uuid.uuid4().hex
    with tempfile.TemporaryDirectory(prefix="xyzlcu-chrome-") as tmp:
        work = Path(tmp).resolve()
        env = {k: v for k, v in os.environ.items() if not k.startswith("XYZLCU_")}
        env.update(XYZLCU_DAEMON="0", XYZLCU_SOCKET=str(work / "isolated.sock"), XYZLCU_PREWARM="0")

        def call(*argv, check=True):
            proc = subprocess.run(argv, capture_output=True, text=True, env=env, timeout=20)
            if check and proc.returncode:
                raise ValueError((proc.stdout or proc.stderr).strip()[:1200])
            return json.loads(proc.stdout) if proc.stdout.strip() else {}

        def until(name, test):
            deadline = time.monotonic() + 10
            while time.monotonic() < deadline:
                result = test()
                if result:
                    return result
                time.sleep(0.15)
            raise ValueError("Timed out waiting for " + name)

        host = work / "fixture-host"
        subprocess.run(["swiftc", root / "scripts/fixtures/FixtureHost.swift", "-o", host], check=True)
        if not call(core, "check")["accessibility"]:
            raise ValueError("Accessibility is required for this integration test")
        (work / "fixture.html").write_text(f"""<!doctype html><title>{marker}</title>
            <label>Review field <input id="field" aria-label="Review field"></label>
            <button id="commit" onclick="this.textContent='Saved '+field.value">Save draft</button>
            <div style="height:2600px"></div><button>Last item</button>
            <script>onscroll=()=>document.title='{marker} '+(scrollY>0?'scrolled':'top')</script>""")
        original = call(host, "snapshot")
        launch = call(host, "chrome-test", work)
        pid = str(launch["pid"])
        def owned():
            p = subprocess.run(["ps", "-ww", "-p", pid, "-o", "command="], text=True, capture_output=True)
            command = p.stdout.strip().split(" --")
            profiles = [Path(arg[len("user-data-dir="):]).resolve() for arg in command[1:] if arg.startswith("user-data-dir=")]
            return (p.returncode == 0 and command[0] == "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
                    and profiles == [work / "profile"])

        focused = False
        try:
            until("Chrome with the disposable profile", owned)
            # Filter out every other process and window before sending an action.
            def target():
                return next((w for w in call(core, "windows") if str(w["pid"]) == pid and marker in w["title"]), None)
            window = until("window with the local test page title", target)
            if call(host, "snapshot")["frontmostPID"] == int(pid):
                call(host, "chrome-test-background", pid, str(original["frontmostPID"]))
                until("Chrome to enter the background after startup", lambda: call(host, "snapshot")["frontmostPID"] != int(pid))
            before = call(host, "snapshot")
            status = call(core, "focus", "start", "--pid", pid, "--window-id", str(window["id"]), "--no-border")
            focused = True
            assert status["windowId"] == window["id"] and str(status["pid"]) == pid
            if before["frontmostPID"] == int(pid):
                raise ValueError("Test window is frontmost; background control cannot be verified")
            until("Save draft in the background AX tree", lambda: call(core, "find", "--role", "AXButton", "--title", "Save draft", check=False).get("role"))
            rows.append("located the HTML form in the selected background Chrome window")
            call(core, "set-text", "--via", "ax", "--role", "AXTextField", "--title", "Review field", marker)
            call(core, "press", "--role", "AXButton", "--title", "Save draft")
            until("the saved field value in the DOM", lambda: call(core, "find", "--role", "AXButton", "--title", "Saved " + marker, check=False).get("role"))
            rows.append("HTML button handler read back the text written through AX")
            call(core, "scroll-to", "--role", "AXButton", "--title", "Last item")
            until("the page's scroll event", lambda: "scrolled" in (target() or {}).get("title", ""))
            rows.append("page scroll event confirmed that the offscreen HTML control was revealed")
            after = call(host, "snapshot")
            assert all(after[k] == before[k] for k in ("pointerX", "pointerY", "frontmostPID")), "Foreground or pointer changed"
            rows.append("pointer and frontmost app unchanged across the form actions")
        except Exception as error:
            if focused and owned():
                tree = call(core, "find", "--role", "AXWebArea", check=False)
                button = call(core, "find", "--role", "AXButton", "--title", "Save draft", check=False)
                raise ValueError(f"{error}; webAccessibility={status.get('webAccessibility')}, "
                                 f"webArea={tree.get('role') or tree.get('error')}, "
                                 f"button={button.get('role') or button.get('error')}") from error
            raise
        finally:
            if focused:
                call(core, "focus", "stop", check=False)
            if owned():
                os.kill(int(pid), signal.SIGTERM)
                until("the disposable browser to exit", lambda: not owned())


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("core", type=Path)
    parser.add_argument("--report", type=Path, required=True)
    args = parser.parse_args()
    rows = []
    report = {"version": subprocess.check_output([args.core, "version"], text=True).strip(), "passed": rows}
    try:
        check_browser(args.core.resolve(), rows)
    except Exception as exc:
        report["error"] = str(exc)
    args.report.write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report, ensure_ascii=False))
    raise SystemExit(int("error" in report))
