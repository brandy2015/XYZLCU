#!/usr/bin/env python3
"""Read-only checks of an already registered, signed, disabled lab extension.

Never enable the extension, access user sites, or dispatch a valid request when
the extension is enabled. Synthetic disabled-state request only.
"""
import argparse
import base64
import json
import plistlib
import subprocess
import uuid
from pathlib import Path

HOST = "com.xyztech.xyzlcu.weblab"
EXTENSION = HOST + ".Extension"


def run(executable, *args):
    proc = subprocess.run([str(executable), *args], capture_output=True,
                          text=True, timeout=18)
    lines = [line for line in proc.stdout.splitlines() if line.startswith("{")]
    if len(lines) != 1:
        raise RuntimeError(f"Missing JSON receipt; process exit {proc.returncode}")
    return proc.returncode, json.loads(lines[0])


def verify_bundle(app):
    extension = app / "Contents/PlugIns/XYZLCUWebLab Extension.appex"
    for path, identifier in ((app, HOST), (extension, EXTENSION)):
        info = plistlib.loads((path / "Contents/Info.plist").read_bytes())
        if info.get("CFBundleIdentifier") != identifier:
            raise RuntimeError("Unexpected bundle identity")
        ent = plistlib.loads(subprocess.check_output(
            ["codesign", "-d", "--entitlements", ":-", str(path)],
            stderr=subprocess.PIPE))
        if ent.get("com.apple.security.app-sandbox") is not True:
            raise RuntimeError("Sandbox not enabled")
        if any(ent.get(name) for name in (
            "com.apple.security.application-groups",
            "com.apple.security.cs.disable-library-validation",
            "com.apple.security.files.user-selected.read-write",
            "com.apple.security.network.server")):
            raise RuntimeError("Unexpected lab entitlements")
        signature = subprocess.run(["codesign", "-dv", "--verbose=4", str(path)],
                                   capture_output=True, text=True, check=True).stderr
        if "(runtime)" not in signature or "Authority=Apple Development:" not in signature:
            raise RuntimeError("Expected a hardened Apple Development build")
    subprocess.run(["codesign", "--verify", "--deep", "--strict", str(app)], check=True)
    manifest = json.loads((extension / "Contents/Resources/manifest.json").read_text())
    if (manifest.get("permissions") != ["nativeMessaging", "storage"] or
            manifest.get("host_permissions") != ["http://127.0.0.1/*"]):
        raise RuntimeError("Unexpected lab permissions")
    print("PASS signed bundle and loopback-only scope")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", type=Path)
    args = parser.parse_args()
    app = args.app.resolve(strict=True)
    verify_bundle(app)
    executable = app / "Contents/MacOS/XYZLCUWebLab"
    for _ in range(3):
        code, receipt = run(executable, "--xyzlcu-lab-status")
        expected = {"code": "EXTENSION_STATE", "stateReadback": True,
                    "enabled": False, "verified": False}
        if code != 0 or any(receipt.get(key) is not value if isinstance(value, bool)
                            else receipt.get(key) != value for key, value in expected.items()):
            raise RuntimeError("Disabled state not proven; no test dispatch")
    print("PASS three official disabled-state readbacks")

    code, receipt = run(executable, "--xyzlcu-lab-status", "unexpected")
    assert code != 0 and receipt["code"] == "INVALID_STATUS_ARGUMENTS"
    print("PASS invalid status arguments rejected")
    code, receipt = run(executable, "--xyzlcu-lab-open-settings", "unexpected")
    assert code != 0 and receipt["code"] == "INVALID_SETTINGS_ARGUMENTS"
    print("PASS invalid settings arguments rejected without opening UI")
    code, receipt = run(executable, "--xyzlcu-lab-command", "not-base64")
    assert code != 0 and receipt["code"] == "INVALID_LAB_REQUEST"
    print("PASS malformed command rejected")
    # Valid syntax, but deliberately synthetic and unbound. The native
    # command's own official disabled-state guard must reject before dispatch.
    request = {
        "version": 1,
        "requestId": str(uuid.uuid4()),
        "operation": "replaceText",
        "target": {"tabId": 0, "windowId": 0,
                   "url": "http://127.0.0.1:18790/xyzlcu-lab/" + "a"*32 + "/index.html",
                   "documentToken": str(uuid.uuid4())},
        "fieldId": "notes", "expected": "Initial", "value": "Synthetic",
    }
    # Native code rechecks extension state and the background/content side also
    # requires a real authorized binding. No local server or binding is created.
    code, receipt = run(executable, "--xyzlcu-lab-command",
                        base64.b64encode(json.dumps(request).encode()).decode())
    assert code != 0 and receipt["code"] == "EXTENSION_DISABLED_OR_UNAVAILABLE"
    assert receipt["verified"] is False
    print("PASS disabled extension refuses command before delivery")
    print("SIGNED_DISABLED_STATE_CHECKS_PASSED")


if __name__ == "__main__":
    main()
