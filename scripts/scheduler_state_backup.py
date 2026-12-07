#!/usr/bin/env python3
"""Offline scheduler metadata audit and exclusive backup. No state conversion."""
import argparse
import collections
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import sys

from install_pair import scheduler_install_guard, guard_scheduler_downgrade

LIMIT = 65536
NAME = r"[a-z0-9][a-z0-9_-]{0,23}"
QUEUE_STATES = {
    "queued", "awaiting_payload", "dequeued", "completed", "failed_or_uncertain",
    "batch_error", "queue_deadline", "not_started_cancelled", "not_started_discarded",
    "outcome_uncertain_interrupted",
}


def unique_object(pairs):
    out = {}
    for key, value in pairs:
        if key in out:
            raise ValueError("duplicate JSON field")
        out[key] = value
    return out


def read_record(path, limit=LIMIT):
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC)
    try:
        info = os.fstat(fd)
        if (not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid()
                or info.st_nlink != 1 or info.st_mode & 0o077 or not 0 < info.st_size <= limit):
            raise ValueError("invalid private metadata record: " + path.name)
        with os.fdopen(os.dup(fd), "rb") as stream:
            data = stream.read(limit + 1)
        if len(data) != info.st_size:
            raise ValueError("metadata size changed: " + path.name)
        obj = json.loads(data, object_pairs_hook=unique_object,
                         parse_constant=lambda _: (_ for _ in ()).throw(ValueError("nonfinite JSON")))
        if not isinstance(obj, dict):
            raise ValueError("expected metadata object")
        return data, obj
    finally:
        os.close(fd)


def bounded_entries(directory, limit):
    info = directory.lstat()
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid() or info.st_mode & 0o077:
        raise ValueError("invalid private metadata directory: " + directory.name)
    entries = []
    with os.scandir(directory) as iterator:
        for entry in iterator:
            if len(entries) == limit:
                raise ValueError("metadata enumeration budget exceeded")
            entries.append(Path(entry.path))
    return sorted(entries)


def validate_checkpoint(obj):
    rows = obj.get("rows")
    if (set(obj) != {"schema", "rows"} or type(obj["schema"]) is not int or obj["schema"] != 1
            or not isinstance(rows, list) or len(rows) > 128):
        raise ValueError("unsupported queue checkpoint schema")
    seen = set()
    states = collections.Counter()
    for row in rows:
        if (not isinstance(row, dict) or set(row) != {"id", "digest", "state"}
                or not isinstance(row["id"], str) or not re.fullmatch(NAME, row["id"])
                or row["id"] in seen or not isinstance(row["digest"], str)
                or not re.fullmatch(r"[a-f0-9]{64}", row["digest"])
                or not isinstance(row["state"], str) or row["state"] not in QUEUE_STATES):
            raise ValueError("invalid checkpoint row")
        seen.add(row["id"])
        states[row["state"]] += 1
    if states["queued"] + states["awaiting_payload"] > 8 or states["dequeued"] > 1:
        raise ValueError("checkpoint capacity exceeded")
    return dict(states)


def collect(root):
    files = {}
    checkpoints = {}
    for path in bounded_entries(root, 1024):
        if path.name.startswith("scheduler-queue-") and path.name.endswith(".json"):
            if not re.fullmatch("scheduler-queue-" + NAME + r"\.json", path.name):
                raise ValueError("invalid checkpoint name")
            data, obj = read_record(path)
            checkpoints[path.name] = validate_checkpoint(obj)
            files[path.name] = data
    for directory in ("scheduler-history", "scheduler-archive"):
        path = root / directory
        if not os.path.lexists(path):
            continue
        count = 0
        for record in bounded_entries(path, 256):
            if not record.name.endswith(".json"):
                continue
            if not re.fullmatch(NAME + r"\.json", record.name):
                raise ValueError("invalid journal name")
            count += 1
            if count > 128:
                raise ValueError("journal capacity exceeded")
            data, obj = read_record(record)
            # Preserve journal bytes. This checks envelope and identity, not
            # the complete Swift journal semantics or external task outcome.
            if type(obj.get("schema")) is not int or obj["schema"] != 1 or obj.get("batchID") != record.stem:
                raise ValueError("unsupported or mismatched journal envelope")
            files[directory + "/" + record.name] = data
    return files, checkpoints


def write_exclusive(path, data):
    fd = os.open(path, os.O_CREAT | os.O_EXCL | os.O_WRONLY | os.O_NOFOLLOW | os.O_CLOEXEC, 0o600)
    with os.fdopen(fd, "wb") as stream:
        stream.write(data)
        stream.flush()
        os.fsync(stream.fileno())


