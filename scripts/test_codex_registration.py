#!/usr/bin/env python3
"""Run only the config writer against fresh, private macOS fixture homes."""
from concurrent.futures import ThreadPoolExecutor
import argparse
import fcntl
import json
import os
from pathlib import Path
import platform
import stat
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parent.parent
WRITER = ROOT / "Integrations/AgentControlCenter/CodexRegistration.swift"
FIXTURE = ROOT / "scripts/fixtures/CodexRegistrationChecks.swift"
COMMAND = '/Users/Fixture/应用 "Test"\\bin/xyzlcu'
BLOCK = ('[mcp_servers.xyzlcu]\ncommand = "/Users/Fixture/应用 \\"Test\\"\\\\bin/xyzlcu"\n'
         'args = ["mcp"]\n').encode()
INITIAL = b"value = 1\n"
OTHER = b"value = 2\n"
BUSY = "readiness.error.changed_config"
MANUAL = "readiness.error.manual_config"
WRITE = "readiness.error.write_config"


def require(condition, description):
    if not condition:
        raise AssertionError(description)


def check(root, core):
    binary = root / "check"
    subprocess.run(["xcrun", "swiftc", "-swift-version", "6", "-warnings-as-errors", "-parse-as-library",
                    "-target", platform.machine() + "-apple-macos13", "-DXYZLCU_REGISTRATION_TEST",
                    WRITER, FIXTURE, "-o", binary], timeout=90, check=True)
    homes = 0

    def fresh(data=None, mode=0o600):
        nonlocal homes
        homes += 1
        home = root / f"case-{homes}"
        home.mkdir(mode=0o700)
        config = home / ".codex/config.toml"
        if data is not None:
            config.parent.mkdir(mode=0o700)
            config.write_bytes(data)
            config.chmod(mode)
        return config

    def run(config, scenario="ordinary", command=COMMAND):
        home = config.parents[1]
        env = dict(HOME=str(home), CFFIXED_USER_HOME=str(home), PATH="/usr/bin:/bin", TMPDIR=str(root) + "/")
        result = subprocess.run([binary, scenario, command], cwd=home, env=env,
                                capture_output=True, timeout=12, check=True, text=True)
        return result.stdout.strip()

    def check_backups(config, original):
        backups = list(config.parent.glob("config.toml.xyzlcu-backup-*"))
        require(len(backups) == (0 if original is None else 1), "backup count")
        for backup in backups:
            require(not backup.is_symlink() and backup.read_bytes() == original, "backup content")
            require(stat.S_IMODE(backup.stat().st_mode) == 0o600, "backup permissions")

    def swaps(config):
        return list(config.parent.glob(".xyzlcu-swap-*"))

    path = fresh()
    require(run(path) == "new" and path.read_bytes() == BLOCK, "new config and escaped absolute path")
    require(stat.S_IMODE(path.parent.stat().st_mode) == 0o700 and stat.S_IMODE(path.stat().st_mode) == 0o600,
            "new config permissions")
    require(run(path) == "present" and not swaps(path), "repeat should not write")
    check_backups(path, None)
    if core:
        home = path.parents[1]
        env = dict(HOME=str(home), CFFIXED_USER_HOME=str(home), PATH="/usr/bin:/bin", TMPDIR=str(root) + "/",
                   XYZLCU_DAEMON="0", XYZLCU_AUTOSTART="0", XYZLCU_AUTO_RESTART="0", XYZLCU_PREWARM="0",
                   XYZLCU_STREAM="0", XYZLCU_DOCTOR_HOME=str(home), XYZLCU_SOCKET=str(home / "absent.sock"))
        probe = subprocess.run([core, "doctor", "--mcp"], cwd=home, env=env, capture_output=True,
                               timeout=45, check=True, text=True)
        registration = json.loads(probe.stdout)["layers"]["registration"]
        item = next(source for source in registration["sources"] if source["id"] == "codex-config")
        require(registration["registered"] is True and registration["enabled"] is True and
                item["command"] == COMMAND and item["args"] == ["mcp"], "doctor command mismatch")
        require(path.read_bytes() == BLOCK, "diagnostic modified the config")
        print("PASS: local doctor reads the generated command and arguments exactly")
    for mode, data in [(0o600, b""), (0o640, b"# xyzlcu: [mcp_servers.xyzlcu]"),
                       (0o644, b'example = "xyzlcu # [mcp_servers.xyzlcu]"\r\n'),
                       (0o600, b'[mcp_servers.other]\nargs = [\n  "xyzlcu", "#",\n]\n'),
                       (0o600, b'[projects."/tmp/xyzlcu.a"]\ntrust_level = "trusted"\n'),
                       (0o600, b'[profile]\nxyzlcu = { note = "# = [test]" }\n')]:
        path = fresh(data, mode)
        newline = b"\r\n" if b"\r\n" in data else b"\n"
        separator = (newline if data.endswith(b"\n") else newline * 2) if data else b""
        require(run(path) == "saved" and path.read_bytes() == data + separator + BLOCK.replace(b"\n", newline),
                "exact append")
        require(stat.S_IMODE(path.stat().st_mode) == mode and not swaps(path), "mode or stale stage")
        check_backups(path, data)
        inode = path.stat().st_ino
        require(run(path) == "present" and path.stat().st_ino == inode, "second registration changed the file")
        check_backups(path, data)

    for data in [b"[mcp_servers.xyzlcu]\nenabled = false\n",
                 b"""[ "mcp_servers" . 'xyzlcu' . env ] # keep\n""",
                 b"'mcp_servers'.xyzlcu.command = '/bin/test'\n",
                 b'[mcp_servers]\n"XYZLCU" = {enabled = false}\n']:
        path = fresh(data)
        require(run(path) == "present" and path.read_bytes() == data, "existing server")
        check_backups(path, None)
    for data in [b"mcp_servers = { other = {} }\n", b'["mcp_servers"."xyz\\u006ccu"]\n',
                 b"[[mcp_servers.xyzlcu]]\n", b"a = [\n", b"example = '''open\n", b'example = "open\n',
                 b"a = { b = 1 ]", b"\xff", b"#\x00", b"[mcp_servers.xyzlcu", b"value = \n",
                 b"\n" * 65536 + b"#\n[mcp_servers.xyzlcu]\n"]:
        path = fresh(data)
        require(run(path) == MANUAL and path.read_bytes() == data, "unsafe syntax")
        check_backups(path, None)
    for command in ("relative", "/line\nbreak", "/tab\t", "/line\u2028separator", "/" + "a" * 2000):
        path = fresh()
        require(run(path, command=command) == WRITE and not path.parent.exists(), "invalid command")
    for size, expected in [(1048577, "refused"), (1048576, WRITE)]:
        data = b"#" * size
        path = fresh(data)
        require(run(path) == expected and path.read_bytes() == data, "input or output budget")
        check_backups(path, None)

    for unsafe in ["symlink", "hardlink", "directory", "fifo", "writable", "read-only", "parent", "parent-link"]:
        path = fresh()
        target = path.parents[1] / "other"
        target.write_bytes(INITIAL)
        if unsafe == "parent-link":
            path.parent.symlink_to(path.parents[1])
        else:
            path.parent.mkdir(mode=0o700)
        if unsafe == "symlink":
            path.symlink_to(target)
        elif unsafe == "hardlink":
            os.link(target, path)
        elif unsafe == "directory":
            path.mkdir()
        elif unsafe == "fifo":
            os.mkfifo(path)
        elif unsafe in ("writable", "read-only"):
            path.write_bytes(INITIAL)
            path.chmod(0o666 if unsafe == "writable" else 0o400)
        elif unsafe == "parent":
            path.parent.chmod(0o770)
        require(run(path) == "refused" and target.read_bytes() == INITIAL, unsafe)
        check_backups(path, None)
    for name in ("directory", "file"):
        path = fresh(INITIAL)
        handle = os.open(path.parent if name == "directory" else path, os.O_RDONLY)
        try:
            fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
            require(run(path) == BUSY and path.read_bytes() == INITIAL, "lock contention")
            check_backups(path, None)
        finally:
            os.close(handle)
    for scenario in ("replace", "in-place", "cancel", "directory", "stage", "stage-in-place", "backup"):
        path = fresh(INITIAL)
        require(run(path, scenario) == BUSY, scenario)
        require(path.read_bytes() == (OTHER if scenario in ("replace", "in-place", "directory") else INITIAL),
                "concurrent edit lost")
        old = path.parent.with_suffix(".previous") / path.name if scenario == "directory" else path
        check_backups(old, OTHER if scenario == "backup" else INITIAL)
        require([item.read_bytes() for item in swaps(old)] == ([OTHER] if scenario.startswith("stage") else []),
                "foreign stage changed")
    path = fresh()
    require(run(path, "late-replace") == BUSY and path.read_bytes() == OTHER and not swaps(path), "new file appeared")
    for scenario in ("late-replace", "late-in-place", "readback"):
        path = fresh(INITIAL)
        require(run(path, scenario) == "uncertain", "unconfirmed result reported as saved")
        require(path.read_bytes() == (OTHER if scenario == "readback" else INITIAL + b"\n" + BLOCK), "unexpected repair")
        require([item.read_bytes() for item in swaps(path)] == [INITIAL if scenario == "readback" else OTHER],
                "displaced editor data lost")
        check_backups(path, INITIAL)
    path = fresh(INITIAL)
    with ThreadPoolExecutor(max_workers=8) as pool:
        results = list(pool.map(run, [path] * 16))
    require(results.count("saved") == 1 and set(results) <= {BUSY, "saved", "present"}, "concurrent registration")
    require(path.read_bytes() == INITIAL + b"\n" + BLOCK and not swaps(path), "parallel output")
    check_backups(path, INITIAL)
    print(f"PASS: {homes} private config fixtures, including 16 competing writers and three post-swap uncertainties")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--core", type=Path, help="also check the generated fixture using this locally built core")
    options = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="xyzlcu-config-test-") as directory:
        check(Path(directory).resolve(), options.core.resolve(strict=True) if options.core else None)
