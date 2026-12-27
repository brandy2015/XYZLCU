#!/usr/bin/env python3
"""Inspect an official XYZLCU release ZIP without executing its payload.

Since 1.1.1 the archive is the complete package: xyzlcu, xyzlcu-core, the
menu-bar app XYZLCU.app, install.sh, install_pair.py, LICENSE,
RELEASE_NOTES.md and BUILD_MANIFEST.json.
"""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import plistlib
import re
import stat
import subprocess
import sys
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
VERSION = re.compile(r"\d+\.\d+\.\d+(?:-rc\.\d+)?")
FILES = ("xyzlcu", "xyzlcu-core", "install_pair.py", "install.sh", "LICENSE", "RELEASE_NOTES.md")
APP = "XYZLCU.app"
APP_ID = "com.xyztech.xyzlcu.agent.control"
APP_HELPER = f"{APP}/Contents/Helpers/xyzlcu-core"
LANGUAGES = ("en", "zh-Hans", "zh-Hant", "ja", "ko", "de", "fr", "es", "pt-BR", "it", "ru", "ar")
APP_FILES = (
    f"{APP}/Contents/Info.plist",
    f"{APP}/Contents/MacOS/XYZLCUAgent",
    f"{APP}/Contents/Resources/AppIcon.icns",
    f"{APP}/Contents/_CodeSignature/CodeResources",
) + tuple(f"{APP}/Contents/Resources/{lang}.lproj/Localizable.strings" for lang in LANGUAGES)
LIMIT = 64 * 1024 * 1024


def requires_app_helper(version):
    """RC2 and subsequent releases ship one movable, self-contained app."""
    if not VERSION.fullmatch(version):
        raise ValueError("Invalid release version")
    number, _, candidate = version.partition("-rc.")
    parts = tuple(map(int, number.split(".")))
    if parts != (2, 0, 0):
        return parts > (2, 0, 0)
    return not candidate or int(candidate) >= 2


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


def safe_relative(name, stem):
    if "\\" in name or name.startswith("/") or not name.startswith(stem + "/"):
        raise ValueError("Unexpected, duplicate or missing archive entries")
    parts = PurePosixPath(name).parts
    if any(part in ("..", ".") for part in parts) or "__MACOSX" in parts:
        raise ValueError("Unexpected, duplicate or missing archive entries")
    return name[len(stem) + 1:]


class _UniquePlist(dict):
    def __setitem__(self, key, value):
        if key in self:
            raise ValueError("Duplicate Info.plist key: " + key)
        super().__setitem__(key, value)


def checked_bundle_info(data, version):
    """Keep the numeric Apple version and the exact RC identity in sync."""
    if not VERSION.fullmatch(version):
        raise ValueError("Invalid release version")
    info = plistlib.loads(data, dict_type=_UniquePlist)
    short = version.partition("-")[0]
    if not isinstance(info, dict) or info.get("CFBundleShortVersionString") != short:
        raise ValueError("XYZLCU.app Info.plist CFBundleShortVersionString mismatch")
    # Older stable bundles have no development field. Every RC must name
    # its exact candidate. Never accept another RC or a stable build for it.
    if short != version or "XYZLCUDevelopmentVersion" in info:
        if info.get("XYZLCUDevelopmentVersion") != version:
            raise ValueError("XYZLCU.app Info.plist XYZLCUDevelopmentVersion mismatch")
    return info


