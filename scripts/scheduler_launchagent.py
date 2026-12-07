#!/usr/bin/env python3
"""Explicit, current-GUI-session launchd lifecycle for the local XYZLCU service.

No login registration, no KeepAlive, no forced restart or bootout of an active
scheduler. A user must explicitly register and start the job.
"""
import argparse
from contextlib import contextmanager
import fcntl
import json
import os
from pathlib import Path
import plistlib
import re
import socket
import time
import stat
import subprocess
import sys

from install_pair import scheduler_install_guard

LABEL = "com.xyztech.xyzlcu.scheduler"
LAUNCHCTL = "/bin/launchctl"


def configuration(core, label=LABEL):
    return {
        "Label": label,
        "ProgramArguments": [str(core), "schedule-service"],
        "RunAtLoad": False,
        "KeepAlive": False,
        "AbandonProcessGroup": True,
        "LimitLoadToSessionType": "Aqua",
    }


def launchctl(*args):
    return subprocess.run([LAUNCHCTL, *args], capture_output=True, text=True, timeout=15)


def checked(*args):
    result = launchctl(*args)
    if result.returncode:
        raise ValueError("launchctl " + args[0] + " failed: " + result.stderr.strip())
    return result.stdout.strip()


def owned_file(path, limit=65536):
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC)
    try:
        info = os.fstat(fd)
        if (not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid()
                or info.st_nlink != 1 or info.st_mode & 0o077 or info.st_size > limit):
            raise ValueError("not an owned private configuration")
        with os.fdopen(os.dup(fd), "rb") as stream:
            data = stream.read(limit + 1)
        if len(data) > limit:
            raise ValueError("configuration exceeds limit")
        return data
    finally:
        os.close(fd)


@contextmanager
def management_lock(root):
    root.mkdir(mode=0o700, exist_ok=True)
    info = root.lstat()
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid() or info.st_mode & 0o077:
        raise ValueError("invalid scheduler state directory")
    fd = os.open(root / "scheduler-launchagent.lock",
                 os.O_CREAT | os.O_RDWR | os.O_NOFOLLOW | os.O_CLOEXEC, 0o600)
    try:
        info = os.fstat(fd)
        if (not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid()
                or info.st_nlink != 1 or info.st_mode & 0o077):
            raise ValueError("invalid lifecycle lock")
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        yield
    finally:
        os.close(fd)


def register(root, core, domain, label=LABEL):
    path = root / (label + ".plist")
    target = domain + "/" + label
    desired = configuration(core, label)
    with scheduler_install_guard(root):
        if not launchctl("print", target).returncode:
            raise ValueError("job already loaded; refusing to replace it")
        # A prior failed bootstrap may leave an owned manifest. It is reusable
        # only if its configuration matches exactly.
        if os.path.lexists(path):
            if plistlib.loads(owned_file(path)) != desired:
                raise ValueError("existing manifest differs; no replacement performed")
        else:
            data = plistlib.dumps(desired)
            fd = os.open(path, os.O_CREAT | os.O_EXCL | os.O_WRONLY | os.O_NOFOLLOW, 0o600)
            with os.fdopen(fd, "wb") as stream:
                stream.write(data)
        checked("bootstrap", domain, str(path))
    return str(path)


def verify_installed_core(core):
    if not core.is_file():
        raise ValueError("paired XYZLCU installation not found")
    signature = subprocess.run(["/usr/bin/codesign", "--verify", "--strict", str(core)],
                               capture_output=True, text=True, timeout=10)
    if signature.returncode:
        raise ValueError("installed core signature verification failed")
    result = subprocess.run([str(core), "--version"], capture_output=True, text=True, timeout=5)
    match = re.fullmatch(r"xyzlcu (\d+)\.(\d+)\.(\d+)\s*", result.stdout)
    if result.returncode or not match or tuple(map(int, match.groups())) < (0, 14, 2):
        raise ValueError("lifecycle management requires installed stable XYZLCU 0.14.2 or newer")


