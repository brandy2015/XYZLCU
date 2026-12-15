#!/usr/bin/env python3
"""Inspect an official XYZLCU candidate ZIP without executing its payload."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import stat
import subprocess
import sys
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
VERSION = re.compile(r"\d+\.\d+\.\d+(?:-rc\.\d+)?")
DEVELOPMENT_VERSION = re.compile(r"\d+\.\d+\.\d+-dev\.[1-9]\d*")
FILES = ("xyzlcu", "xyzlcu-core", "install_pair.py", "LICENSE", "RELEASE_NOTES.md")
LIMIT = 32 * 1024 * 1024


def digest(data):
    return hashlib.sha256(data).hexdigest()


def git_file(commit, path):
    return subprocess.check_output(["git", "-C", str(ROOT), "show", f"{commit}:{path}"])


def unique_json_object(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError("Duplicate JSON manifest key: " + key)
        result[key] = value
    return result


def inspect_archive(path, sums, version, commit, *, development_preview=False):
    version_pattern = DEVELOPMENT_VERSION if development_preview else VERSION
    if not version_pattern.fullmatch(version) or not re.fullmatch(r"[a-f0-9]{40}", commit):
        raise ValueError("Expected exact version and full source SHA")
    stem = f"xyzlcu-v{version}-macos-universal"
    if path.name != stem + ".zip" or not path.is_file() or path.stat().st_size > LIMIT:
        raise ValueError("Archive name, type or size is invalid")
    expected_sum = digest(path.read_bytes()) + "  " + path.name
    if not sums.is_file() or sums.stat().st_size > 4096:
        raise ValueError("Invalid SHA256SUMS file type or size")
    if sums.read_text(encoding="utf-8").splitlines() != [expected_sum]:
        raise ValueError("SHA256SUMS does not match exact archive")
    for file, pattern in [
        ("Sources/client/xyzlcu.c", rb'^#define VERSION "([^"]+)"$'),
        ("Sources/xyzlcu/main.swift", rb'^let version = "([^"]+)"$'),
    ]:
        if re.findall(pattern, git_file(commit, file), re.M) != [version.encode()]:
            raise ValueError("Source version mismatch: " + file)
    expected = {f"{stem}/{name}" for name in FILES + ("BUILD_MANIFEST.json",)}
    with zipfile.ZipFile(path) as archive:
        entries = archive.infolist()
        names = [item.filename for item in entries]
        if len(names) != len(set(names)) or set(names) not in (expected, expected | {stem + "/"}):
            raise ValueError("Unexpected, duplicate or missing archive entries")
        if sum(item.file_size for item in entries) > LIMIT:
            raise ValueError("Uncompressed archive exceeds size budget")
        payload = {}
        for item in entries:
            mode = item.external_attr >> 16
            if item.is_dir():
                if item.filename != stem + "/" or not stat.S_ISDIR(mode):
                    raise ValueError("Invalid archive directory")
                continue
            if not stat.S_ISREG(mode) or item.flag_bits & 1:
                raise ValueError("Nonregular or encrypted archive entry")
            name = item.filename.rsplit("/", 1)[1]
            if name in ("xyzlcu", "xyzlcu-core") and not mode & stat.S_IXUSR:
                raise ValueError("Missing executable permission: " + name)
            payload[name] = archive.read(item)
    manifest = json.loads(payload["BUILD_MANIFEST.json"], object_pairs_hook=unique_json_object)
    hashes = {name: digest(payload[name]) for name in FILES}
    if (not isinstance(manifest, dict) or type(manifest.get("schema")) is not int
            or manifest != {"schema": 1, "version": version, "source_commit": commit, "sha256": hashes}):
        raise ValueError("Build manifest or payload digests do not match")
    for name, source in (("LICENSE", "LICENSE"), ("install_pair.py", "scripts/install_pair.py")):
        if payload[name] != git_file(commit, source):
            raise ValueError("Packaged source file differs from release commit: " + name)
    if commit.encode() not in payload["RELEASE_NOTES.md"]:
        raise ValueError("Release notes omit source revision")
    return payload, hashes


def verify_native(payload):
    # Inspect only the two expected regular executable files. Do not run
    # any downloaded binary or installer or unpack arbitrary archive paths.
    with tempfile.TemporaryDirectory(prefix="xyzlcu-release-verify-") as tmp:
        for name, identifier in (("xyzlcu", "com.xyztech.xyzlcu.client"),
                                 ("xyzlcu-core", "com.xyztech.xyzlcu")):
            file = Path(tmp) / name
            file.write_bytes(payload[name])
            file.chmod(0o700)
            architectures = subprocess.check_output(["lipo", "-archs", file], text=True).split()
            if sorted(architectures) != ["arm64", "x86_64"]:
                raise ValueError("Missing required universal slice: " + name)
            subprocess.run(["codesign", "--verify", "--strict", file], check=True)
            info = subprocess.check_output(["codesign", "-d", "--verbose=4", file],
                                           stderr=subprocess.STDOUT, text=True)
            if not re.search(r"^Identifier=" + re.escape(identifier) + r"$", info, re.M):
                raise ValueError("Unexpected signing identifier: " + name)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archive", required=True, type=Path)
    parser.add_argument("--checksums", required=True, type=Path)
    parser.add_argument("--version", required=True)
    parser.add_argument("--commit", required=True)
    parser.add_argument("--development-preview", action="store_true", help="Explicitly verify a dev-only preview, never a stable or RC archive")
    a = parser.parse_args()
    try:
        payload, hashes = inspect_archive(a.archive, a.checksums, a.version, a.commit, development_preview=a.development_preview)
        verify_native(payload)
        print(json.dumps({"verified": True, "version": a.version, "source_commit": a.commit,
                          "development_preview": a.development_preview,
                          "payload_sha256": hashes, "architectures": ["arm64", "x86_64"],
                          "scope": "Checksum, exact source files, ZIP layout, signature validity and signing identifiers; not publisher trust or notarization."},
                         indent=2))
    except (OSError, ValueError, TypeError, KeyError, subprocess.CalledProcessError, zipfile.BadZipFile) as exc:
        print(f"RELEASE_ARCHIVE_FAILED: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