def audit(root, destination=None):
    # Hold cooperating scheduler/service leases, then the control lock,
    # matching scheduler recovery's lock order. No active job is interrupted.
    with scheduler_install_guard(root):
        fd = os.open(root / "scheduler-control.lock",
                     os.O_CREAT | os.O_RDWR | os.O_NOFOLLOW | os.O_CLOEXEC, 0o600)
        try:
            info = os.fstat(fd)
            if (not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid()
                    or info.st_nlink != 1 or info.st_mode & 0o077):
                raise ValueError("invalid scheduler control lock")
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            files, checkpoints = collect(root)
            blockers = {}
            for version in ("0.14.0", "0.14.1"):
                try:
                    guard_scheduler_downgrade(version, root)
                    blockers[version] = None
                except ValueError as exc:
                    blockers[version] = str(exc)
            report = {"ok": True, "schema": 1, "recordCount": len(files),
                      "checkpointStates": checkpoints, "downgradeGuard": blockers,
                      "retrySafe": False, "sourceRecordsModified": False,
                      "records": [{"path": name, "bytes": len(data),
                                   "sha256": hashlib.sha256(data).hexdigest()}
                                  for name, data in sorted(files.items())]}
            if destination is not None:
                # No overwrite and no restore instruction. A missing manifest
                # means an incomplete backup; preserve it for inspection.
                if os.path.lexists(destination):
                    raise FileExistsError("File exists: backup destination")
                destination = destination.resolve()
                if destination == root.resolve() or root.resolve() in destination.parents:
                    raise ValueError("backup destination must be outside the live state directory")
                destination.mkdir(mode=0o700, parents=False, exist_ok=False)
                for name, data in sorted(files.items()):
                    target = destination / name
                    if target.parent != destination:
                        target.parent.mkdir(mode=0o700, exist_ok=True)
                    write_exclusive(target, data)
                write_exclusive(destination / "manifest.json",
                                json.dumps(report, sort_keys=True, indent=2).encode() + b"\n")
                report["backup"] = str(destination)
            return report
        finally:
            os.close(fd)


def verify_backup(directory):
    # This is deliberately read-only; it never restores into a live store.
    # The manifest is a consistency check, not an authenticated signature.
    bounded_entries(directory, 1024)
    _, manifest = read_record(directory / "manifest.json", 512 * 1024)
    rows = manifest.get("records")
    if (type(manifest.get("schema")) is not int or manifest["schema"] != 1
            or manifest.get("ok") is not True or not isinstance(rows, list)
            or len(rows) > 1280 or type(manifest.get("recordCount")) is not int
            or manifest["recordCount"] != len(rows)):
        raise ValueError("invalid or unsupported backup manifest")
    files, checkpoints = collect(directory)
    expected = {}
    for row in rows:
        if (not isinstance(row, dict) or set(row) != {"path", "bytes", "sha256"}
                or not isinstance(row["path"], str) or row["path"] in expected
                or type(row["bytes"]) is not int or not 0 < row["bytes"] <= LIMIT
                or not isinstance(row["sha256"], str)
                or not re.fullmatch(r"[a-f0-9]{64}", row["sha256"])):
            raise ValueError("invalid backup manifest record")
        expected[row["path"]] = (row["bytes"], row["sha256"])
    # No manifest-supplied path is ever opened; enumerate supported private
    # records independently, then compare exact sets and contents.
    if set(expected) != set(files):
        raise ValueError("backup metadata record set mismatch")
    for name, data in files.items():
        if expected[name] != (len(data), hashlib.sha256(data).hexdigest()):
            raise ValueError("backup metadata checksum mismatch: " + name)
    if manifest.get("checkpointStates") != checkpoints:
        raise ValueError("backup checkpoint state summary mismatch")
    return {"ok": True, "verifiedRecords": len(files),
            "sourceRecordsModified": False, "restorePerformed": False,
            "authenticated": False, "retrySafe": False}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--backup", type=Path, help="new directory outside live state; must not exist")
    mode.add_argument("--verify", type=Path, help="verify an existing private backup without restoring")
    args = parser.parse_args()
    try:
        result = verify_backup(args.verify) if args.verify is not None else audit(Path.home() / ".xyzlcu", args.backup)
        print(json.dumps(result, indent=2))
        return 0
    except (OSError, ValueError) as exc:
        print(json.dumps({"ok": False, "error": str(exc), "retrySafe": False}), file=sys.stderr)
        return 6


if __name__ == "__main__":
    sys.exit(main())
