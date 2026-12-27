#!/usr/bin/env python3
"""Archive validation negative cases, using only a previously built local ZIP."""
import copy
import hashlib
import json
from pathlib import Path
import stat
import sys
import tempfile
import warnings
import zipfile
from verify_release_archive import APP_HELPER, inspect_archive, requires_app_helper

archive = Path(sys.argv[1])
sums = Path(sys.argv[2])
version, commit = sys.argv[3:5]
inspect_archive(archive, sums, version, commit)

with zipfile.ZipFile(archive) as original:
    entries = [(i, original.read(i)) for i in original.infolist()]
stem = archive.stem

def negative(label, mutate, reason):
    with tempfile.TemporaryDirectory(prefix="xyzlcu-archive-negative-") as tmp:
        output = Path(tmp) / archive.name
        checksums = Path(tmp) / "SHA256SUMS"
        with warnings.catch_warnings():
            warnings.simplefilter("ignore", UserWarning)
            with zipfile.ZipFile(output, "w") as z:
                for info, data in mutate(entries):
                    z.writestr(info, data)
        checksums.write_text(hashlib.sha256(output.read_bytes()).hexdigest() + "  " + output.name + "\n")
        try:
            inspect_archive(output, checksums, version, commit)
        except ValueError as error:
            assert reason in str(error), (label, str(error))
            print("PASS:", label)
        else:
            raise AssertionError(label + " was incorrectly accepted")

negative("unexpected path", lambda e: e + [(stem + "/../outside", b"x")], "archive entries")
negative("duplicate entry", lambda e: e + [e[-1]], "archive entries")
negative("missing installer", lambda e: [(i,d) for i,d in e if i.filename != stem + "/install_pair.py"], "archive entries")
negative("changed binary with recomputed outer checksum",
         lambda e: [(i,d+b"x" if i.filename == stem + "/xyzlcu" else d) for i,d in e], "payload digests")
def wrong_source(entries):
    result = []
    for info, data in entries:
        if info.filename == stem + "/BUILD_MANIFEST.json":
            value = json.loads(data)
            value["source_commit"] = "0" * 40
            data = json.dumps(value).encode()
        result.append((info,data))
    return result
negative("wrong source revision", wrong_source, "Build manifest")
with tempfile.TemporaryDirectory(prefix="xyzlcu-archive-checksum-") as tmp:
    invalid = Path(tmp) / "SHA256SUMS"
    invalid.write_text("0"*64 + "  " + archive.name + "\n")
    try:
        inspect_archive(archive, invalid, version, commit)
    except ValueError as error:
        assert "SHA256SUMS" in str(error)
        print("PASS: incorrect external checksum")
    else:
        raise AssertionError("Incorrect checksum accepted")
def mutate_mode(entries, member, mode):
    result = []
    for info, data in entries:
        if info.filename == stem + "/" + member:
            info = copy.copy(info)
            info.external_attr = mode << 16
        result.append((info, data))
    return result


negative("symbolic link payload",
         lambda e: mutate_mode(e, "xyzlcu", stat.S_IFLNK | 0o777),
         "Nonregular")
negative("missing executable permission",
         lambda e: mutate_mode(e, "xyzlcu", stat.S_IFREG | 0o644),
         "Missing executable permission")


def duplicate_key(entries):
    return [(i, b'{"schema":1,' + d.lstrip()[1:] if i.filename ==
             stem + "/BUILD_MANIFEST.json" else d) for i, d in entries]


negative("duplicate manifest key", duplicate_key, "Duplicate JSON manifest key")


def altered_installer(entries):
    changed = [(i, d + b"\n# altered\n" if i.filename ==
                stem + "/install_pair.py" else d) for i, d in entries]
    new_installer = next(d for i, d in changed if i.filename == stem + "/install_pair.py")
    result = []
    for info, data in changed:
        if info.filename == stem + "/BUILD_MANIFEST.json":
            value = json.loads(data)
            value["sha256"]["install_pair.py"] = hashlib.sha256(new_installer).hexdigest()
            data = json.dumps(value).encode()
        result.append((info, data))
    return result


negative("changed installer with recomputed manifest", altered_installer,
         "Packaged source file differs")


def changed_helper(entries):
    name = stem + "/" + APP_HELPER
    changed = next(data for item, data in entries if item.filename == name) + b"!"
    result = []
    for item, data in entries:
        if item.filename == name:
            data = changed
        elif item.filename == stem + "/BUILD_MANIFEST.json":
            manifest = json.loads(data)
            manifest["app_sha256"][APP_HELPER] = hashlib.sha256(changed).hexdigest()
            data = json.dumps(manifest).encode()
        result.append((item, data))
    return result


if requires_app_helper(version):
    negative("second application",
             lambda e: e + [(stem + "/XYZLCU Quick.app/Contents/Info.plist", b"unexpected")],
             "archive entries")
    negative("missing task helper",
             lambda e: [(i, d) for i, d in e if i.filename != stem + "/" + APP_HELPER],
             "missing the bundled")
    negative("task helper missing executable mode",
             lambda e: mutate_mode(e, APP_HELPER, stat.S_IFREG | 0o644),
             "Missing executable permission")
    negative("different helper with recomputed manifest", changed_helper, "Bundled task helper differs")
    print("PASS 14 archive integrity negative checks")
else:
    print("PASS 10 archive integrity negative checks")