def probe_ready(root, pid, timeout=8):
    """Probe read-only status; never submit or restart a job on failure."""
    path = root / "scheduler.sock"
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        try:
            endpoint = path.lstat()
            if (not stat.S_ISSOCK(endpoint.st_mode) or endpoint.st_uid != os.getuid()
                    or endpoint.st_mode & 0o077):
                raise ValueError("not an owned private scheduler socket")
            with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as connection:
                connection.settimeout(min(1, max(0.001, deadline-time.monotonic())))
                connection.connect(str(path))
                connection.sendall(b'{"op":"status"}')
                connection.shutdown(socket.SHUT_WR)
                data = bytearray()
                while True:
                    remaining = deadline-time.monotonic()
                    if remaining <= 0:
                        raise TimeoutError("status probe deadline")
                    connection.settimeout(min(1, remaining))
                    chunk = connection.recv(8192)
                    if not chunk:
                        break
                    data.extend(chunk)
                    if len(data) > 65536:
                        raise ValueError("status response exceeds limit")
            status = json.loads(data)
        except (FileNotFoundError, ConnectionRefusedError, TimeoutError):
            time.sleep(min(.05, max(0, deadline-time.monotonic())))
            continue
        if (not isinstance(status, dict) or status.get("ok") is not True
                or status.get("servicePID") != pid
                or not isinstance(status.get("accessibilityAtStart"), bool)
                or not isinstance(status.get("accessibilityNow"), bool)
                or not isinstance(status.get("serviceID"), str)):
            raise ValueError("socket status does not identify the launched service")
        return status
    raise ValueError("launchctl started the job but service readiness was not verified; no automatic restart")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["register", "start", "status", "unregister"])
    args = parser.parse_args()
    root = Path.home() / ".xyzlcu"
    # Use stable paired-install path, never a development build or arbitrary executable.
    core = Path.home() / ".local/bin/.xyzlcu-install/active/xyzlcu-core"
    domain = "gui/" + str(os.getuid())
    target = domain + "/" + LABEL
    path = root / (LABEL + ".plist")
    try:
        with management_lock(root):
            if args.action == "register":
                verify_installed_core(core)
                print(json.dumps({"ok": True, "manifest": register(root, core, domain),
                                  "started": False, "autoRestart": False}))
                return 0
            # Do not act on an arbitrary job with the same label.
            if plistlib.loads(owned_file(path)) != configuration(core):
                raise ValueError("managed manifest does not match expected configuration")
            if args.action == "status":
                # launchctl's human-readable print format is not an API; expose
                # it without making fragile liveness claims from parsed text.
                result = launchctl("print", target)
                print(json.dumps({"ok": result.returncode == 0,
                                  "launchctl": result.stdout if not result.returncode else result.stderr,
                                  "taskOutcomeVerified": False}))
                return 0 if not result.returncode else 1
            if args.action == "start":
                with scheduler_install_guard(root):
                    verify_installed_core(core)
                    checked("print", target)
                # A concurrent start is still guarded by the core singleton.
                # Do not use -k; never terminate an existing instance.
                pid = int(checked("kickstart", "-p", target))
                status = probe_ready(root, pid)
                permitted = status["accessibilityAtStart"] and status["accessibilityNow"]
                print(json.dumps({"ok": permitted, "launchctlPID": pid,
                                  "readyVerified": True, "accessibilityAtStart": permitted,
                                  "accepting": status.get("accepting") is True,
                                  "retrySafe": False,
                                  "check": "scheduler_client.py status; grant Accessibility normally if required"}))
                return 0 if permitted else 4
            # Require normal service stop and actual worker lease release.
            # Bootout is never used as a cancellation mechanism.
            with scheduler_install_guard(root):
                checked("bootout", target)
                path.unlink()
            print(json.dumps({"ok": True, "unregistered": True}))
            return 0
    except (OSError, ValueError, subprocess.TimeoutExpired, plistlib.InvalidFileException) as error:
        print(json.dumps({"ok": False, "error": str(error), "retrySafe": False}), file=sys.stderr)
        return 6


if __name__ == "__main__":
    sys.exit(main())
