#!/usr/bin/env python3
"""Publish a signed XYZLCU pair. The active directory has a stable absolute path on macOS."""
import argparse
import ctypes
from contextlib import contextmanager, nullcontext
import fcntl
import filecmp
import json
import os
from pathlib import Path
import re
import shutil
import stat
import subprocess
import sys
import tempfile

NAMES = ("xyzlcu-core", "xyzlcu")
PRIVATE_DIR = ".xyzlcu-install"


def exchange(left, right):
    # RENAME_SWAP is a single filesystem operation, including the rollback snapshot.
    rename = ctypes.CDLL("/usr/lib/libSystem.B.dylib", use_errno=True).renamex_np
    rename.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.c_uint]
    rename.restype = ctypes.c_int
    if rename(os.fsencode(left), os.fsencode(right), 2) != 0:
        error = ctypes.get_errno()
        raise OSError(error, "could not atomically exchange XYZLCU releases: " + os.strerror(error))


def codesign(*args):
    result = subprocess.run(["/usr/bin/codesign", *args], capture_output=True, text=True)
    if result.returncode:
        raise ValueError(result.stderr.strip() or "codesign validation failed")
    return result.stdout + result.stderr


def check_versions(staged):
    env = {k: v for k, v in os.environ.items() if not k.startswith("XYZLCU_")}
    env.update(XYZLCU_DAEMON="0", XYZLCU_SOCKET=str(staged / "unused.sock"))

    def probe(name, flag, prefix):
        response = subprocess.run([staged / name, flag], env=env, stdin=subprocess.DEVNULL,
                                  capture_output=True, text=True, timeout=10)
        value = response.stdout.strip()
        if response.returncode or not re.fullmatch(re.escape(prefix) + r"[\w.+-]+", value):
            raise ValueError(f"could not read the release version from {name}")
        return value[len(prefix):]

    core_version = probe("xyzlcu-core", "--version", "xyzlcu ")
    client_bytes = (staged / "xyzlcu").read_bytes()
    if b"--client-version\0" in client_bytes:
        versions = {probe("xyzlcu", "--client-version", "xyzlcu-client ")}
    else:
        # Older clients forward --version to the core. Their own version was
        # compiled into the daemon request header, including in each binary slice.
        versions = {v.decode("ascii") for v in re.findall(rb'\{"v":"([\w.+-]+)","proto":2,"argv":\[', client_bytes)}
    if versions != {core_version}:
        raise ValueError(f"release version mismatch: client {sorted(versions)}, core {core_version}")
    return core_version


def verify(staged, installed):
    for name in NAMES:
        new = staged / name
        if not new.is_file() or not os.access(new, os.X_OK):
            raise ValueError(f"missing executable: {new}")
        codesign("--verify", "--strict", new)
        old = installed / name
        if old.is_file() and "Signature=adhoc" not in codesign("-dvv", old).splitlines():
            # Apple tracks privacy decisions by code identity. Keep the designated
            # requirement of an installed distribution-signed executable across upgrades.
            requirement = next((line.removeprefix("designated => ") for line in codesign("-d", "-r-", old).splitlines()
                                if line.startswith("designated => ")), None)
            try:
                if "Signature=adhoc" in codesign("-dvv", new).splitlines():
                    raise ValueError("new executable has an ad-hoc signature")
                if not requirement:
                    raise ValueError("missing designated requirement")
                codesign("--verify", "--strict", "-R=" + requirement, new)
            except ValueError as error:
                raise ValueError(f"signing identity changed for {name}; rebuild with the installed "
                                 f"XYZLCU_CODESIGN_IDENTITY before upgrading ({error})") from error
    return check_versions(staged)


def guard_scheduler_downgrade(version, state_root):
    # Pre-0.14.1 schedulers cannot recognize archived IDs or cancelled
    # journal states. Refuse downgrade when incompatible state is present.
    # Do not mutate, delete or migrate the user's history.
    if not re.fullmatch(r"\d+\.\d+\.\d+", version):
        return
    numeric = tuple(map(int, version.split(".")))
    if numeric < (0, 14, 2) and state_root.exists():
        for index, path in enumerate(state_root.iterdir()):
            if index >= 1024:
                raise ValueError("scheduler state enumeration exceeds downgrade budget")
            if path.name.startswith("scheduler-queue-") and path.name.endswith(".json"):
                raise ValueError("downgrade blocked: queue checkpoints require migration")
    if numeric >= (0, 14, 1):
        return
    for directory in ("scheduler-history", "scheduler-archive"):
        path = state_root / directory
        if not path.exists():
            continue
        if path.is_symlink() or not path.is_dir():
            raise ValueError("scheduler state directory cannot be verified for downgrade")
        for index, record in enumerate(path.iterdir()):
            if index >= 256:
                raise ValueError("scheduler history enumeration exceeds downgrade budget")
            if record.name.endswith(".json"):
                if directory == "scheduler-archive":
                    raise ValueError("downgrade blocked: archived scheduler IDs require migration")
                if record.is_symlink() or not record.is_file() or record.stat().st_size > 65536:
                    raise ValueError("scheduler history cannot be verified for downgrade")
                obj = json.loads(record.read_bytes())
                if not isinstance(obj, dict) or not isinstance(obj.get("tasks"), list) or not all(
                    isinstance(task, dict) for task in obj["tasks"]
                ):
                    raise ValueError("scheduler history cannot be verified for downgrade")
                if obj.get("cancelRequestedAt") is not None or any(
                    task.get("state") == "not_started_cancelled" for task in obj["tasks"]
                ):
                    raise ValueError("downgrade blocked: cancelled scheduler records require migration")


