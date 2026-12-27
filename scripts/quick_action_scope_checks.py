"""CLI refusals between the owned fixture's focused and standalone presses."""
import json
import os
from pathlib import Path
import plistlib
import re
import subprocess


def check_scope(core, env, fixture, preview, row, check_count):
    app = Path(fixture["bundlePath"])
    work = app.parent
    home = work / "home"
    socket = work / "isolated.sock"
    if (app.name != "XYZLCUIdentityFixture.app" or not work.name.startswith("xyzlcu-identity-")
            or env.get("CFFIXED_USER_HOME") != str(home) or env.get("XYZLCU_SOCKET") != str(socket)
            or env.get("XYZLCU_DAEMON") != "0" or env.get("XYZLCU_SESSION")
            or socket.is_symlink() or (home / ".xyzlcu").is_symlink()):
        raise ValueError("Expected the quick action fixture's isolated home and socket")
    for directory in (work, home):
        info = directory.stat()
        if (directory.resolve(strict=True) != directory or not directory.is_dir()
                or info.st_uid != os.getuid() or info.st_mode & 0o077):
            raise ValueError("Expected private, owned fixture directories")
    plist = app / "Contents/Info.plist"
    if plist.resolve(strict=True) != plist:
        raise ValueError("Unexpected fixture bundle path")
    metadata = plistlib.loads(plist.read_bytes())
    nonce = fixture["runID"]
    if (not re.fullmatch("[0-9a-f]{32}", nonce) or metadata.get("XYZLCUTestRunID") != nonce
            or metadata.get("XYZLCUTestOwnerPID") != os.getpid()
            or metadata.get("XYZLCUTestDirectory") != str(work)):
        raise ValueError("Expected this runner's fixture")

    first, decoy = fixture["windowIDs"]
    pid = fixture["pid"]
    if (type(pid) is not int or not 0 < pid < 2**31 or first == decoy
            or type(decoy) is not int or not 0 < decoy < 2**32
            or preview.get("pid") != pid or preview.get("windowId") != decoy
            or preview.get("source") != "ax" or preview.get("id") != "xyzlcu-fixture-counter-1"
            or preview.get("text") != "Fixture counter" or preview.get("canPress") is not True
            or not re.fullmatch("[0-9a-f]{64}", preview.get("match", ""))):
        raise ValueError("Expected a reviewed AX counter on the owned second window")

    # No inherited session overrides, persistent mode changes or actual review token.
    child = dict(HOME=str(home), CFFIXED_USER_HOME=str(home), TMPDIR=str(work),
                 XYZLCU_SOCKET=str(socket), XYZLCU_DAEMON="0", XYZLCU_AUTOSTART="0",
                 XYZLCU_MODE="guide", XYZLCU_PREWARM="0", XYZLCU_STREAM="0", XYZLCU_PROBE="0")
    fake = "0" * 64 if preview["match"] != "0" * 64 else "1" * 64
    args = ["--background", "--pid", str(pid), "--window-id", str(decoy), "--ax-only",
            "--text", "missing-" + nonce, "--exact", "--expect-match", fake]

    def reject(verb, flags, status, code):
        proc = subprocess.run([core, verb, *flags, *args], env=child, stdin=subprocess.DEVNULL,
                              capture_output=True, text=True, timeout=10)
        check_count(2)
        receipt = json.loads(proc.stdout)
        if (proc.returncode != status or receipt.get("code") != code or receipt.get("ok") is not False
                or receipt.get("globalEventsCreated") != 0 or receipt.get("globalEventsPosted") != 0
                or {"route", "clicked", "pointed", "match", "buttonLabels"}.intersection(receipt)
                or (verb == "locate" and "--expect-match" not in receipt.get("error", ""))):
            raise AssertionError((verb, flags, proc.returncode, receipt.get("code")))

    check_count(2)
    for verb in ("locate-click", "locate_click"):
        reject(verb, [], 6, "GUIDE_REFUSES_MUTATION")
    row("process-local Guide refuses both CLI locate-click spellings before lookup")
    # rejectUnknownOptions runs before the list/selector conflict check.
    for flag in ("--buttons", "--point"):
        reject("locate", [flag], 1, 1)
    row("read-only CLI list and point refuse the click-only review option")
