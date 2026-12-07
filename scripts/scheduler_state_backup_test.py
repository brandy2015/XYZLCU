#!/usr/bin/env python3
import fcntl
import hashlib
import json
import os
from pathlib import Path
import tempfile

from scheduler_state_backup import audit, verify_backup


def refuse(fn, fragment):
    try:
        fn()
    except (ValueError, OSError) as exc:
        assert fragment in str(exc), exc
    else:
        raise AssertionError("expected refusal")


def record(path, obj):
    fd = os.open(path, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600)
    with os.fdopen(fd, "w") as stream:
        json.dump(obj, stream)


def main():
    with tempfile.TemporaryDirectory(prefix="xyzlcu-state-backup-") as tmp:
        root = Path(tmp) / "state"
        root.mkdir(mode=0o700)
        history = root / "scheduler-history"
        history.mkdir(mode=0o700)
        item = history / "old.json"
        checkpoint = root / "scheduler-queue-test.json"
        record(item, {"schema": 1, "batchID": "old", "tasks": []})
        record(checkpoint, {"schema": 1, "rows": [{"id": "waiting", "digest": "a"*64, "state": "queued"}]})
        original = {p: p.read_bytes() for p in (item, checkpoint)}
        report = audit(root)
        assert report["recordCount"] == 2 and report["checkpointStates"][checkpoint.name] == {"queued":1}
        assert all("checkpoint" in value for value in report["downgradeGuard"].values())
        backup = Path(tmp) / "backup"
        result = audit(root, backup)
        manifest = json.loads((backup / "manifest.json").read_text())
        assert result["backup"] == str(backup.resolve()) and manifest["recordCount"] == 2
        for row in manifest["records"]:
            p = backup / row["path"]
            assert hashlib.sha256(p.read_bytes()).hexdigest() == row["sha256"]
            assert p.read_bytes() == (root / row["path"]).read_bytes()
            assert p.stat().st_mode & 0o777 == 0o600
        assert backup.stat().st_mode & 0o777 == 0o700
        assert verify_backup(backup)["verifiedRecords"] == 2
        copy = backup / checkpoint.name
        original_copy = copy.read_bytes()
        obj = json.loads(original_copy)
        obj["rows"][0]["digest"] = "b" * 64
        copy.write_text(json.dumps(obj))
        refuse(lambda: verify_backup(backup), "checksum mismatch")
        copy.write_bytes(original_copy)
        copy.unlink()
        refuse(lambda: verify_backup(backup), "record set mismatch")
        copy.write_bytes(original_copy); copy.chmod(0o600)
        manifest_path = backup / "manifest.json"
        manifest_original = manifest_path.read_bytes()
        obj = json.loads(manifest_original)
        obj["records"][0]["path"] = "../outside"
        manifest_path.write_text(json.dumps(obj))
        refuse(lambda: verify_backup(backup), "record set mismatch")
        manifest_path.write_bytes(manifest_original)
        assert verify_backup(backup)["restorePerformed"] is False

        refuse(lambda: audit(root, backup), "File exists")
        refuse(lambda: audit(root, root/"copy"), "outside")
        for name in ("scheduler.sock.lock", "scheduler.lock", "scheduler-control.lock"):
            fd = os.open(root / name, os.O_RDWR)
            try:
                fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
                refuse(lambda: audit(root), "unavailable" if name.endswith("control.lock") else "retains its lease")
            finally:
                os.close(fd)
        for p, data in original.items():
            assert p.read_bytes() == data
        broken = root / "scheduler-queue-bad.json"
        record(broken, {"schema": 99, "rows": []})
        refuse(lambda: audit(root), "schema")
        broken.unlink()
        broken.symlink_to(checkpoint)
        refuse(lambda: audit(root), "Too many levels")
        broken.unlink()
        assert checkpoint.read_bytes() == original[checkpoint]
        print("PASS: private metadata audit, byte-exact exclusive backup, digest manifest, live-lock refusal, unsupported schema and symlink refusal")


if __name__ == "__main__":
    main()