def link_snapshot(source, dest):
    dest.mkdir(mode=0o700)
    for name in NAMES:
        if (source / name).is_file():
            os.link(source / name, dest / name)


@contextmanager
def scheduler_install_guard(root):
    """Block cooperating service/batch admission throughout a default install.

    Both locks are nonblocking, never kill a process, and never unlock
    another process's inherited worker lease.
    """
    root.mkdir(mode=0o700, exist_ok=True)
    info = root.lstat()
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid() or info.st_mode & 0o077:
        raise ValueError("scheduler state root must be owned and private")
    descriptors = []
    try:
        for name in ("scheduler.sock.lock", "scheduler.lock"):
            fd = os.open(root / name, os.O_CREAT | os.O_RDWR | os.O_NOFOLLOW | os.O_CLOEXEC, 0o600)
            descriptors.append(fd)
            info = os.fstat(fd)
            if (not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid()
                    or info.st_nlink != 1 or info.st_mode & 0o077):
                raise ValueError("invalid scheduler installation lease")
            try:
                fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError as error:
                raise ValueError("scheduler service or active batch retains its lease; stop normally before installing") from error
        yield
    finally:
        for fd in reversed(descriptors):
            os.close(fd)


def install(source, bin_dir, rollback=False):
    private = bin_dir / PRIVATE_DIR
    if rollback:
        if not private.is_dir():
            raise ValueError("no complete previous XYZLCU release to restore")
    else:
        bin_dir.mkdir(parents=True, exist_ok=True)
        private.mkdir(mode=0o700, exist_ok=True)
    if private.is_symlink() or not private.is_dir() or private.stat().st_uid != os.getuid() or private.stat().st_mode & 0o022:
        raise ValueError(f"expected a private XYZLCU directory at {private}")
    lock = os.open(private, os.O_RDONLY | os.O_DIRECTORY)
    try:
        fcntl.flock(lock, fcntl.LOCK_EX)
        guard = (scheduler_install_guard(Path.home() / ".xyzlcu")
                 if bin_dir == (Path.home() / ".local/bin").resolve() else nullcontext())
        with guard:
            return publish(source, bin_dir, private, rollback)
    finally:
        os.close(lock)


def publish(source, bin_dir, private, rollback):
    active = private / "active"
    public_links = {name: str(Path(PRIVATE_DIR) / "active" / name) for name in NAMES}
    legacy = []
    for name, target in public_links.items():
        public = bin_dir / name
        if public.is_symlink():
            if os.readlink(public) != target:
                raise ValueError(f"existing symlink has a different target: {public}")
        elif public.exists():
            if not stat.S_ISREG(public.stat().st_mode):
                raise ValueError(f"expected a regular executable at {public}")
            if active.exists() and (not (active / name).exists() or not os.path.samefile(public, active / name)):
                raise ValueError(f"public executable was replaced outside the installer: {public}")
            legacy.append(name)
    if rollback:
        source = active / "previous"
        if not all((source / name).is_file() for name in NAMES):
            raise ValueError("no complete previous XYZLCU release to restore")
    # Under the exclusive lock these are leftovers from a terminated installer.
    for leftover in private.glob(".stage-*"):
        shutil.rmtree(leftover)

    stage = Path(tempfile.mkdtemp(prefix=".stage-", dir=private))
    try:
        candidate = stage / "candidate"
        candidate.mkdir(mode=0o700)
        for name in NAMES:
            shutil.copy2(source / name, candidate / name)
        target_version = verify(candidate, active if active.exists() else bin_dir)
        if bin_dir == (Path.home() / ".local/bin").resolve():
            guard_scheduler_downgrade(target_version, Path.home() / ".xyzlcu")

        if not active.exists():
            # Redirect legacy public entries one at a time to the SAME inodes.
            # A killed migration can be resumed; it never partially activates new code.
            original = stage / "original"
            original.mkdir(mode=0o700)
            for name in legacy:
                os.link(bin_dir / name, original / name)
            os.rename(original, active)
        for name, target in public_links.items():
            public = bin_dir / name
            if not public.is_symlink():
                alias = stage / name
                os.symlink(target, alias)
                os.replace(alias, public)

        if all((active / name).is_file() and filecmp.cmp(active / name, candidate / name, shallow=False) for name in NAMES):
            return "already installed"
        link_snapshot(active, candidate / "previous")
        exchange(active, candidate)
        return "rolled back" if rollback else "installed"
    finally:
        shutil.rmtree(stage)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bin-dir", type=Path, default=Path.home() / ".local/bin")
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--from-build", type=Path)
    group.add_argument("--rollback", action="store_true")
    args = parser.parse_args()
    try:
        result = install(args.from_build, args.bin_dir.resolve(), args.rollback)
    except (OSError, ValueError, subprocess.TimeoutExpired) as error:
        parser.exit(1, f"xyzlcu install: {error}\n")
    print(f"{result}: {args.bin_dir / 'xyzlcu'} + {args.bin_dir / 'xyzlcu-core'}")


if __name__ == "__main__":
    main()