def inspect_archive(path, sums, version, commit):
    if not VERSION.fullmatch(version) or not re.fullmatch(r"[a-f0-9]{40}", commit):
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
    checked_bundle_info(git_file(commit, "Integrations/AgentControlCenter/Info.plist"), version)
    expected_files = set(FILES + ("BUILD_MANIFEST.json",) + APP_FILES)
    if requires_app_helper(version):
        expected_files.add(APP_HELPER)
    expected_dirs = {""}
    for name in expected_files:
        parent = PurePosixPath(name).parent
        while str(parent) != ".":
            expected_dirs.add(str(parent))
            parent = parent.parent
    with zipfile.ZipFile(path) as archive:
        entries = archive.infolist()
        names = [item.filename for item in entries]
        if len(names) != len(set(names)):
            raise ValueError("Unexpected, duplicate or missing archive entries")
        if sum(item.file_size for item in entries) > LIMIT:
            raise ValueError("Uncompressed archive exceeds size budget")
        payload, app_payload, modes = {}, {}, {}
        seen_files, seen_dirs = set(), set()
        for item in entries:
            relative = safe_relative(item.filename, stem).rstrip("/") if item.is_dir() else safe_relative(item.filename, stem)
            mode = item.external_attr >> 16
            if item.flag_bits & 1:
                raise ValueError("Nonregular or encrypted archive entry")
            if item.is_dir():
                if relative not in expected_dirs or (mode and not stat.S_ISDIR(mode)):
                    raise ValueError("Unexpected, duplicate or missing archive entries"
                                     if relative not in expected_dirs else "Invalid archive directory")
                seen_dirs.add(relative)
                continue
            if relative not in expected_files:
                raise ValueError("Unexpected, duplicate or missing archive entries")
            if mode and not stat.S_ISREG(mode):
                raise ValueError("Nonregular or encrypted archive entry")
            base = relative.rsplit("/", 1)[-1]
            if relative in ("xyzlcu", "xyzlcu-core", "install.sh", f"{APP}/Contents/MacOS/XYZLCUAgent", APP_HELPER) \
                    and not mode & stat.S_IXUSR:
                raise ValueError("Missing executable permission: " + base)
            data = archive.read(item)
            seen_files.add(relative)
            if relative.startswith(APP + "/"):
                app_payload[relative] = data
            else:
                payload[relative] = data
        missing = expected_files - seen_files
        if missing:
            if missing == {APP + "/Contents/MacOS/XYZLCUAgent"} or any(m.startswith(APP + "/") for m in missing) \
                    and not any(not m.startswith(APP + "/") for m in missing):
                raise ValueError("Archive is missing the bundled XYZLCU.app: " + ", ".join(sorted(missing)))
            raise ValueError("Unexpected, duplicate or missing archive entries")
    manifest = json.loads(payload["BUILD_MANIFEST.json"], object_pairs_hook=unique_json_object)
    hashes = {name: digest(payload[name]) for name in FILES}
    app_hashes = {name: digest(data) for name, data in app_payload.items()}
    if (not isinstance(manifest, dict) or type(manifest.get("schema")) is not int
            or manifest != {"schema": 2, "version": version, "source_commit": commit,
                            "sha256": hashes, "app_sha256": app_hashes}):
        raise ValueError("Build manifest or payload digests do not match")
    if requires_app_helper(version) and app_payload[APP_HELPER] != payload["xyzlcu-core"]:
        raise ValueError("Bundled task helper differs from the packaged core")
    for name, source in (("LICENSE", "LICENSE"), ("install_pair.py", "scripts/install_pair.py"),
                         ("install.sh", "install.sh")):
        if payload[name] != git_file(commit, source):
            raise ValueError("Packaged source file differs from release commit: " + name)
    if app_payload[f"{APP}/Contents/Info.plist"] != git_file(commit, "Integrations/AgentControlCenter/Info.plist"):
        raise ValueError("Packaged source file differs from release commit: XYZLCU.app Info.plist")
    for lang in LANGUAGES:
        member = f"{APP}/Contents/Resources/{lang}.lproj/Localizable.strings"
        if app_payload[member] != git_file(commit, f"Integrations/AgentControlCenter/Resources/{lang}.lproj/Localizable.strings"):
            raise ValueError("Packaged source file differs from release commit: " + member)
    if commit.encode() not in payload["RELEASE_NOTES.md"]:
        raise ValueError("Release notes omit source revision")
    payload[APP] = app_payload
    hashes[APP] = digest(b"".join(app_hashes[name].encode() + b"  " + name.encode() + b"\n"
                                  for name in sorted(app_hashes)))
    return payload, hashes


def classify_signature(info, name):
    """Return the signature facts of a codesign -dv display.

    Official releases are signed with "Developer ID Application" (hardened
    runtime); contributor archives built without that certificate are ad-hoc.
    """
    lines = info.splitlines()
    if "Signature=adhoc" in lines:
        return {"signature": "ad-hoc", "team_identifier": None, "authority": None}
    authority = next((line[len("Authority="):] for line in lines if line.startswith("Authority=")), None)
    team = next((line[len("TeamIdentifier="):] for line in lines if line.startswith("TeamIdentifier=")), None)
    if authority and authority.startswith("Developer ID Application:") and team and re.fullmatch(r"[A-Z0-9]{10}", team):
        if not authority.endswith("(" + team + ")"):
            raise ValueError("Developer ID authority and team identifier disagree: " + name)
        if not any("runtime" in line for line in lines if line.startswith("CodeDirectory ")):
            raise ValueError("Developer ID signature lacks the hardened runtime flag: " + name)
        return {"signature": "developer-id", "team_identifier": team, "authority": authority}
    raise ValueError("Signature is neither ad-hoc nor Developer ID Application: " + name)


def check_signature(target, identifier, deep=False):
    args = ["codesign", "--verify", "--strict"] + (["--deep"] if deep else []) + [target]
    subprocess.run([str(a) for a in args], check=True, capture_output=True)
    info = subprocess.check_output(["codesign", "-d", "--verbose=4", str(target)],
                                   stderr=subprocess.STDOUT, text=True)
    if not re.search(r"^Identifier=" + re.escape(identifier) + r"$", info, re.M):
        raise ValueError("Unexpected signing identifier: " + Path(target).name)
    return info


def verify_native(payload, version):
    # Inspect only the expected executables and the bundled app. Do not run
    # any downloaded binary or installer or unpack arbitrary archive paths.
    with tempfile.TemporaryDirectory(prefix="xyzlcu-release-verify-") as tmp:
        signatures = {}
        for name, identifier in (("xyzlcu", "com.xyztech.xyzlcu.client"),
                                 ("xyzlcu-core", "com.xyztech.xyzlcu")):
            file = Path(tmp) / name
            file.write_bytes(payload[name])
            file.chmod(0o700)
            architectures = subprocess.check_output(["lipo", "-archs", file], text=True).split()
            if sorted(architectures) != ["arm64", "x86_64"]:
                raise ValueError("Missing required universal slice: " + name)
            signatures[name] = classify_signature(check_signature(file, identifier), name)
        app = Path(tmp) / APP
        for relative, data in payload[APP].items():
            target = Path(tmp) / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(data)
            target.chmod(0o755 if relative.endswith("/XYZLCUAgent") or relative == APP_HELPER else 0o644)
        if requires_app_helper(version):
            helper = Path(tmp) / APP_HELPER
            signatures[APP_HELPER] = classify_signature(check_signature(helper, "com.xyztech.xyzlcu"), APP_HELPER)
        executable = app / "Contents/MacOS/XYZLCUAgent"
        architectures = subprocess.check_output(["lipo", "-archs", executable], text=True).split()
        if sorted(architectures) != ["arm64", "x86_64"]:
            raise ValueError("Missing required universal slice: " + APP)
        info = checked_bundle_info((app / "Contents/Info.plist").read_bytes(), version)
        for key, expected in (("CFBundleIdentifier", APP_ID), ("CFBundleName", "XYZLCU"),
                              ("CFBundleDisplayName", "XYZLCU"), ("CFBundleExecutable", "XYZLCUAgent")):
            if info.get(key) != expected:
                raise ValueError(f"XYZLCU.app Info.plist {key} is {info.get(key)!r}, expected {expected!r}")
        if sorted(info.get("CFBundleLocalizations", [])) != sorted(LANGUAGES):
            raise ValueError("XYZLCU.app does not declare all 12 localizations")
        lproj = sorted(p.name for p in (app / "Contents/Resources").iterdir() if p.name.endswith(".lproj"))
        if lproj != sorted(f"{lang}.lproj" for lang in LANGUAGES):
            raise ValueError("XYZLCU.app does not bundle all 12 .lproj folders")
        signature = check_signature(app, APP_ID, deep=True)
        signatures[APP] = classify_signature(signature, APP)
        icon = app / "Contents/Resources/AppIcon.icns"
        if not icon.is_file() or icon.read_bytes()[:4] != b"icns":
            raise ValueError("XYZLCU.app is missing a valid Contents/Resources/AppIcon.icns")
        if info.get("CFBundleIconFile") not in ("AppIcon", "AppIcon.icns"):
            raise ValueError("XYZLCU.app Info.plist does not reference AppIcon")
        kinds = {fact["signature"] for fact in signatures.values()}
        if len(kinds) != 1:
            raise ValueError("xyzlcu, xyzlcu-core and XYZLCU.app use different signature types: "
                             + ", ".join(sorted(kinds)))
        teams = {fact["team_identifier"] for fact in signatures.values()}
        if len(teams) != 1:
            raise ValueError("xyzlcu, xyzlcu-core and XYZLCU.app use different team identifiers")
        return {"app_architectures": sorted(architectures), "app_localizations": len(lproj),
                "app_icon": f"{APP}/Contents/Resources/AppIcon.icns",
                "app_signature": signatures[APP]["signature"],
                "signatures": signatures}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archive", required=True, type=Path)
    parser.add_argument("--checksums", required=True, type=Path)
    parser.add_argument("--version", required=True)
    parser.add_argument("--commit", required=True)
    a = parser.parse_args()
    try:
        payload, hashes = inspect_archive(a.archive, a.checksums, a.version, a.commit)
        app = verify_native(payload, a.version)
        print(json.dumps({"verified": True, "version": a.version, "source_commit": a.commit,
                          "payload_sha256": hashes, "architectures": ["arm64", "x86_64"],
                          "bundled_app": dict(app, bundle=APP, bundle_identifier=APP_ID),
                          "installer": "install.sh",
                          "scope": "Checksum, exact source files, ZIP layout, bundled XYZLCU.app, signature validity and signing identifiers; not publisher trust or notarization."},
                         indent=2))
    except (OSError, ValueError, TypeError, KeyError, subprocess.CalledProcessError, zipfile.BadZipFile,
            plistlib.InvalidFileException) as exc:
        print(f"RELEASE_ARCHIVE_FAILED: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
